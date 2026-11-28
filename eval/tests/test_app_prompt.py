"""The port of the app's prompt rule, on made-up conversations. `check_parity.py` compares
it with the app's own code; these pin down what that agreement means."""
import asyncio
import unittest

import app_prompt
from app_prompt import excerpt, exchanges, fit, gemma_plain, messages, recent, system_line, trimmed


def talk(*pairs):
    context = []
    for said, answered in pairs:
        context += [{"role": "user", "content": said}, {"role": "assistant", "content": answered}]
    return context


class Rule(unittest.TestCase):
    def test_the_system_line_names_the_world(self):
        self.assertEqual(system_line(), "The writer is talking about their world \u201cMy World\u201d as a whole.")
        self.assertEqual(system_line("  Tide\n water "), "The writer is talking about their world \u201cTide water\u201d as a whole.")
        self.assertTrue(system_line("w" * 90).endswith("w" * 80 + "\u2026\u201d as a whole."))

    def test_the_whole_conversation_when_nothing_limits_it(self):
        chat = messages(talk(("one", "two"), ("three", "four")), "five", None)
        self.assertEqual([(m["role"], m["content"]) for m in chat[1:]],
                         [("user", "one"), ("assistant", "two"), ("user", "three"), ("assistant", "four"), ("user", "five")])
        self.assertEqual(chat[0], {"role": "system", "content": system_line()})

    def test_an_exchange_is_what_the_companion_said_then_the_answer(self):
        self.assertEqual(exchanges(talk(("one", "two")), "three"), [("", "one"), ("two", "three")])
        with self.assertRaises(ValueError):
            exchanges([{"role": "assistant", "content": "hello"}], "hi")
        with self.assertRaises(ValueError):
            exchanges([{"role": "user", "content": "hello"}], "hi")

    def test_the_newest_exchanges_that_fit_are_kept(self):
        turns = exchanges(talk(("a" * 10, "b" * 10), ("c" * 10, "d" * 10)), "e" * 10)
        # Newest first: (d, e) is 20, (b, c) makes 40, ("", a) makes 50.
        self.assertEqual(len(recent(turns, 50)), 5)
        self.assertEqual([role for role, _ in recent(turns, 49)], ["assistant", "user", "assistant", "user"])
        self.assertEqual([text[0] for _, text in recent(turns, 39)], ["d", "e"])
        self.assertEqual([text[0] for _, text in recent(turns, 15)], ["d", "e"])   # the last one always

    def test_the_last_exchange_is_cut_down_if_it_alone_is_too_long(self):
        kept = recent(exchanges(talk(("hello", "word " * 3000)), "and now?"), 12000)
        self.assertEqual([role for role, _ in kept], ["assistant", "user"])
        self.assertIn("\n[\u2026]\n", kept[0][1])
        self.assertLessEqual(len(kept[0][1]), 12000 + 5)
        self.assertEqual(kept[1][1], "and now?")

    def test_an_excerpt_opens_and_ends_at_words(self):
        self.assertIsNone(excerpt("short", 5))
        text = "alpha beta gamma delta epsilon zeta eta theta"
        self.assertEqual(excerpt(text, 20), "alpha\n[\u2026]\nzeta eta theta")
        # A character is what Swift counts as one: a flag, a family, a letter with its accent.
        flag = "\U0001F1EC\U0001F1E7"
        self.assertEqual(excerpt((flag + " ") * 20, 8), f"{flag}\n[\u2026]\n{flag} {flag}")

    def test_control_tokens_stay_words(self):
        self.assertEqual(gemma_plain("a <|turn> and <turn|> and <bos>"), "a <\u200b|turn> and <turn|\u200b> and <\u200bbos>")
        self.assertEqual(gemma_plain("2 < 3 | 4 > 1"), "2 < 3 | 4 > 1")

    def test_turns_are_trimmed_as_foundation_trims(self):
        self.assertEqual(trimmed("\u200b\u00a0 x\u3000\r\n"), "x")
        self.assertEqual(trimmed("\ufeffx"), "\ufeffx")
        self.assertEqual(messages([], "  hi \n", None)[-1]["content"], "hi")


class Fit(unittest.TestCase):
    def fitted(self, tokens_by_kept):
        async def count(chat):
            return tokens_by_kept[sum(len(m["content"]) for m in chat[1:]) > 24000, sum(len(m["content"]) for m in chat[1:]) > 12000]

        context = talk(*[("q" * 500, "a" * 2500)] * 20)   # 60,000 characters
        return asyncio.run(fit(context, "last", count))

    def test_room_for_the_reply(self):
        self.assertTrue(app_prompt.fits(16384 - 1000))
        self.assertFalse(app_prompt.fits(16384 - 999))

    def test_the_whole_conversation_when_it_fits(self):
        self.assertIsNone(self.fitted({(True, True): 15384}).kept)

    def test_cut_to_24000_then_12000_characters(self):
        self.assertEqual(self.fitted({(True, True): 15385, (False, True): 9000}).kept, 24000)
        self.assertEqual(self.fitted({(True, True): 15385, (False, True): 15385, (False, False): 4000}).kept, 12000)
        with self.assertRaises(app_prompt.PromptTooLong):
            self.fitted({(True, True): 15385, (False, True): 15385, (False, False): 15385})


class Fill(unittest.TestCase):
    """The rule the app's is compared with: as many of the newest exchanges as fit."""

    def filled(self, context, prompt="last", tokens_per_character=1.0):
        async def count(chat):
            return int(sum(len(m["content"]) for m in chat[1:]) * tokens_per_character)

        return asyncio.run(app_prompt.fill(context, prompt, count))

    def test_the_whole_conversation_when_it_fits(self):
        fitted = self.filled(talk(*[("q" * 500, "a" * 2500)] * 5))   # 15,004 characters, a token each
        self.assertEqual(len(fitted.messages), 12)

    def test_the_most_whole_exchanges_that_fit(self):
        fitted = self.filled(talk(*[("q" * 500, "a" * 2500)] * 20))   # 60,004
        # The newest is ("a…", "last"), 2,504; each one before it adds 3,000: four more make 14,504.
        self.assertEqual([m["role"] for m in fitted.messages], ["system"] + ["assistant", "user"] * 5)
        self.assertEqual((fitted.prompt_tokens, fitted.kept), (14504, None))
        self.assertEqual(fitted.messages[-1]["content"], "last")

    def test_a_last_exchange_too_long_alone_is_cut_as_the_app_cuts_it(self):
        fitted = self.filled(talk(("hello", "word " * 8000)), tokens_per_character=1.0)   # 40,000 characters
        self.assertEqual(fitted.kept, 12000)
        self.assertIn("[\u2026]", fitted.messages[1]["content"])


if __name__ == "__main__":
    unittest.main()
