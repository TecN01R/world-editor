"""Builds the page for a blind reading from the items `blind.py` drew: one file, nothing fetched
when it opens, the reader's picks kept in their browser until they save them.

    python taste.py ITEMS.jsonl --out PAGE.html [--testset SET.jsonl] [--players KEY…]
                    [--names KEY=NAME…] [--reference-name NAME] [--count N] [--send-picks] [--anywhere]

Each screen of the page shows the reader's message and two of the replies to it, unnamed and in
a random order: the reference reply is one of the players (`reference`), beside the models in
`--players` (every model in the items, if not given). With `--testset`, the exchange just before
the message is there to open (the test set's `context`, its last two turns). With `--send-picks`,
a page served by `serve.py` also sends its picks back to the computer as they are made.

The page quotes the test set, so it belongs wherever the test set does: `--out` has to be inside
a folder named `private` unless `--anywhere` is given.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
REFERENCE = "reference"


def embedded(value: object) -> str:
    """`value` as JSON that can sit inside a <script> element."""
    # "<\/" is JSON's own escape for a slash; a comment's opening has none, so its "!" is written as \u0021.
    return json.dumps(value, ensure_ascii=False).replace("</", "<\\/").replace("<!--", "<\\u0021--")


def script(path: Path) -> str:
    """The code in `path` as it can sit inside a <script> element."""
    return path.read_text(encoding="utf-8").replace("</script", "<\\/script")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("items", type=Path)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--testset", type=Path, help="the test set, for the exchange before each message")
    parser.add_argument("--players", nargs="+", help="the models to read against the reference (default: all in the items)")
    parser.add_argument("--names", nargs="*", default=[], metavar="KEY=NAME", help="what the result calls a model")
    parser.add_argument("--reference-name", default="The reference")
    parser.add_argument("--count", type=int, help="at most this many items")
    parser.add_argument("--anywhere", action="store_true", help="let --out be outside a folder named private")
    parser.add_argument("--send-picks", action="store_true",
                        help="the page sends its picks to where it is served from (serve.py), for a reader on a phone")
    args = parser.parse_args()

    if not args.anywhere and "private" not in args.out.resolve().parts:
        sys.exit(f"{args.out}: the page quotes the test set; write it inside a folder named private (or pass --anywhere)")

    rows = [json.loads(line) for line in args.items.read_text(encoding="utf-8").splitlines() if line.strip()]
    if args.count:
        rows = rows[:args.count]
    models = args.players or sorted({key for row in rows for key in row["replies"]})
    if missing := [key for key in models if not any(key in row["replies"] for row in rows)]:
        sys.exit(f"no reply in the items from: {', '.join(missing)}")
    names = dict(pair.split("=", 1) for pair in args.names) | {REFERENCE: args.reference_name}

    before: dict[str, list[dict]] = {}
    if args.testset:
        wanted = {row["id"] for row in rows}
        with args.testset.open(encoding="utf-8") as lines:
            for line in lines:
                item = json.loads(line)
                if item.get("id") in wanted:
                    before[item["id"]] = [{"role": turn["role"], "content": turn["content"]} for turn in item.get("context", [])[-2:]]

    items = [{"id": row["id"], "prompt": row["prompt"], "before": before.get(row["id"], []),
              "replies": {REFERENCE: row["reference"]} | {key: row["replies"][key] for key in models if key in row["replies"]}}
             for row in rows]
    players = [{"key": key, "name": names.get(key, key)} for key in [REFERENCE, *models]]
    mark = hashlib.sha256(json.dumps([[item["id"] for item in items], [player["key"] for player in players]]).encode()).hexdigest()[:12]
    data = {"set": mark, "players": players, "items": items, "sendsPicks": args.send_picks}

    page = (HERE / "page.html").read_text(encoding="utf-8")
    for slot, text in (("/*MARKED*/", script(HERE / "vendor" / "marked.min.js")),
                       ("/*APP*/", script(HERE / "app.js")),
                       ("/*DATA*/", embedded(data))):
        if page.count(slot) != 1:
            sys.exit(f"page.html should have {slot} once")
        page = page.replace(slot, text)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(page, encoding="utf-8")
    print(f"{args.out}: {len(items)} items, {len(players)} players ({', '.join(player['name'] for player in players)}), "
          f"{sum(bool(item['before']) for item in items)} with the exchange before; {len(page) // 1024} KB")


if __name__ == "__main__":
    main()
