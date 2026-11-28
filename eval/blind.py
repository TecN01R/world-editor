"""Draws items for a blind reading: for each, the writer's message, the reference reply and
every model's reply, Markdown intact.

    python blind.py LOGS --out ITEMS.jsonl [--count 60] [--words 120 450] [--seed N]

The items are drawn by a fixed seed, spread across conversations: a conversation at a time
in a shuffled order, one item from each, round and round until there are enough. Only items
every model replied to are drawn, and first those whose reference is `--words` long, so each
is quick to read (a model that replied to few items at all is left out of that, and its
replies are given where it has them). Each line: id, conversation, prompt, reference, replies
{model: reply}.
What it writes quotes the test set, so it belongs wherever the test set does.
"""
from __future__ import annotations

import argparse
import json
import random
from pathlib import Path

import analyze
import report


def draw(candidates: dict[str, int], count: int, rng: random.Random) -> list[str]:
    """`count` of `candidates` (item, then its conversation), taken a conversation at a time."""
    by_conversation: dict[int, list[str]] = {}
    for item in sorted(candidates):
        by_conversation.setdefault(candidates[item], []).append(item)
    conversations = sorted(by_conversation)
    rng.shuffle(conversations)
    for conversation in conversations:
        rng.shuffle(by_conversation[conversation])
    drawn: list[str] = []
    while len(drawn) < count and any(by_conversation.values()):
        for conversation in conversations:
            if by_conversation[conversation] and len(drawn) < count:
                drawn.append(by_conversation[conversation].pop())
    return drawn


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("logs", type=Path)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--count", type=int, default=60)
    parser.add_argument("--words", type=int, nargs=2, default=(120, 450), help="the reference's length to prefer, in words")
    parser.add_argument("--seed", type=int, default=analyze.SEED)
    args = parser.parse_args()

    models = analyze.load(args.logs)
    replied = {key: {item for item, row in items.items() if not row["values"].get("experience.empty_reply")}
               for key, items in models.items()}
    # A model that replied to few items (it would not run, say) doesn't decide which are drawn.
    most = max(map(len, replied.values()), default=0)
    everyone = set.intersection(*[items for items in replied.values() if len(items) >= 0.9 * most]) if most else set()
    rows = {item: row for items in models.values() for item, row in items.items()}
    conversation = {item: rows[item]["conversation"] for item in everyone}
    words = {item: rows[item]["values"]["reply_shape.reference_words"] for item in everyone}
    preferred = {item: conversation[item] for item in everyone if args.words[0] <= words[item] <= args.words[1]}
    rng = random.Random(args.seed)
    drawn = draw(preferred, args.count, rng)
    if len(drawn) < args.count:   # not enough of the preferred length: the rest from the others
        drawn += draw({item: conversation[item] for item in everyone - set(preferred)}, args.count - len(drawn), rng)

    args.out.parent.mkdir(parents=True, exist_ok=True)
    with args.out.open("w", encoding="utf-8") as out:
        for item in sorted(drawn):
            replies = {}
            for key, items in models.items():
                if item in replied[key]:
                    prompt, reference, replies[key] = report.texts(items[item]["log"], item)
            out.write(json.dumps({"id": item, "conversation": conversation[item], "prompt": prompt, "reference": reference,
                                  "replies": replies}, ensure_ascii=False) + "\n")
    print(f"{args.out}: {len(drawn)} items from {len({conversation[item] for item in drawn})} conversations, "
          f"{sum(item in preferred for item in drawn)} with a reference of {args.words[0]} to {args.words[1]} words, "
          f"{len(models)} models each ({len(everyone)} items had a reply from every model)")


if __name__ == "__main__":
    main()
