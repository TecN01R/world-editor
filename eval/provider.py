"""llama.cpp's server as an Inspect model provider: `llama-server/<key in models.MODELS>`.

A reply is streamed, so the time to its first visible word is measured as the writer would
see it; the thought and the reply are kept apart, as the server parses them from the model's
own format. Sampling is the model's own from `models.py`; nothing is cached between
requests, so every reply reads its whole prompt and the order of items changes nothing.
"""
from __future__ import annotations

import json
import os
import time
from dataclasses import dataclass, field
from typing import Any

import httpx
from inspect_ai.model import (
    ChatCompletionChoice,
    ChatMessage,
    ChatMessageAssistant,
    ContentReasoning,
    ContentText,
    GenerateConfig,
    ModelAPI,
    ModelCall,
    ModelOutput,
    ModelUsage,
    modelapi,
)
from inspect_ai.tool import ToolChoice, ToolInfo

import app_prompt
from models import MODELS, Model

# New tokens a reply may run to, thought included: the app sets no limit but its context, so
# this is only a guard against a reply that never ends. References run to about 1,700 tokens.
MAX_TOKENS = 2304


@dataclass
class Reply:
    thought: str = ""
    reply: str = ""
    finish: str = ""
    usage: dict[str, Any] = field(default_factory=dict)
    timings: dict[str, Any] = field(default_factory=dict)
    # Seconds from sending the request.
    first_thought: float | None = None
    first_word: float | None = None
    seconds: float = 0.0


class Client:
    """The few calls the suite makes to one llama.cpp server on this machine."""

    def __init__(self, url: str, key: str | None):
        headers = {"Authorization": f"Bearer {key}"} if key else {}
        # trust_env off: no proxy setting can send a conversation anywhere but this machine.
        self.http = httpx.AsyncClient(base_url=url, headers=headers, trust_env=False,
                                      timeout=httpx.Timeout(900, connect=10))

    async def _post(self, path: str, body: dict) -> dict:
        response = await self.http.post(path, json=body)
        if response.status_code != 200:
            raise RuntimeError(f"llama-server {path}: {response.status_code} {_error(response.text)}")
        return response.json()

    async def render(self, chat: list[dict], template: dict) -> str:
        """The prompt the model's own chat template makes of `chat`."""
        body = {"messages": chat} | ({"chat_template_kwargs": template} if template else {})
        return (await self._post("/apply-template", body))["prompt"]

    async def tokens(self, text: str, special: bool) -> int:
        """How many tokens `text` is: a rendered prompt (`special`), or plain words."""
        body = {"content": text, "add_special": special, "parse_special": special}
        return len((await self._post("/tokenize", body))["tokens"])

    async def prompt_tokens(self, chat: list[dict], template: dict) -> int:
        return await self.tokens(await self.render(chat, template), special=True)

    async def chat(self, body: dict) -> Reply:
        """One reply, streamed."""
        out = Reply()
        began = time.monotonic()
        async with self.http.stream("POST", "/v1/chat/completions", json=body | {"stream": True}) as response:
            if response.status_code != 200:
                raise RuntimeError(f"llama-server: {response.status_code} {_error((await response.aread()).decode())}")
            async for line in response.aiter_lines():
                if not line.startswith("data:") or line.endswith("[DONE]"):
                    continue
                event = json.loads(line[5:])
                if "error" in event:
                    raise RuntimeError(f"llama-server: {_error(json.dumps(event))}")
                out.usage = event.get("usage") or out.usage
                out.timings = event.get("timings") or out.timings
                for choice in event.get("choices", []):
                    delta = choice.get("delta", {})
                    if thought := delta.get("reasoning_content"):
                        out.first_thought = out.first_thought or time.monotonic() - began
                        out.thought += thought
                    if said := delta.get("content"):
                        if out.first_word is None and (out.reply + said).strip():
                            out.first_word = time.monotonic() - began
                        out.reply += said
                    out.finish = choice.get("finish_reason") or out.finish
        out.seconds = time.monotonic() - began
        return out


def _error(body: str) -> str:
    """The server's error message, without anything it may quote from the request."""
    try:
        error = json.loads(body).get("error", {})
        return f"{error.get('type', '')}: {str(error.get('message', ''))[:200]}"
    except (ValueError, AttributeError):
        return body[:200]


@modelapi(name="llama-server")
class LlamaServer(ModelAPI):
    def __init__(self, model_name: str, base_url: str | None = None, api_key: str | None = None,
                 config: GenerateConfig = GenerateConfig(), **model_args: Any) -> None:
        super().__init__(model_name, base_url, api_key, [], config)
        self.spec: Model = MODELS[model_name]
        self._client: Client | None = None

    @property
    def client(self) -> Client:
        if self._client is None:
            url = self.base_url or os.environ.get("LLAMA_SERVER_URL")
            if not url:
                raise RuntimeError("no llama.cpp server: run.py starts one and passes its address")
            self._client = Client(url, self.api_key)
        return self._client

    def max_connections(self) -> int:
        return 1   # the server holds one conversation at a time, as the phone does

    @staticmethod
    def chat(input: list[ChatMessage]) -> list[dict]:
        """`input` as the server takes it."""
        return [{"role": message.role, "content": message.text} for message in input]

    async def count_tokens(self, input: str | list[ChatMessage], config: GenerateConfig | None = None) -> int:
        """The prompt's length as the app counts it: rendered by the model's template, with
        the model's turn opened, in the model's own tokens."""
        if isinstance(input, str):
            return await self.client.tokens(input, special=False)
        return await self.client.prompt_tokens(self.chat(input), self.spec.template)

    async def generate(self, input: list[ChatMessage], tools: list[ToolInfo], tool_choice: ToolChoice,
                       config: GenerateConfig) -> tuple[ModelOutput, ModelCall]:
        max_tokens = config.max_tokens or MAX_TOKENS
        settings = self.spec.request() | {"seed": config.seed, "max_tokens": max_tokens, "cache_prompt": False,
                                          "stream_options": {"include_usage": True}}
        reply = await self.client.chat({"messages": self.chat(input)} | settings)
        thought_tokens = await self.client.tokens(reply.thought, special=False) if reply.thought else 0
        reply_tokens = await self.client.tokens(reply.reply, special=False) if reply.reply else 0
        prompt_tokens = int(reply.usage.get("prompt_tokens", 0))
        written = int(reply.usage.get("completion_tokens", 0))
        # "length" is the guard above, or the context filling up as it would on the phone.
        context_full = prompt_tokens + written >= app_prompt.CONTEXT_TOKENS - 1
        stop = "stop" if reply.finish == "stop" else "model_length" if context_full else "max_tokens"
        content: list[Any] = ([ContentReasoning(reasoning=reply.thought)] if reply.thought else []) + [ContentText(text=reply.reply)]
        output = ModelOutput(
            model=self.model_name,
            choices=[ChatCompletionChoice(message=ChatMessageAssistant(content=content, model=self.model_name), stop_reason=stop)],
            usage=ModelUsage(input_tokens=prompt_tokens, output_tokens=written, total_tokens=prompt_tokens + written,
                             reasoning_tokens=thought_tokens),
            time=reply.seconds,
            metadata={
                "first_thought_seconds": reply.first_thought, "first_word_seconds": reply.first_word,
                "seconds": reply.seconds, "thought_tokens": thought_tokens, "reply_tokens": reply_tokens,
                "finish": reply.finish, "timings": reply.timings,
            },
        )
        # The messages are in the log already: the call records how they were sent.
        call = ModelCall.create(request=settings | {"messages": len(input)},
                                response={"usage": reply.usage, "timings": reply.timings, "finish_reason": reply.finish},
                                time=reply.seconds)
        return output, call
