import json
import math
import random
import tempfile
import unittest
from pathlib import Path

import analyze
import task
from models import MODELS


def scored(values_by_item, conversation_of):
    return {item: {"conversation": conversation_of(item), "values": {"m": value}} for item, value in values_by_item.items()}


class Statistics(unittest.TestCase):
    def test_the_clustered_standard_error_is_inspects(self):
        from inspect_ai.scorer._metrics.std import _clustered_stderr

        rng = random.Random(1)
        values = [rng.gauss(0.5, 0.2) for _ in range(120)]
        clusters = [rng.randrange(15) for _ in values]
        mean, se, n = analyze.clustered(values + [math.nan], clusters + [3])
        groups = {}
        for value, cluster in zip(values, clusters):
            groups.setdefault(cluster, []).append(value)
        self.assertEqual(n, 120)
        self.assertAlmostEqual(mean, sum(values) / 120)
        self.assertAlmostEqual(se, _clustered_stderr(list(groups.values())))

    def test_a_constant_difference_has_no_interval(self):
        rng = random.Random(2)
        a = {f"i{n}": rng.random() for n in range(60)}
        b = {item: value - 0.25 for item, value in a.items()}
        conversation = lambda item: int(item[1:]) % 7   # noqa: E731
        result = analyze.paired_bootstrap(scored(a, conversation), scored(b, conversation), "m", draws=500)
        self.assertEqual((result["items"], result["conversations"]), (60, 7))
        for key in ("difference", "low", "high"):
            self.assertAlmostEqual(result[key], 0.25)

    def test_only_shared_and_defined_items_are_compared(self):
        conversation = lambda item: item[0]   # noqa: E731
        a = scored({"a1": 1.0, "a2": 1.0, "b1": 3.0, "b2": math.nan, "c1": 9.0}, conversation)
        b = scored({"a1": 0.0, "a2": 0.0, "b1": 1.0, "b2": 1.0}, conversation)
        result = analyze.paired_bootstrap(a, b, "m", draws=2000)
        self.assertEqual((result["items"], result["conversations"]), (3, 2))
        self.assertAlmostEqual(result["difference"], 4 / 3)
        # Conversations are drawn whole: both a, both b, or one of each.
        self.assertAlmostEqual(result["low"], 1.0)
        self.assertAlmostEqual(result["high"], 2.0)

    def test_noise_around_zero_is_not_separated_and_a_real_gap_is(self):
        rng = random.Random(3)
        conversation = lambda item: int(item[1:]) % 20   # noqa: E731
        a = {f"i{n}": rng.gauss(0, 1) for n in range(200)}
        same = {item: value + rng.gauss(0, 1) for item, value in a.items()}
        worse = {item: value - 1 + rng.gauss(0, 1) for item, value in a.items()}
        none = analyze.paired_bootstrap(scored(a, conversation), scored(same, conversation), "m")
        gap = analyze.paired_bootstrap(scored(a, conversation), scored(worse, conversation), "m")
        self.assertTrue(none["low"] < 0 < none["high"])
        self.assertGreater(gap["low"], 0)

    def test_a_floor_from_the_items_own_conversation_is_no_floor(self):
        values = {"embedding.raw": 0.7, "embedding.floor": 0.5, "embedding.net": 0.2, "rouge_l": 0.1}
        self.assertEqual(analyze.floored(values, False), values)
        own = analyze.floored(values, True)
        self.assertEqual((own["embedding.raw"], own["rouge_l"]), (0.7, 0.1))
        self.assertTrue(math.isnan(own["embedding.floor"]) and math.isnan(own["embedding.net"]))
        # Such an item is left out of the net's mean and counted.
        items = {"a": {"conversation": 1, "values": own, "own_floor": True},
                 "b": {"conversation": 2, "values": values, "own_floor": False},
                 "c": {"conversation": 3, "values": values | {"embedding.net": 0.4}, "own_floor": False}}
        result = analyze.analysis({"one": items})["models"]["one"]
        self.assertEqual(result["own_floor"], 1)
        self.assertEqual(result["measures"]["embedding.net"]["n"], 2)
        self.assertAlmostEqual(result["measures"]["embedding.net"]["mean"], 0.3)
        self.assertEqual(result["measures"]["embedding.raw"]["n"], 3)
        self.assertIn("1 items a model", analyze.markdown(analyze.analysis({"one": items})))

    def test_examples_are_ranked_only_among_items_with_a_net(self):
        import report

        items = {f"i{n:02}": {"values": {"embedding.net": math.nan if n % 4 == 0 else n / 10}} for n in range(21)}
        chosen = report.at_percentiles(items)
        self.assertEqual([p for p, _ in chosen], list(report.PERCENTILES))
        self.assertEqual([item for _, item in chosen], ["i02", "i06", "i10", "i14", "i18"])
        self.assertEqual(report.at_percentiles({"only": {"values": {"embedding.net": math.nan}}}), [])

    def test_the_anchor_says_which_way_a_measure_separates(self):
        def pair(a, b, low, high):
            return [{"a": a, "b": b, "measure": m, "difference": (low + high) / 2, "low": low, "high": high, "items": 9, "conversations": 3}
                    for m in analyze.CLOSENESS]
        strong, weak = analyze.ANCHORS
        blank = {"items": 9, "conversations": 3, "measures": {}}
        for low, high, said, unsaid in ((0.01, 0.03, "The stronger is separated above the weaker", "runs against"),
                                        (-0.03, -0.01, "runs against the models' size", "The stronger is separated"),
                                        (-0.01, 0.02, "Not separated on", "is separated above")):
            for first, second, sign in ((strong, weak, 1), (weak, strong, -1)):   # whichever way round the pair is held
                result = {"models": {first: blank, second: blank}, "variants": [],
                          "pairs": pair(first, second, *sorted((sign * low, sign * high)))}
                text = analyze.markdown(result)
                self.assertIn(said, text)
                self.assertNotIn(unsaid, text)

    def test_the_tables_hold_every_model_and_pair(self):
        rng = random.Random(4)
        measures = [*analyze.CLOSENESS, "embedding.floor", *[f"reply_shape.{k}" for k in analyze.SHAPE],
                    *[f"reply_shape.reference_{k}" for k in analyze.SHAPE], *[f"experience.{k}" for k in analyze.EXPERIENCE]]
        models = {key: {f"i{n}": {"conversation": n % 5, "values": {m: rng.random() for m in measures}} for n in range(30)}
                  for key in ("gemma-4-e4b", "gemma-4-e2b", "other", "other+longer")}
        for n, row in enumerate(models["other"].values()):
            row["values"]["experience.cut"] = float(n % 3 == 0)
        result = analyze.analysis(models)
        # A configuration of a model is compared with that model, not ranked among the models.
        self.assertEqual(len(result["pairs"]), 3 * len(analyze.CLOSENESS))
        self.assertEqual({(entry["where"], entry["items"]) for entry in result["variants"]},
                         {("every item", 30), ("items the app's rule cut", 10), ("items it didn't", 20)})
        text = analyze.markdown(result, {key: model.name for key, model in MODELS.items()})
        for expected in ("Google Gemma 4 E4B", "other", "Sensitivity", "The floor", "reference", "other+longer", "not the app's"):
            self.assertIn(expected, text)

    def test_a_configurations_row_holds_measures_that_counted_different_items(self):
        # An item whose floor came from its own conversation is left out of the net and the floor alone,
        # so those measures compare fewer items than the rest: still one row for the configuration.
        rng = random.Random(5)
        measures = [*analyze.CLOSENESS, "embedding.floor"]
        models = {key: {f"i{n}": {"conversation": n % 5, "values": analyze.floored({m: rng.random() for m in measures}, n < 4)}
                        for n in range(30)} for key in ("other", "other+longer")}
        result = analyze.analysis(models)
        every = {entry["measure"]: entry["items"] for entry in result["variants"] if entry["where"] == "every item"}
        self.assertEqual((every["embedding.net"], every["rouge_l"]), (26, 30))
        rows = [line for line in analyze.markdown(result).splitlines() if line.startswith("| other+longer | every item")]
        self.assertEqual(len(rows), 1)
        self.assertIn("| 30 |", rows[0])


class Items(unittest.TestCase):
    def items(self, count=30):
        return [{"id": f"main-{n:03d}", "set": "main", "conversation": n % 4, "prompt": f"question {n}",
                 "context": [{"role": "user", "content": "hello"}, {"role": "assistant", "content": "hi"}] * (n % 3),
                 "reference": f"reference {n}"} for n in range(count)]

    def test_the_floor_is_another_items_reference_whatever_is_run(self):
        items = self.items()
        pairs = task.floor_pairs(items)
        self.assertTrue(all(pairs[item["id"]]["id"] != item["id"] for item in items))
        self.assertGreater(len({other["id"] for other in pairs.values()}), 10)
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "set.jsonl"
            path.write_text("".join(json.dumps(item) + "\n" for item in items + [{**items[0], "id": "research-000", "set": "research"}]))
            everything, few = task.samples(path), task.samples(path, limit=5)
        self.assertEqual(len(everything), 30)
        self.assertEqual(len(few), 5)
        by_id = {sample.id: sample for sample in everything}
        for sample in few:
            self.assertEqual(sample.metadata["floor_reference"], by_id[sample.id].metadata["floor_reference"])
            self.assertEqual(sample.metadata["floor_reference"], pairs[sample.id]["reference"])
        sample = by_id["main-005"]
        self.assertEqual([(m.role, m.text) for m in sample.input],
                         [("user", "hello"), ("assistant", "hi")] * 2 + [("user", "question 5")])
        self.assertEqual((sample.target, sample.metadata["conversation"]), ("reference 5", 1))

    def test_an_items_seed_is_its_own_and_never_random(self):
        seeds = {task.item_seed(f"main-{n:03d}") for n in range(300)}
        self.assertEqual(len(seeds), 300)
        self.assertTrue(all(0 <= seed < 0xFFFFFFFF for seed in seeds))
        self.assertEqual(task.item_seed("main-000"), task.item_seed("main-000"))


class Models(unittest.TestCase):
    def test_a_request_names_only_the_samplers_the_card_gives(self):
        self.assertEqual(MODELS["nemotron-3.5-bolt-e4b"].request(),
                         {"samplers": ["top_p", "temperature"], "temperature": 1.0, "top_p": 0.95, "top_k": 0, "min_p": 0.0})
        self.assertEqual(MODELS["gemma-4-e4b"].request()["samplers"], ["top_k", "top_p", "temperature"])
        qwen = MODELS["qwen3.5-4b"].request()
        self.assertEqual(qwen["samplers"], ["penalties", "top_k", "top_p", "temperature"])
        self.assertEqual((qwen["presence_penalty"], qwen["repeat_penalty"], qwen["top_k"]), (1.5, 1.0, 20))
        self.assertEqual(MODELS["k2-horizon-3.7b"].request()["chat_template_kwargs"], {"reasoning_effort": "high"})

    def test_every_model_is_pinned(self):
        for model in MODELS.values():
            self.assertRegex(model.revision, r"^[0-9a-f]{40}$")
            self.assertRegex(model.sha256, r"^[0-9a-f]{64}$")
            self.assertTrue(model.file.endswith(".gguf"))


if __name__ == "__main__":
    unittest.main()
