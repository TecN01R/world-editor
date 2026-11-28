import json
import random
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

TASTE = Path(__file__).resolve().parent.parent / "taste"


def run(*arguments: str, cwd: Path | None = None) -> subprocess.CompletedProcess:
    return subprocess.run(arguments, capture_output=True, text=True, cwd=cwd)


class BlindReading(unittest.TestCase):
    """The page for a blind reading and the ranking of its picks, on made-up text."""

    def setUp(self):
        self.folder = Path(tempfile.mkdtemp())
        self.private = self.folder / "private"
        self.private.mkdir()
        rows = [{"id": f"main-{n:03}", "conversation": n % 3, "prompt": f"a made-up message {n}",
                 "reference": f"## A heading\n\nThe **reference** reply {n}.\n\n| a | b |\n|---|---|\n| 1 | 2 |\n\n<script>window.broken = 1</script>",
                 "replies": {"one": f"A plain reply {n}.", "two": f"1. first\n2. second {n}", "one+longer": "not a player"}}
                for n in range(9)]
        (self.private / "items.jsonl").write_text("\n".join(map(json.dumps, rows)) + "\n")
        (self.private / "set.jsonl").write_text("\n".join(json.dumps(
            {"id": row["id"], "context": [{"role": "user", "content": "long before"}, {"role": "assistant", "content": "then"},
                                          {"role": "user", "content": "just before"}, {"role": "assistant", "content": "and **this**"}]})
            for row in rows) + "\n")
        self.addCleanup(shutil.rmtree, self.folder)

    def build(self, out: Path, *more: str) -> subprocess.CompletedProcess:
        return run(sys.executable, "-I", str(TASTE / "taste.py"), str(self.private / "items.jsonl"), "--out", str(out),
                   "--testset", str(self.private / "set.jsonl"), "--players", "one", "two", "--names", "one=Model One", "two=Model Two",
                   "--reference-name", "The Reference", *more)

    def test_the_page_holds_the_players_asked_for_and_the_exchange_before(self):
        built = self.build(self.private / "page.html")
        self.assertEqual(built.returncode, 0, built.stderr)
        page = (self.private / "page.html").read_text()
        data = json.loads(page.split('<script id="data" type="application/json">', 1)[1].split("</script>", 1)[0])
        self.assertEqual([player["key"] for player in data["players"]], ["reference", "one", "two"])
        self.assertEqual([player["name"] for player in data["players"]], ["The Reference", "Model One", "Model Two"])
        self.assertEqual(len(data["items"]), 9)
        self.assertEqual(set(data["items"][0]["replies"]), {"reference", "one", "two"})   # a configuration isn't a player
        self.assertEqual([turn["content"] for turn in data["items"][0]["before"]], ["just before", "and **this**"])
        self.assertNotIn("http://", page.split("</style>", 1)[0])   # nothing fetched when it opens
        self.assertEqual(page.count("<script src"), 0)

    def test_the_page_is_only_written_where_the_test_set_may_be(self):
        refused = self.build(self.folder / "page.html")
        self.assertNotEqual(refused.returncode, 0)
        self.assertFalse((self.folder / "page.html").exists())
        self.assertEqual(self.build(self.folder / "page.html", "--anywhere").returncode, 0)

    def test_a_model_with_no_replies_is_refused(self):
        built = run(sys.executable, "-I", str(TASTE / "taste.py"), str(self.private / "items.jsonl"), "--out",
                    str(self.private / "page.html"), "--players", "three")
        self.assertNotEqual(built.returncode, 0)

    def test_the_ranking_follows_the_picks(self):
        rng = random.Random(5)
        true = {"reference": 4.0, "one": 1.0, "two": 0.25}
        picks = []
        for n in range(90):
            left, right = rng.sample(sorted(true), 2)
            picks.append({"item": f"main-{n % 9:03}", "left": left, "right": right,
                          "pick": "tie" if rng.random() < 0.1 else "left" if rng.random() < true[left] / (true[left] + true[right]) else "right"})
        picks.append({"item": "main-000", "left": "one", "right": "two", "pick": "skip"})
        saved = self.private / "picks.json"
        saved.write_text(json.dumps({"set": "x", "picks": picks, "players": [{"key": key, "name": key.title()} for key in true]}))
        ranked = run(sys.executable, "-I", str(TASTE / "picks.py"), str(saved), "--items", str(self.private / "items.jsonl"), "--draws", "300")
        self.assertEqual(ranked.returncode, 0, ranked.stderr)
        self.assertIn("90 picks", ranked.stdout)
        self.assertIn("1 skipped", ranked.stdout)
        order = [line.split("|")[1].strip() for line in ranked.stdout.split("\n\n")[1].splitlines()[2:]]
        self.assertEqual(order, ["Reference", "One", "Two"])
        self.assertIn("| Reference | Two |", ranked.stdout)
        self.assertNotIn("made-up message", ranked.stdout)   # numbers and names only

    @unittest.skipUnless(shutil.which("node"), "needs Node")
    def test_the_pages_own_logic(self):
        tested = run("node", str(TASTE / "logic-test.js"))
        self.assertEqual(tested.returncode, 0, tested.stderr)

    @unittest.skipUnless(shutil.which("node") and (TASTE / "node_modules" / "jsdom").exists(), "needs Node and jsdom (npm install --prefix taste jsdom)")
    def test_the_page_read_through_in_a_browser_stand_in(self):
        self.assertEqual(self.build(self.private / "page.html").returncode, 0)
        read = run("node", str(TASTE / "page-test.js"), str(self.private / "page.html"))
        self.assertEqual(read.returncode, 0, read.stderr)
        self.assertIn("page ok: 9 screens", read.stdout)
        self.assertNotIn("picks sent", read.stdout)
        # A page made to send its picks sends them, and only them.
        self.assertEqual(self.build(self.private / "sending.html", "--send-picks").returncode, 0)
        read = run("node", str(TASTE / "page-test.js"), str(self.private / "sending.html"))
        self.assertEqual(read.returncode, 0, read.stderr)
        self.assertIn("picks sent", read.stdout)

    def test_a_page_sends_its_picks_only_when_made_to(self):
        self.assertEqual(self.build(self.private / "page.html").returncode, 0)
        self.assertIn('"sendsPicks": false', (self.private / "page.html").read_text())
        self.assertEqual(self.build(self.private / "sending.html", "--send-picks").returncode, 0)
        self.assertIn('"sendsPicks": true', (self.private / "sending.html").read_text())

    def test_the_server_gives_the_page_at_its_one_address_and_keeps_the_picks(self):
        import threading
        import urllib.error
        import urllib.request

        sys.path.insert(0, str(TASTE))
        self.addCleanup(sys.path.remove, str(TASTE))
        import serve

        picks = self.private / "picks.json"
        reading = serve.server(b"<p>the page</p>", picks, "127.0.0.1", 0, "the-token")
        threading.Thread(target=reading.serve_forever, daemon=True).start()
        self.addCleanup(reading.server_close)
        self.addCleanup(reading.shutdown)
        at = f"http://127.0.0.1:{reading.server_address[1]}"

        def ask(path: str, body: bytes | None = None) -> int:
            try:
                with urllib.request.urlopen(urllib.request.Request(at + path, data=body), timeout=5) as answer:
                    return answer.status
            except urllib.error.HTTPError as refused:
                return refused.code

        with urllib.request.urlopen(at + "/the-token/", timeout=5) as page:
            self.assertEqual((page.status, page.read()), (200, b"<p>the page</p>"))
        # Nothing else is served, not even the same page without its token.
        for path in ("/", "/the-token", "/other/", "/the-token/picks", "/the-token/../the-token/"):
            self.assertEqual(ask(path), 404, path)
        record = {"set": "abc", "started": "2026-01-01T10:00:00Z",
                  "picks": [{"item": "main-001", "left": "one", "right": "two", "pick": "left"}]}
        kept = serve.kept_in(picks, record)
        self.assertEqual(ask("/the-token/picks", json.dumps(record).encode()), 204)
        self.assertEqual(json.loads(kept.read_text()), record)
        # What isn't a record of picks is never written, and picks sent elsewhere aren't taken.
        for body in (b"not json", b"[]", json.dumps({"set": "abc"}).encode(), json.dumps({"set": 1, "picks": []}).encode(),
                     json.dumps({"set": "abc", "picks": ["x"]}).encode()):
            self.assertEqual(ask("/the-token/picks", body), 400, body)
        self.assertEqual(ask("/other/picks", json.dumps(record).encode()), 404)
        self.assertEqual(ask("/the-token/picks", b" " * (serve.MOST + 1)), 413)
        self.assertEqual(json.loads(kept.read_text()), record)
        # A reading's next pick takes its file's place, whole.
        longer = record | {"picks": record["picks"] + [{"item": "main-002", "left": "two", "right": "reference", "pick": "tie"}]}
        self.assertEqual(ask("/the-token/picks", json.dumps(longer).encode()), 204)
        self.assertEqual(len(json.loads(kept.read_text())["picks"]), 2)
        self.assertFalse(kept.with_name(kept.name + ".part").exists())
        # Nothing a reader does loses picks already made: a shorter record of the same reading (one taken
        # back, a reload that kept nothing) leaves the file alone, and a reading begun again, or one on
        # another device, is kept beside it.
        self.assertEqual(ask("/the-token/picks", json.dumps(record | {"picks": []}).encode()), 204)
        self.assertEqual(len(json.loads(kept.read_text())["picks"]), 2)
        again = {"set": "abc", "started": "2026-01-01T11:00:00Z", "picks": []}
        self.assertEqual(ask("/the-token/picks", json.dumps(again).encode()), 204)
        self.assertNotEqual(serve.kept_in(picks, again), kept)
        self.assertEqual(json.loads(serve.kept_in(picks, again).read_text()), again)
        self.assertEqual(len(json.loads(kept.read_text())["picks"]), 2)
        self.assertEqual(sorted(file.name for file in self.private.glob("picks*")), sorted([kept.name, serve.kept_in(picks, again).name]))

    def test_text_that_opens_a_comment_or_closes_a_script_cant_break_the_page(self):
        rows = [json.loads(line) for line in (self.private / "items.jsonl").read_text().splitlines()]
        rows[0]["reference"] = "before <!-- a comment --> after </script><script>window.broken = 2</script>"
        (self.private / "items.jsonl").write_text("\n".join(map(json.dumps, rows)) + "\n")
        self.assertEqual(self.build(self.private / "page.html").returncode, 0)
        page = (self.private / "page.html").read_text()
        data = page[page.index('<script id="data"'):]
        data = data[data.index(">") + 1:data.index("</script>")]
        self.assertNotIn("<!--", data)
        self.assertEqual(json.loads(data)["items"][0]["replies"]["reference"], rows[0]["reference"])

if __name__ == "__main__":
    unittest.main()
