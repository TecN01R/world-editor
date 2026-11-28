"""The conversation as World Editor's companion hands it to its model.

A port of the app's own code, so a model here reads what it would read on the phone:

- `CompanionPrompt.plain` and `recent` (Packages/WriterKit/Sources/Guardrails/CompanionPrompt.swift):
  one system line saying which world is being talked about, then the conversation; when it
  has to be cut, the newest exchanges that fit, the last one always.
- `Companion.ask` (App/Sources/AI/Companion.swift): the whole conversation first, then at most
  24,000 characters of it, then 12,000 (`KEPT`).
- `LlamaModel` (App/Sources/AI/LlamaModel.swift): a 16,384-token context, and a prompt is too
  long when it leaves fewer than 1,000 tokens for the thought and the reply (`fits`).

`parity/` runs the Swift code itself on the same conversations and `check_parity.py` compares:
the two must agree to the character. Swift counts characters as grapheme clusters, so this
does too (the `regex` module's `\\X`).
"""
from __future__ import annotations

from dataclasses import dataclass
from typing import Awaitable, Callable, Sequence

import regex

WORLD = "My World"
# Companion.ask: `for kept in [Int.max, 24000, 12000]`. None is Int.max, the whole conversation.
KEPT: tuple[int | None, ...] = (None, 24000, 12000)
# LlamaModel.load: `context.n_ctx = 16384`.
CONTEXT_TOKENS = 16384
# LlamaModel.stream: `room: thinking ? 1000 : 300`; Engine.run: `left >= max(100, room - written.count)`.
REPLY_ROOM = 1000

_CLUSTER = regex.compile(r"\X")
# Unicode White_Space, which is Swift's `Character.isWhitespace` for a one-scalar character.
_WHITE_SPACE = frozenset(
    [0x20, 0x85, 0xA0, 0x1680, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000, *range(0x09, 0x0E), *range(0x2000, 0x200B)]
)
# Foundation's `CharacterSet.whitespacesAndNewlines`: White_Space and, in CoreFoundation's own
# table, the zero-width space U+200B.
_TRIMMED = "".join(map(chr, sorted(_WHITE_SPACE | {0x200B})))


def characters(text: str) -> list[str]:
    """`text` as Swift's Characters (extended grapheme clusters)."""
    return text if text.isascii() and "\r" not in text else _CLUSTER.findall(text)  # type: ignore[return-value]


def is_whitespace(character: str) -> bool:
    """Swift's `Character.isWhitespace`."""
    return character == "\r\n" or (len(character) == 1 and ord(character) in _WHITE_SPACE)


def trimmed(text: str) -> str:
    """Swift's `trimmingCharacters(in: .whitespacesAndNewlines)`."""
    return text.strip(_TRIMMED)


def one_line(text: str, max_characters: int) -> str:
    """`CompanionPrompt.oneLine`: on one line, cut to `max_characters` with an ellipsis."""
    words, word = [], []
    for character in characters(text):
        if is_whitespace(character):
            if word:
                words.append("".join(word))
                word = []
        else:
            word.append(character)
    if word:
        words.append("".join(word))
    line = characters(" ".join(words))
    return "".join(line[:max_characters]) + "\u2026" if len(line) > max_characters else "".join(line)


def system_line(world: str = WORLD) -> str:
    """`CompanionPrompt.plain`'s system text for a conversation about the whole world, with no
    instructions from the writer (the app starts with none)."""
    return f"The writer is talking about their world \u201c{one_line(world, 80)}\u201d as a whole."


def excerpt(text: str, max_characters: int) -> str | None:
    """`CompanionPrompt.excerpt`: a text longer than `max_characters` as how it opens (a quarter
    of the room, 1,000 characters at most) and its latest part, each cut at a word, with `[…]`
    between; None if it fits whole."""
    all_characters = characters(text)
    if len(all_characters) <= max_characters:
        return None
    opening = min(1000, max_characters // 4)
    head = list(all_characters[:opening])
    tail = list(all_characters[len(all_characters) - (max_characters - opening):]) if max_characters > opening else []
    for i in range(len(head) - 1, -1, -1):
        if is_whitespace(head[i]):
            head = head[:i]
            break
    for i, character in enumerate(tail):
        if is_whitespace(character):
            tail = tail[i:]
            break
    return "\n".join(trimmed(part) for part in ("".join(head), "[\u2026]", "".join(tail)))


def gemma_plain(text: str) -> str:
    """`Reasoned.gemmaPlain`: a zero-width space inside anything that reads as one of Gemma 4's
    control tokens, so the writer's words stay words. The app does this to every turn."""
    if "<" not in text and "|>" not in text:
        return text
    text = text.replace("<|", "<\u200b|").replace("|>", "|\u200b>")
    for token in ("<bos>", "<eos>", "<pad>", "<unk>", "<mask>", "<__media__>"):
        text = text.replace(token, "<\u200b" + token[1:])
    return text


def exchanges(context: Sequence[dict], prompt: str) -> list[tuple[str, str]]:
    """The conversation as the app keeps it (`Conversation.Turn`): what the companion said, then
    what the writer answered; the first has nothing from the companion. `context` alternates
    user and assistant messages, the writer first, and `prompt` is the writer's latest message."""
    turns: list[tuple[str, str]] = []
    question = ""
    for n, message in enumerate(context):
        expected = "user" if n % 2 == 0 else "assistant"
        if message["role"] != expected:
            raise ValueError(f"message {n} of the context is from {message['role']!r}, not {expected!r}")
        if expected == "user":
            turns.append((question, message["content"]))
        else:
            question = message["content"]
    if len(context) % 2:
        raise ValueError("the context ends with the writer's message, before the one to answer")
    turns.append((question, prompt))
    return turns


def recent(turns: Sequence[tuple[str, str]], max_turn_characters: int | None) -> list[tuple[str, str]]:
    """`CompanionPrompt.recent`: the newest exchanges that fit in `max_turn_characters` (None:
    all of them), the last one always, each text cut down (`excerpt`) if it alone is too long.
    Returns (role, text) in order."""
    kept: list[tuple[str, str]] = []
    length = 0
    for question, answer in reversed(turns):
        if max_turn_characters is not None:
            length += len(characters(question)) + len(characters(answer))
            if kept and length > max_turn_characters:
                break
        kept.insert(0, (question, answer))

    def fitted(text: str) -> str:
        cut = None if max_turn_characters is None else excerpt(text, max_turn_characters)
        return gemma_plain(text if cut is None else cut)

    out: list[tuple[str, str]] = []
    for question, answer in kept:
        if question:
            out.append(("assistant", fitted(question)))
        out.append(("user", fitted(answer)))
    return out


def chat(turns: Sequence[tuple[str, str]], kept: int | None, world: str = WORLD) -> list[dict]:
    """The chat messages the model is given: the system line, then the turns `recent` keeps of
    the exchanges `turns`, each trimmed as `GemmaChat.prompt` trims it before the model's own
    chat template renders it."""
    return [{"role": "system", "content": system_line(world)}] + [
        {"role": role, "content": trimmed(text)} for role, text in recent(turns, kept)
    ]


def messages(context: Sequence[dict], prompt: str, kept: int | None, world: str = WORLD) -> list[dict]:
    """`chat` of the conversation `context` then `prompt`."""
    return chat(exchanges(context, prompt), kept, world)


def fits(prompt_tokens: int) -> bool:
    """`Engine.run`'s check: at least `REPLY_ROOM` tokens of the context are left to write in."""
    return CONTEXT_TOKENS - prompt_tokens >= REPLY_ROOM


class PromptTooLong(Exception):
    """Even the last 12,000 characters leave no room: the app shows the reply as failed."""


@dataclass
class Fitted:
    messages: list[dict]
    # None: the whole conversation; otherwise the characters it was cut to (24000 or 12000).
    kept: int | None
    prompt_tokens: int


async def fit(context: Sequence[dict], prompt: str, count_tokens: Callable[[list[dict]], Awaitable[int]],
              world: str = WORLD) -> Fitted:
    """`Companion.ask`'s loop: the whole conversation if the model can read it with room to
    reply, otherwise its last 24,000 characters, otherwise its last 12,000. `count_tokens`
    gives a prompt's length as the model's own template and tokenizer make it."""
    for kept in KEPT:
        candidate = messages(context, prompt, kept, world)
        tokens = await count_tokens(candidate)
        if fits(tokens):
            return Fitted(candidate, kept, tokens)
    raise PromptTooLong(f"{tokens} tokens with the last {KEPT[-1]} characters")


async def fill(context: Sequence[dict], prompt: str, count_tokens: Callable[[list[dict]], Awaitable[int]],
               world: str = WORLD) -> Fitted:
    """NOT the app's rule, but one to compare it with: the whole conversation if it fits, as
    the app has it; otherwise as many of the newest exchanges, whole, as leave room to reply
    (found by halving, since more exchanges are never fewer tokens). If the last exchange
    alone doesn't fit, it's cut down as the app would cut it (`fit`)."""
    turns = exchanges(context, prompt)
    whole = chat(turns, None, world)
    tokens = await count_tokens(whole)
    if fits(tokens):
        return Fitted(whole, None, tokens)
    best: Fitted | None = None
    low, high = 1, len(turns) - 1
    while low <= high:
        middle = (low + high) // 2
        candidate = chat(turns[-middle:], None, world)
        tokens = await count_tokens(candidate)
        if fits(tokens):
            best, low = Fitted(candidate, None, tokens), middle + 1
        else:
            high = middle - 1
    return best or await fit(context, prompt, count_tokens, world)


def gemma_chat(sent: Sequence[dict], thinking: bool = True) -> str:
    """`GemmaChat.prompt` without tools: the prompt the phone's model reads, from after `<bos>`.
    Only for checking that llama.cpp's server renders the same from the model file's template."""
    text = ""
    for message in sent:
        content = trimmed(message["content"])
        if message["role"] == "system":
            text += "<|turn>system\n" + ("<|think|>\n" if thinking else "") + content + "<turn|>\n"
        else:
            text += "<|turn>" + ("user" if message["role"] == "user" else "model") + "\n" + content + "<turn|>\n"
    return text + "<|turn>model\n"
