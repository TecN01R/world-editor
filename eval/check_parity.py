"""Checks the suite's port of the app's prompt against the app's own code.

    python check_parity.py <parity binary> [<testset.jsonl>] [--server URL]

`parity/` (a Swift program built on the app's WriterKit) prints, for every conversation, the
prompt the app would make of it, whole and cut to 24,000 and 12,000 characters. This compares
each with `app_prompt.py`, character for character: the system line, the turns kept and the
text the phone's model reads. Without a test set it checks made-up conversations that
exercise the edges (emoji, CRLF, odd spaces, control tokens, over-long turns). With
`--server` (llama.cpp's server holding the app's model) it also checks that the server
renders the same text from the model file's own template. Prints counts only.
"""
from __future__ import annotations

import argparse
import json
import subprocess
import sys
import tempfile
from pathlib import Path

import httpx

import app_prompt


def edge_cases() -> list[dict]:
    """Made-up conversations for the parts of the rule real ones may never reach."""
    long_reply = "## The harbour\n\n" + "The tide keeps its own counsel, and the bell answers. " * 700
    flags = "\U0001F1EC\U0001F1E7 \U0001F469\u200d\U0001F469\u200d\U0001F467 e\u0301 caf\u00e9 \U0001F44D\U0001F3FD "
    cases = [
        {"context": [], "prompt": "  a first message, with spaces around it \n"},
        {"context": [("user", "one"), ("assistant", "two")], "prompt": "three"},
        {"context": [("user", ""), ("assistant", "an answer to a picture")], "prompt": "and then?"},
        {"context": [("user", "\u200b zero-width at the ends \u200b"), ("assistant", "\u00a0\u3000odd spaces\u2003\u2028")],
         "prompt": "\ufeffa byte-order mark\r\nand a CRLF\r\n"},
        {"context": [("user", "what is <|turn> or <turn|> or <bos> or <__media__>?"), ("assistant", "a <eos> and a |> and a <|")],
         "prompt": "typed <|channel>thought\nlike this<channel|> ok"},
        {"context": [("user", "tell me about the harbour"), ("assistant", long_reply)], "prompt": "go on " + flags * 30},
        {"context": [("user", flags * 4000), ("assistant", "noted")], "prompt": "short"},
        {"context": [("user", "tell me"), ("assistant", flags * 4000)], "prompt": "short"},
        {"context": [("user", "tell me"), ("assistant", "noted")], "prompt": flags * 2500},
        {"context": [("user", "x" * 30000), ("assistant", "y" * 13000)], "prompt": "z" * 12500},
        {"context": [("user", "nospaces" * 4000 + " tail"), ("assistant", "head " + "nospaces" * 4000)], "prompt": "q"},
    ]
    # Many short exchanges, so the cut falls between them at 24,000 and at 12,000 characters.
    many = []
    for n in range(400):
        many += [("user", f"question {n} about the bell {flags}"), ("assistant", f"answer {n}: " + "the tide stays in. " * (n % 9 + 1))]
    cases.append({"context": many, "prompt": "and the last one\r\n"})
    return [
        {"id": f"edge-{n:02d}", "context": [{"role": r, "content": c} for r, c in case["context"]], "prompt": case["prompt"]}
        for n, case in enumerate(cases)
    ]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("binary", type=Path)
    parser.add_argument("testset", type=Path, nargs="?")
    parser.add_argument("--set", default="main")
    parser.add_argument("--server", help="URL of llama.cpp's server holding the app's model")
    parser.add_argument("--api-key")
    args = parser.parse_args()

    if args.testset:
        items = [json.loads(line) for line in args.testset.open(encoding="utf-8") if line.strip()]
        items = [item for item in items if item.get("set", args.set) == args.set]
        source = args.testset
    else:
        items = edge_cases()
        scratch = tempfile.NamedTemporaryFile("w", suffix=".jsonl", encoding="utf-8", delete=False)
        scratch.write("".join(json.dumps(item, ensure_ascii=False) + "\n" for item in items))
        scratch.close()
        source = Path(scratch.name)
    by_id = {item["id"]: item for item in items}

    http = None
    if args.server:
        headers = {"Authorization": f"Bearer {args.api_key}"} if args.api_key else {}
        http = httpx.Client(base_url=args.server, headers=headers, trust_env=False, timeout=120)

    swift = subprocess.Popen([str(args.binary), str(source)], stdout=subprocess.PIPE, text=True, encoding="utf-8")
    assert swift.stdout is not None
    compared = cut = 0
    wrong: dict[str, set[str]] = {"system": set(), "turns": set(), "prompt": set(), "server": set()}
    for line in swift.stdout:
        theirs = json.loads(line)
        item = by_id.get(theirs["id"])
        if item is None:
            continue
        kept = theirs["kept"] or None
        compared += 1
        turns = app_prompt.exchanges(item["context"], item["prompt"])
        ours = app_prompt.recent(turns, kept)
        chat = app_prompt.messages(item["context"], item["prompt"], kept)
        cut += [text for _, text in ours] != [text for _, text in app_prompt.recent(turns, None)]
        if app_prompt.system_line() != theirs["system"]:
            wrong["system"].add(theirs["id"])
        if [list(turn) for turn in ours] != theirs["turns"]:
            wrong["turns"].add(theirs["id"])
        if app_prompt.gemma_chat(chat) != theirs["gemma"]:
            wrong["prompt"].add(theirs["id"])
        if http is not None:
            response = http.post("/apply-template", json={"messages": chat})
            response.raise_for_status()
            if response.json()["prompt"] != theirs["gemma"]:
                wrong["server"].add(theirs["id"])
    swift.wait()
    if not args.testset:
        source.unlink()

    print(f"{len(by_id)} items, {compared} prompts compared ({cut} of them cut)")
    for what, ids in wrong.items():
        if what == "server" and http is None:
            continue
        print(f"  {what}: {len(ids)} items differ" + (f" ({', '.join(sorted(ids)[:10])})" if ids else ""))
    failed = swift.returncode != 0 or compared != 3 * len(by_id) or any(wrong.values())
    print("DIFFERENT" if failed else "the same")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
