"""Writes the report of a run: how each model was run, the tables `analyze.py` makes, and
worked examples a person can read.

    python report.py LOGS --out REPORT.md [--notes NOTES.md] [--reference-name NAME]

The examples are chosen by a fixed rule, not by eye: for each model, the items at the 10th,
30th, 50th, 70th and 90th percentile of its embedding closeness net of the floor, each with
the writer's message, the reference reply and the model's reply. The report quotes the test
set, so it belongs wherever the test set does: never in the repository.
"""
from __future__ import annotations

import argparse
import json
import math
from pathlib import Path

import analyze
from models import MODELS

PERCENTILES = (10, 30, 50, 70, 90)
RANKED_BY = "embedding.net"


def quoted(text: str) -> str:
    """`text` as a Markdown quotation, its own Markdown intact."""
    return "\n".join(("> " + line).rstrip() for line in text.strip().split("\n")) if text.strip() else "> (nothing)"


def at_percentiles(items: dict[str, dict]) -> list[tuple[int, str]]:
    """The items at `PERCENTILES` of `RANKED_BY`: ranked from the lowest (ties by id), the one
    at position round(p/100 × (n − 1)). An item with no value for it (no floor, so no net) isn't
    ranked."""
    ranked = sorted((row["values"][RANKED_BY], item) for item, row in items.items()
                    if not math.isnan(row["values"].get(RANKED_BY, math.nan)))
    return [(p, ranked[round(p / 100 * (len(ranked) - 1))][1]) for p in PERCENTILES] if ranked else []


def texts(log: str, item: str) -> tuple[str, str, str]:
    """An item's message, its reference reply and the model's reply, from the log."""
    from inspect_ai.log import read_eval_log_sample

    sample = read_eval_log_sample(log, id=item)
    message = sample.input if isinstance(sample.input, str) else sample.input[-1].text
    target = sample.target if isinstance(sample.target, str) else "\n".join(sample.target)
    return message, target, sample.output.completion


def same_replies(models: dict[str, dict], variant: str) -> str:
    """How many replies of a configuration `model+something` are, word for word, the model's
    own, where both read the whole conversation (the same prompt, the same seed)."""
    base = models[variant.partition("+")[0]]
    whole = [item for item, row in models[variant].items() if item in base and base[item]["values"].get("experience.cut") == 0]
    same = sum(texts(base[item]["log"], item)[2] == texts(models[variant][item]["log"], item)[2] for item in whole)
    return (f"Of the {len(whole)} items where the conversation fitted whole, so both read the same prompt with the same seed, "
            f"{same} replies are the same word for word.")


def how_run(facts: dict[str, dict], models: dict[str, dict]) -> str:
    """A table of how each model was run: its file, sampling, replies, minutes, and anything
    done differently from the app (from `models.py` and what `run.py` noted)."""
    rows = []
    for key in models:
        spec, noted = MODELS[key], facts.get(key, {})
        differently = []
        if noted.get("fewer_layers"):
            differently.append("fewer layers on the GPU")
        if spec.template:
            differently.append(f"template arguments {json.dumps(spec.template)}")
        if spec.rule != "app":
            differently.append("not the app's rule for cutting a conversation")
        if noted.get("starts", 1) > 1:
            differently.append(f"{noted['starts']} starts")
        rows.append([
            spec.name, f"`{spec.repo}` `{spec.file}`", spec.revision[:8], spec.sha256[:12],
            ", ".join(f"{name} {value:g}" for name, value in spec.sampling.items()),
            f"{noted.get('replies', len(models[key]))} of {noted.get('items', '?')}", str(noted.get("minutes", "")),
            "; ".join(differently) or "nothing",
        ])
    return analyze._table(["model", "file", "revision", "SHA-256", "sampling", "replies", "minutes", "done differently"], rows)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("logs", type=Path)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--notes", type=Path, help="Markdown to put near the top, as it is (what was done differently, and why)")
    parser.add_argument("--reference-name", default="the reference", help="who wrote the reference replies")
    args = parser.parse_args()

    models = analyze.load(args.logs)
    result = analyze.analysis(models)
    facts = analyze.run_facts(args.logs)
    names = {key: model.name for key, model in MODELS.items()}
    reference = args.reference_name
    parts = [f"# Which model replies most like {reference}\n",
             "Each model replied to the same messages, run the way the app runs its model, and each reply is compared with the "
             f"reply {reference} actually gave. No model judged anything: the numbers are published reference-based measures "
             "and plain counts. They say how close the words are, not which reply is better: that is for reading.\n",
             "## How each model was run\n", how_run(facts, models), ""]
    if args.notes:
        parts += [args.notes.read_text().strip(), ""]
    tables = analyze.markdown(result, names, facts)
    # Under the table that sets a configuration against its model: how far the two are the same run.
    same = [same_replies(models, variant) for variant in models if "+" in variant and variant.partition("+")[0] in models]
    parts.append(tables.replace("\n## Sanity anchors", "\n" + "\n\n".join(same) + "\n\n## Sanity anchors", 1) if same else tables)

    parts.append("## Worked examples\n\nFor each model, the items at the 10th, 30th, 50th, 70th and 90th percentile of its embedding "
                 "closeness net of the floor (10th: among its least close; 90th: among its closest), chosen by that rule alone.\n")
    for key, items in models.items():
        parts.append(f"### {names.get(key, key)}\n")
        for percentile, item in at_percentiles(items):
            row = items[item]
            message, target, reply = texts(row["log"], item)
            values = row["values"]
            parts += [
                f"#### {names.get(key, key)}: {percentile}th percentile ({item}, conversation {row['conversation']})\n",
                f"Embedding {values['embedding.raw']:.3f}, floor {values['embedding.floor']:.3f}, net {values['embedding.net']:.3f}; "
                f"BERTScore F {values['bertscore.f']:.3f}; ROUGE-L {values['rouge_l']:.3f}; "
                f"{values['reply_shape.words']:.0f} words against {values['reply_shape.reference_words']:.0f}.\n",
                "**The message**\n", quoted(message), "", f"**{reference[0].upper() + reference[1:]}'s reply**\n", quoted(target), "",
                f"**{names.get(key, key)}'s reply**\n", quoted(reply), "",
            ]
    args.out.write_text("\n".join(parts) + "\n")
    print(f"{args.out}: {len(models)} models, {sum(len(at_percentiles(items)) for items in models.values())} examples")


if __name__ == "__main__":
    main()
