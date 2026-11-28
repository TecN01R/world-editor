import math
import unittest

from text import chunks, log_length_ratio, shape, strip_markdown

REPLY = """## The Drowned Bell \U0001F514

Here's how the **fishermen** might see it, in *three* ways:

- **A warden:** it holds the tide. See [the old charts](https://example.com/charts "Charts").
- A `curse`, though ~~nobody~~ few say so.
1. First, the bell.
2) Then the tide.

---

| Belief | Who holds it |
|:--|--:|
| The bell **listens** | Net-menders |
| It sleeps | Children \\| elders |

> A quoted line, with snake_case_words and 2 * 3 * 4 left alone.

```python
print("**not bold**")
```

Would you like me to sketch the harbour next? \U0001F642
"""


class StripMarkdown(unittest.TestCase):
    def test_a_reply_becomes_its_words(self):
        self.assertEqual(strip_markdown(REPLY), "\n".join([
            "The Drowned Bell \U0001F514",
            "",
            "Here's how the fishermen might see it, in three ways:",
            "",
            "A warden: it holds the tide. See the old charts.",
            "A curse, though nobody few say so.",
            "First, the bell.",
            "Then the tide.",
            "",
            "Belief Who holds it",
            "",
            "The bell listens Net-menders",
            "It sleeps Children | elders",
            "",
            "A quoted line, with snake_case_words and 2 * 3 * 4 left alone.",
            "",
            'print("**not bold**")',
            "",
            "Would you like me to sketch the harbour next? \U0001F642",
        ]))

    def test_inline_marks(self):
        self.assertEqual(strip_markdown("***both*** and __bold__ and _it_ and **a *nested* one**"), "both and bold and it and a nested one")
        self.assertEqual(strip_markdown("an escaped \\*star\\* stays, and **bold left open"), "an escaped *star* stays, and bold left open")
        self.assertEqual(strip_markdown("![a map](map.png) and <https://example.com> and [ref][1]"), "a map and https://example.com and ref")
        self.assertEqual(strip_markdown("H<sub>2</sub>O<br>and a < b > c"), "H2O and a < b > c")
        self.assertEqual(strip_markdown("[1]: https://example.com\ntext"), "text")

    def test_headings_and_rules(self):
        self.assertEqual(strip_markdown("# One #\n\nTitle\n=====\n\n* * *\n#hashtag stays"), "One\n\nTitle\n\n#hashtag stays")

    def test_plain_text_is_untouched(self):
        plain = "Just a sentence.\n\nAnd another, 3 - 2 = 1."
        self.assertEqual(strip_markdown(plain), plain)
        self.assertEqual(strip_markdown(""), "")


class Shape(unittest.TestCase):
    def test_counts(self):
        counts = shape(REPLY)
        self.assertEqual(counts["headings"], 1)
        self.assertEqual(counts["list_items"], 4)
        self.assertEqual(counts["bold_spans"], 3)   # not the one inside the code block
        self.assertEqual(counts["tables"], 1)
        self.assertEqual(counts["rule_lines"], 1)
        self.assertEqual(counts["emoji"], 2)
        self.assertEqual(counts["ends_with_question"], 1)
        self.assertEqual(counts["ends_with_offer"], 1)
        self.assertEqual(counts["has_question"], 1)
        self.assertEqual(counts["words"], len(strip_markdown(REPLY).split()))

    def test_endings(self):
        self.assertEqual(shape("It rings at dusk.\n\nWhat keeps it there?")["ends_with_question"], 1)
        self.assertEqual(shape("What keeps it there?\n\nIt rings at dusk.")["ends_with_question"], 0)
        self.assertEqual(shape("What keeps it there?\n\nIt rings at dusk.")["has_question"], 1)
        self.assertEqual(shape("Done.\n\nIf you\u2019d like, I can map it. **Just say.**")["ends_with_offer"], 1)
        self.assertEqual(shape("Should I go on?\n\nThe bell is old.")["ends_with_offer"], 0)
        self.assertEqual(shape("They wanted meat today.")["ends_with_offer"], 0)   # "want me to" needs its words whole
        self.assertEqual(shape("\u201cIs it cursed?\u201d \U0001F914")["ends_with_question"], 1)

    def test_emoji(self):
        self.assertEqual(shape("\U0001F1EC\U0001F1E7 \U0001F469\u200d\U0001F469\u200d\U0001F467 \u2694\ufe0f 1\ufe0f\u20e3")["emoji"], 4)
        self.assertEqual(shape("\u2713 \u00a9 \u2192 1 # *")["emoji"], 0)

    def test_empty(self):
        self.assertEqual(shape("")["words"], 0)
        self.assertEqual(shape("")["ends_with_question"], 0)
        self.assertEqual(log_length_ratio(0, 100), math.log(1 / 100))
        self.assertEqual(log_length_ratio(200, 100), math.log(2))


class Chunks(unittest.TestCase):
    count = staticmethod(lambda text: len(text.split()))

    def test_paragraphs_are_packed_in_order(self):
        text = "\n\n".join(" ".join(["w"] * 30) for _ in range(5))
        pieces = chunks(text, self.count, limit=70)
        self.assertEqual([self.count(p) for p in pieces], [60, 60, 30])
        self.assertEqual("\n\n".join(pieces), text)

    def test_a_long_paragraph_is_cut_at_lines_then_sentences_then_words(self):
        lines = "\n".join(" ".join(["w"] * 30) for _ in range(4))
        self.assertEqual([self.count(p) for p in chunks(lines, self.count, limit=70)], [60, 60])
        sentences = " ".join("s " * 9 + "end." for _ in range(10))
        self.assertEqual([self.count(p) for p in chunks(sentences, self.count, limit=25)], [20, 20, 20, 20, 20])
        self.assertEqual([self.count(p) for p in chunks(" ".join(["w"] * 95), self.count, limit=40)], [40, 40, 15])

    def test_nothing_is_lost_and_nothing_is_too_long(self):
        text = REPLY * 7
        pieces = chunks(strip_markdown(text), self.count, limit=50)
        self.assertEqual(" ".join(pieces).split(), strip_markdown(text).split())
        self.assertTrue(all(self.count(p) <= 50 for p in pieces))

    def test_empty(self):
        self.assertEqual(chunks("  \n ", self.count), [])
        self.assertEqual(chunks("one", self.count), ["one"])


if __name__ == "__main__":
    unittest.main()
