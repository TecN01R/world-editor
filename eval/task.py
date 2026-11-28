"""The Inspect task: each item is one of the writer's real messages with the conversation up
to it; the model replies as the app's companion would have it reply, and the reply is
compared with the reply the reference assistant actually gave.

The test set is JSONL, one item a line:
    id, set, conversation (a number: items of one conversation share it), context
    [{role, content}] (the conversation so far, the writer first), prompt (the writer's
    message), reference (the reply to compare with).
"""
from __future__ import annotations

import hashlib
import json
import random
from pathlib import Path

from inspect_ai import Task, task
from inspect_ai.dataset import MemoryDataset, Sample
from inspect_ai.model import (
    ChatMessage,
    ChatMessageAssistant,
    ChatMessageSystem,
    ChatMessageUser,
    GenerateConfig,
    ModelOutput,
    get_model,
)
from inspect_ai.solver import Generate, Solver, TaskState, solver

import app_prompt
import scorers
from provider import MAX_TOKENS

SEED = 20261127


def read(path: str | Path, which: str = "main") -> list[dict]:
    with open(path, encoding="utf-8") as lines:
        items = [json.loads(line) for line in lines if line.strip()]
    return [item for item in items if item.get("set", which) == which]


def floor_pairs(items: list[dict], seed: int = SEED) -> dict[str, dict]:
    """For each item, one other item of the set drawn at random: its reference is the floor
    the reply's closeness is measured from. Drawn per item from its id, so it's the same
    whichever items are run."""
    if len(items) < 2:
        raise ValueError("the floor needs at least two items")
    pairs = {}
    for n, item in enumerate(items):
        other = random.Random(f"{seed}:floor:{item['id']}").randrange(len(items) - 1)
        pairs[item["id"]] = items[other + (other >= n)]
    return pairs


def as_chat(chat: list[dict]) -> list[ChatMessage]:
    kinds = {"system": ChatMessageSystem, "user": ChatMessageUser, "assistant": ChatMessageAssistant}
    return [kinds[message["role"]](content=message["content"]) for message in chat]


def samples(path: str | Path, which: str = "main", limit: int = 0, seed: int = SEED) -> list[Sample]:
    """The set's items as Inspect samples; `limit`: only that many, drawn at random by `seed`
    (a trial run), in the set's order."""
    items = read(path, which)
    pairs = floor_pairs(items, seed)
    if limit and limit < len(items):
        chosen = set(random.Random(f"{seed}:subset").sample([item["id"] for item in items], limit))
        items = [item for item in items if item["id"] in chosen]
    return [
        Sample(
            id=item["id"],
            input=as_chat(list(item["context"]) + [{"role": "user", "content": item["prompt"]}]),
            target=item["reference"],
            metadata={
                "conversation": item["conversation"],
                "floor_id": pairs[item["id"]]["id"],
                "floor_conversation": pairs[item["id"]]["conversation"],
                "floor_reference": pairs[item["id"]]["reference"],
                # About the reference: when it was written, by which model, after thinking or not.
                "year": item.get("year"),
                "reference_model": item.get("model"),
                "reference_thinking": item.get("thinking"),
            },
        )
        for item in items
    ]


def item_seed(sample_id: int | str) -> int:
    """A sampling seed for an item, from its id: the same for every model. Never llama.cpp's
    0xFFFFFFFF, which asks for a random one."""
    return int(hashlib.sha256(str(sample_id).encode()).hexdigest()[:8], 16) % 0xFFFFFFFF


@solver
def app_reply(world: str = app_prompt.WORLD, max_tokens: int = MAX_TOKENS) -> Solver:
    """Replies as the app's companion does: the conversation fitted to the model's context by
    the app's rule (`app_prompt.fit`, counted in the model's own tokens), then one reply. A
    model in `models.py` may name the rule to compare it with (`app_prompt.fill`) instead."""

    async def solve(state: TaskState, generate: Generate) -> TaskState:
        model = get_model()
        assert not isinstance(state.input, str)
        conversation = [{"role": message.role, "content": message.text} for message in state.input]

        async def count(chat: list[dict]) -> int:
            return await model.api.count_tokens(as_chat(chat))

        store = state.store
        store.set("exchanges", sum(message["role"] == "user" for message in conversation))
        try:
            rule = app_prompt.fill if model.api.spec.rule == "fill" else app_prompt.fit
            fitted = await rule(conversation[:-1], conversation[-1]["content"], count, world)
        except app_prompt.PromptTooLong:
            # The app shows the reply as failed: nothing is written.
            store.set("too_long", True)
            state.messages = []
            state.output = ModelOutput.from_content(str(model), "")
            return state
        store.set("too_long", False)
        store.set("kept", fitted.kept or 0)   # the characters the app's rule cut it to; 0: no such cut
        store.set("exchanges_kept", sum(message["role"] == "user" for message in fitted.messages))
        store.set("prompt_tokens", fitted.prompt_tokens)
        state.messages = as_chat(fitted.messages)
        state.output = await model.generate(
            state.messages, config=GenerateConfig(seed=item_seed(state.sample_id), max_tokens=max_tokens))
        state.messages.append(state.output.message)
        facts = state.output.metadata or {}
        kept = f"{store.get('exchanges_kept')} of {store.get('exchanges')} exchanges"
        print(f"  {state.sample_id}: {fitted.prompt_tokens} tokens read ({kept}"
              + (f", cut to {fitted.kept} characters" if fitted.kept else "")
              + f"), {facts.get('thought_tokens')} thought, {facts.get('reply_tokens')} written, first word after "
              f"{facts.get('first_word_seconds') or float('nan'):.1f} s, {facts.get('seconds', 0):.1f} s in all, "
              f"ended by {state.output.stop_reason}", flush=True)
        return state

    return solve


@task
def companion(dataset: str, which: str = "main", limit: int = 0, seed: int = SEED, world: str = app_prompt.WORLD) -> Task:
    return Task(
        dataset=MemoryDataset(samples(dataset, which, limit, seed), name=which),
        solver=app_reply(world),
        scorer=scorers.all_scorers(),
    )
