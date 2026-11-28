"""Compares the models from their scored logs.

    python analyze.py LOGS [--out FILE.md] [--json FILE.json]

Per model: the mean of every measure with a standard error clustered by conversation (as
Inspect's `stderr(cluster=…)` computes it: Miller, "Adding Error Bars to Evals", 2024). For
every pair of models and every measure of closeness: the mean difference over the items both
replied to, with a 95% interval from a paired bootstrap that resamples whole conversations
(10,000 draws, percentile interval). A difference is called separated when its interval
leaves out zero. What it writes holds numbers and model names only.
"""
from __future__ import annotations

import argparse
import json
import math
from pathlib import Path

import numpy as np

DRAWS = 10_000
SEED = 20261127
# The measures of closeness, as the scorers name them, and how the tables head them.
CLOSENESS = {
    "embedding.raw": "embedding", "embedding.net": "embedding, net of floor",
    "bertscore.precision": "BERTScore P", "bertscore.recall": "BERTScore R", "bertscore.f": "BERTScore F",
    "rouge_l": "ROUGE-L F",
}
SHAPE = {
    "words": "words", "log_length_ratio": "log length ratio", "headings": "headings", "list_items": "list items",
    "bold_spans": "bold spans", "tables": "tables", "rule_lines": "rule lines", "emoji": "emoji",
    "ends_with_question": "ends with a question", "ends_with_offer": "ends with an offer", "has_question": "a question anywhere",
}
EXPERIENCE = {
    "first_word_seconds": "s to first word", "first_word_after_reading_seconds": "of which after reading",
    "thought_tokens": "thought tokens", "reply_tokens": "reply tokens", "read_tokens_per_second": "read tok/s",
    "write_tokens_per_second": "write tok/s", "prompt_tokens": "prompt tokens", "cut": "cut", "cut_to_24000": "cut to 24,000",
    "cut_to_12000": "cut to 12,000", "too_long": "didn't fit", "empty_reply": "empty reply",
    "hit_token_guard": "stopped by the guard", "filled_context": "filled the context",
}
# The pair whose gap shows whether a measure is sensitive at all: the stronger, then the weaker.
ANCHORS = ("gemma-4-e4b", "gemma-4-e2b")
# Timings have a few slow outliers (the GPU driver compiles what a model needs when it first
# meets a new shape of work): these are shown with their median beside the mean.
MEDIANS = {"first_word_seconds", "first_word_after_reading_seconds", "read_tokens_per_second", "write_tokens_per_second"}
SHARES = {"ends_with_question", "ends_with_offer", "has_question", "cut", "cut_to_24000", "cut_to_12000", "too_long",
          "empty_reply", "hit_token_guard", "filled_context"}


def floored(values: dict[str, float], own_floor: bool) -> dict[str, float]:
    """`values`, with no floor and no net (NaN) if the item's floor was drawn from its own
    conversation: another reply from the same conversation is about the same things, so
    closeness to it is not what manner and length alone give."""
    if not own_floor:
        return values
    return values | {key: math.nan for key in ("embedding.floor", "embedding.net") if key in values}


def run_facts(logs: Path) -> dict[str, dict]:
    """What `run.py` noted about each model's run (`run-KEY.json` in the logs), by model."""
    return {path.stem.removeprefix("run-"): json.loads(path.read_text()) for path in logs.glob("run-*.json")}


def load(logs: Path) -> dict[str, dict[str, dict]]:
    """Every model's scored items from the logs in `logs`: model, then item id, then its
    conversation, the log it is in and its values by measure (`scorer.key`). An item in several
    logs is taken from the latest. `own_floor`: its floor was drawn from its own conversation,
    so it has none (`floored`)."""
    from inspect_ai.log import list_eval_logs, read_eval_log, read_eval_log_sample_summaries

    models: dict[str, dict[str, dict]] = {}
    for info in sorted(list_eval_logs(str(logs)), key=lambda info: info.name):
        header = read_eval_log(info.name, header_only=True).eval
        if header.task != "companion":
            continue
        items = models.setdefault(header.model.split("/", 1)[-1], {})
        for sample in read_eval_log_sample_summaries(info.name):
            if sample.error is not None or not sample.scores:
                continue
            values: dict[str, float] = {}
            for name, score in sample.scores.items():
                if isinstance(score.value, dict):
                    values |= {f"{name}.{key}": float(value) for key, value in score.value.items()}
                else:
                    values[name] = float(score.value)
            own_floor = sample.metadata.get("floor_conversation") == sample.metadata["conversation"]
            items[str(sample.id)] = {"conversation": sample.metadata["conversation"], "log": info.name,
                                     "values": floored(values, own_floor), "own_floor": own_floor}
    return {model: items for model, items in models.items() if items}   # not a model with nothing scored yet


def clustered(values: list[float], clusters: list) -> tuple[float, float, int]:
    """The mean of `values`, its standard error clustered by `clusters`, and how many there
    are, leaving out the undefined (NaN)."""
    kept = [(value, cluster) for value, cluster in zip(values, clusters) if not math.isnan(value)]
    if not kept:
        return math.nan, math.nan, 0
    mean = float(np.mean([value for value, _ in kept]))
    sums: dict = {}
    for value, cluster in kept:
        sums[cluster] = sums.get(cluster, 0.0) + value - mean
    count = len(sums)
    if count < 2:
        return mean, math.nan, len(kept)
    return mean, math.sqrt(sum(s * s for s in sums.values()) * count / (count - 1)) / len(kept), len(kept)


def summarize(items: dict[str, dict], measure: str) -> dict[str, float]:
    """A measure over a model's items: its mean, clustered standard error, median and count."""
    rows = [row for row in items.values() if measure in row["values"]]
    values = [row["values"][measure] for row in rows]
    mean, se, n = clustered(values, [row["conversation"] for row in rows])
    return {"mean": mean, "se": se, "median": float(np.nanmedian(values)) if n else math.nan, "n": n}


def paired_bootstrap(a: dict[str, dict], b: dict[str, dict], measure: str, draws: int = DRAWS, seed: int = SEED,
                     only: set[str] | None = None) -> dict:
    """The mean of a − b on `measure` over the items both have (of `only`, if given), and its
    95% interval from resampling their conversations with replacement, every item of a drawn
    conversation with it."""
    shared = [i for i in sorted(set(a) & set(b)) if only is None or i in only
              if not math.isnan(a[i]["values"].get(measure, math.nan)) and not math.isnan(b[i]["values"].get(measure, math.nan))]
    by_conversation: dict = {}
    for i in shared:
        by_conversation.setdefault(a[i]["conversation"], []).append(a[i]["values"][measure] - b[i]["values"][measure])
    if len(by_conversation) < 2:
        return {"difference": math.nan, "low": math.nan, "high": math.nan, "items": len(shared), "conversations": len(by_conversation)}
    sums = np.array([sum(d) for d in by_conversation.values()])
    counts = np.array([len(d) for d in by_conversation.values()])
    drawn = np.random.default_rng(seed).integers(0, len(sums), size=(draws, len(sums)))
    means = sums[drawn].sum(axis=1) / counts[drawn].sum(axis=1)
    low, high = np.percentile(means, [2.5, 97.5])
    return {"difference": float(sums.sum() / counts.sum()), "low": float(low), "high": float(high),
            "items": len(shared), "conversations": len(by_conversation)}


def analysis(models: dict[str, dict[str, dict]]) -> dict:
    """Every number the report shows."""
    out: dict = {"models": {}, "pairs": [], "reference": {}}
    for model, items in models.items():
        measures = sorted({measure for row in items.values() for measure in row["values"]})
        out["models"][model] = {
            "items": len(items), "conversations": len({row["conversation"] for row in items.values()}),
            "own_floor": sum(row.get("own_floor", False) for row in items.values()),
            "measures": {m: summarize(items, m) for m in measures},
        }
    # A configuration named `model+something` is compared with `model` alone, not ranked among the models.
    names = [name for name in models if "+" not in name]
    for i, first in enumerate(names):
        for second in names[i + 1:]:
            for measure in CLOSENESS:
                out["pairs"].append({"a": first, "b": second, "measure": measure}
                                    | paired_bootstrap(models[first], models[second], measure))
    out["variants"] = []
    for variant in models:
        base = variant.partition("+")[0]
        if variant == base or base not in models:
            continue
        # Where the model, run as the app runs it, had to cut the conversation, and where it didn't.
        cut = {i for i, row in models[base].items() if row["values"].get("experience.cut") == 1}
        for where, only in (("every item", None), ("items the app's rule cut", cut), ("items it didn't", set(models[base]) - cut)):
            for measure in CLOSENESS:
                out["variants"].append({"a": variant, "b": base, "where": where, "measure": measure}
                                       | paired_bootstrap(models[variant], models[base], measure, only=only))
    return out


def separated(pair: dict) -> bool:
    """Whether a difference's 95% interval leaves out zero."""
    return pair["low"] > 0 or pair["high"] < 0


def _number(value: float, share: bool = False) -> str:
    if value is None or math.isnan(value):
        return "\u2013"
    if share:
        return f"{100 * value:.0f}%"
    if abs(value) < 10:
        return f"{value:.3f}"
    if abs(value) < 100:
        return f"{value:.1f}"
    return f"{value:.0f}"


def _cell(measures: dict, key: str, se: bool = True) -> str:
    entry = measures.get(key)
    if entry is None:
        return "\u2013"
    name = key.split(".")[-1].removeprefix("reference_")
    text = _number(entry["mean"], name in SHARES)
    if name in MEDIANS:
        text += f" ({_number(entry['median'])})"
    return text + (f" \u00b1 {_number(entry['se'])}" if se and not math.isnan(entry["se"]) else "")


def _table(head: list[str], rows: list[list[str]]) -> str:
    return "\n".join(["| " + " | ".join(head) + " |", "|" + "---|" * len(head)] + ["| " + " | ".join(row) + " |" for row in rows])


def markdown(result: dict, names: dict[str, str] | None = None, facts: dict[str, dict] | None = None) -> str:
    """The tables, in Markdown. `names`: what to call each model; `facts`: what `run.py` noted
    about each run (memory, load time)."""
    names, facts = names or {}, facts or {}

    def called(model: str) -> str:
        return names.get(model, model)

    models = result["models"]
    # How many items a model had a floor from their own conversation: the fewest and the most.
    own_floor = sorted({v.get("own_floor", 0) for v in models.values()})
    own_floor_note = ""
    if own_floor and own_floor[-1]:
        fewest, most = own_floor[0], own_floor[-1]
        span = str(most) if fewest == most else f"{fewest} to {most}"
        own_floor_note = (f"; where the draw fell in the item's own conversation ({span} "
                          "items a model), the item has no floor and no net, since a reply from the same conversation is about the same things")
    parts = ["## Closeness to the reference replies\n\nMeans, \u00b1 a standard error clustered by conversation. "
             "The floor is the same reply against another item's reference, drawn at random" + own_floor_note + ".\n"]
    parts.append(_table(
        ["model", "items", "conversations", "embedding", "its floor", *list(CLOSENESS.values())[1:]],
        [[called(m), str(v["items"]), str(v["conversations"]), _cell(v["measures"], "embedding.raw"),
          _cell(v["measures"], "embedding.floor"), *[_cell(v["measures"], key) for key in list(CLOSENESS)[1:]]]
         for m, v in models.items()]))

    parts.append("\n## Differences between models\n\nMean difference (first \u2212 second) over the items both replied to; "
                 f"95% interval from {DRAWS:,} paired bootstrap draws of conversations. **Bold**: the interval leaves out zero.\n")
    pairs: dict[tuple[str, str], dict[str, dict]] = {}
    for pair in result["pairs"]:
        pairs.setdefault((pair["a"], pair["b"]), {})[pair["measure"]] = pair

    def difference(pair: dict) -> str:
        if math.isnan(pair["difference"]):
            return "\u2013"
        text = f"{pair['difference']:+.3f} [{pair['low']:+.3f}, {pair['high']:+.3f}]"
        return f"**{text}**" if separated(pair) else text

    parts.append(_table(["first", "second", *CLOSENESS.values()],
                        [[called(a), called(b), *[difference(by[m]) for m in CLOSENESS]] for (a, b), by in pairs.items()]))
    parts.append(f"\n{sum(map(separated, result['pairs']))} of {len(result['pairs'])} differences are separated; the rest are not. "
                 "The intervals are not adjusted for how many comparisons there are. In plain words, by measure:\n")
    for measure, heading in CLOSENESS.items():
        apart = [f"{called(a)} above {called(b)}" if by[measure]["low"] > 0 else f"{called(b)} above {called(a)}"
                 for (a, b), by in pairs.items() if separated(by[measure])]
        parts.append(f"- **{heading}**: " + ("separated: " + "; ".join(apart) + ". " if apart else "no pair is separated. ")
                     + (f"Not separated: the other {len(pairs) - len(apart)}." if apart and len(apart) < len(pairs) else ""))

    if result.get("variants"):
        parts.append("\n## A configuration that is not the app's, against the app's\n\nMean difference (the configuration \u2212 the "
                     "model as the app runs it), with the same intervals. Where the app's rule didn't cut the conversation, both "
                     "read the same prompt with the same seed.\n")
        # A measure can count fewer items than the others (a floor drawn from the item's own conversation is
        # left out of it), so a row is the configuration and where, and shows the most items any measure had.
        by_where: dict[tuple[str, str], dict[str, dict]] = {}
        for entry in result["variants"]:
            by_where.setdefault((entry["a"], entry["where"]), {})[entry["measure"]] = entry
        parts.append(_table(["configuration", "over", "items", *CLOSENESS.values()],
                            [[called(a), where, str(max(entry["items"] for entry in by.values())),
                              *[difference(by[m]) for m in CLOSENESS]] for (a, where), by in by_where.items()]))

    parts.append("\n## Sanity anchors\n")
    floors = [v["measures"]["embedding.floor"]["mean"] for v in models.values() if "embedding.floor" in v["measures"]]
    if floors:
        parts.append(f"- The floor: a reply is {min(floors):.3f} to {max(floors):.3f} close (embedding) to a reference it wasn't "
                     "written for. Only what a model adds above its own floor (net) says it answered this message.")
    for (a, b), by in pairs.items():
        if {a, b} == set(ANCHORS):
            sign = 1 if a == ANCHORS[0] else -1
            # Which way each measure separates the pair, if it does: the stronger model above, or the weaker.
            stronger = [CLOSENESS[m] for m, pair in by.items() if (pair["low"] > 0 if sign > 0 else pair["high"] < 0)]
            weaker = [CLOSENESS[m] for m, pair in by.items() if (pair["high"] < 0 if sign > 0 else pair["low"] > 0)]
            neither = [CLOSENESS[m] for m in by if CLOSENESS[m] not in stronger + weaker]
            parts.append(f"- Sensitivity: {called(ANCHORS[0])} less {called(ANCHORS[1])}, the deliberately weaker model: "
                         + "; ".join(f"{CLOSENESS[m]} {sign * pair['difference']:+.3f}" for m, pair in by.items()) + ". "
                         + (f"The stronger is separated above the weaker on: {', '.join(stronger)}. " if stronger else "")
                         + (f"The weaker is separated above the stronger on: {', '.join(weaker)}: there the measure runs "
                            "against the models' size, and says little about which is better. " if weaker else "")
                         + (f"Not separated on: {', '.join(neither)}: there the measure doesn't show the gap between a model and "
                            "one half its size, so a smaller gap between two others is beyond it. " if neither else ""))

    if models:
        any_model = next(iter(models.values()))["measures"]
        parts.append("\n## Shape\n\nPlain counts per reply (means); shares are the share of replies. "
                     "The first row is the reference replies to the same items.\n")
        rows = [["reference", *[_cell(any_model, f"reply_shape.reference_{key}", se=False) if key != "log_length_ratio" else "0"
                                for key in SHAPE]]]
        rows += [[called(m), *[_cell(v["measures"], f"reply_shape.{key}", se=False) for key in SHAPE]] for m, v in models.items()]
        parts.append(_table(["", *SHAPE.values()], rows))

        parts.append("\n## Replying, on this computer\n\nMeans per reply (medians in brackets); shares are the share of "
                     "replies. Seconds to the first visible word include reading the whole prompt and the thought; the app "
                     "reads the conversation ahead of the message, so the column after it is the wait once the prompt is read.\n")
        parts.append(_table(["model", *EXPERIENCE.values(), "GPU MiB (peak)", "memory MiB (peak)", "load s"],
                            [[called(m), *[_cell(v["measures"], f"experience.{key}", se=False) for key in EXPERIENCE],
                              *[str(facts.get(m, {}).get(key, "\u2013")) for key in ("vram_mib_peak", "rss_mib_peak", "load_seconds")]]
                             for m, v in models.items()]))
    return "\n".join(parts) + "\n"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("logs", type=Path)
    parser.add_argument("--out", type=Path, help="write the tables here (Markdown) instead of printing them")
    parser.add_argument("--json", type=Path, help="write every number here")
    args = parser.parse_args()
    from models import MODELS

    result = analysis(load(args.logs))
    text = markdown(result, {key: model.name for key, model in MODELS.items()}, run_facts(args.logs))
    if args.json:
        args.json.write_text(json.dumps(result, indent=1).replace("NaN", "null") + "\n")
    if args.out:
        args.out.write_text(text)
    else:
        print(text)


if __name__ == "__main__":
    main()
