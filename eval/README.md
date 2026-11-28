# Comparing phone-sized models for the companion

Which on-device model best reproduces replies the writer already had and liked? This suite
answers with comparisons only: each model replies to the writer's real messages, run the way
the app runs its model, and each reply is compared with the reply a reference assistant
actually gave. No model judges anything, there is no rubric of our own, and no prompt or
setting is tuned to raise a score. The measures are published, reference-based ones; the
writer decides at the end by reading replies blind.

It is built on [Inspect AI](https://inspect.aisi.org.uk) (UK AI Security Institute, MIT).
Nothing in this folder is data or results: the test set, the logs and the report are the
writer's and stay in `private/`, which git ignores.

## The test set

JSONL, one item a line:

| field | |
|---|---|
| `id` | the item's name |
| `set` | which set it belongs to (`main` is run by default) |
| `conversation` | a number: items from one conversation share it (they aren't independent) |
| `context` | the conversation so far, `[{role, content}]`, the writer (`user`) first, then alternating |
| `prompt` | the writer's message |
| `reference` | the reply to compare with |

Anything else on a line is ignored, except `year`, `model` and `thinking`, which are kept
with the item as facts about the reference.

## Running it

```sh
python3 -m venv build/model-pick/venv
build/model-pick/venv/bin/pip install -r eval/requirements.txt
py=build/model-pick/venv/bin/python

$py eval/fetch.py                      # llama.cpp's server, the models, the scorers' models
$py eval/run.py check --logs LOGS                                 # each model loads and replies (made-up text)
$py eval/run.py all --dataset SET.jsonl --logs LOGS               # replies and scores, a model at a time
$py eval/analyze.py LOGS --out LOGS/analysis.md                   # tables and comparisons
$py eval/report.py LOGS --out REPORT.md                           # those, and worked examples to read
$py eval/blind.py LOGS --out ITEMS.jsonl                          # items for a blind reading
$py eval/taste/taste.py ITEMS.jsonl --testset SET.jsonl --players KEY… --out PAGE.html   # the page to read them on
$py eval/taste/serve.py PAGE.html --picks PICKS.json              # or serve it to a phone (a page made with --send-picks)
$py eval/taste/picks.py PICKS.json --items ITEMS.jsonl            # the ranking from the reader's picks
```

`--models KEY…` runs some of the models in `models.py`, in that order; `--limit N` runs N
items drawn at random (a trial). `all` is `generate` then `score` for each model in turn, so
a stop loses one model at most; it waits for memory and a free GPU before each, notes each
model in `LOGS/progress.txt`, and goes on from the items it has when run again. `LOGS`, the
report and the blind items hold the writer's words: keep them under `private/`.
`inspect view --log-dir LOGS` shows any reply with its conversation, thought, timings and
scores.

A model too big for the GPU, or one that passes the memory limits in `server.py` twice, is
run with fewer layers on the GPU (llama.cpp's `--fit`); the run's notes say so.

`fetch.py` is the only step that uses the network, and only to download public files, each
checked against a published SHA-256. `generate` and `score` run in a network namespace with
nothing but loopback, so no library can send a conversation anywhere.

Everything large (the virtual environment, llama.cpp, the models, caches) goes in
`build/model-pick/`, which git ignores (`MODEL_PICK_WORK` moves it).

## How a model is run

As the app runs its own (`App/Sources/AI/LlamaModel.swift`, `Companion.ask`,
`CompanionPrompt.plain`), on llama.cpp's server from the release the app links:

- The prompt is one system line, `The writer is talking about their world “My World” as a
  whole.`, then the conversation as chat messages, through the chat template in the model's
  GGUF. No instructions of ours, no tools.
- The context is 16,384 tokens. A conversation that leaves fewer than 1,000 of them for the
  reply is cut to its newest exchanges within 24,000 characters, then 12,000, the last
  exchange always kept and cut down if it alone is too long. `app_prompt.py` is a port of
  the app's code for this, counting characters as Swift does.
- The model thinks before it replies, its thought capped at 128 tokens
  (`--reasoning-budget 128`). The thought and the reply are kept apart.
- Sampling is the maker's recommendation for thinking mode, from its model card
  (`models.py`), with nothing of llama.cpp's defaults; the seed comes from the item's id, so
  every model gets the same one. One default does remain: where a card gives a presence
  penalty, llama.cpp applies it over its last 64 tokens, which may not be the stretch the
  maker's own runtime counts.
- One reply per item. A reply may run to 2,304 new tokens, thought included (the app has no
  limit but its context); any that reach it are counted.

`check_parity.py` proves the port: `parity/` is a small Swift program built on the app's own
WriterKit that prints the prompt the app would make of each conversation, and the check
compares it with the port's, character for character, and (with `--server`, the address of
llama.cpp's server holding the app's model) with what the server renders from the app's model
file:

```sh
swift build -c release --package-path eval/parity --scratch-path build/model-pick/swift-build
$py eval/check_parity.py build/model-pick/swift-build/release/parity            # made-up edge cases
$py eval/check_parity.py build/model-pick/swift-build/release/parity SET.jsonl  # a test set
```

Run it again whenever the app's prompt code changes.

What differs from the phone: the GPU backend (Vulkan here, Metal there); no tools are
declared, so the prompt is shorter by their declarations; the reply's length guard; and a
fixed seed where the app draws a new one each time.

## What is measured

On the words alone, Markdown taken off (`text.strip_markdown`):

- **Embedding closeness**: cosine similarity of the reply and the reference with
  Qwen3-Embedding-0.6B. Reported raw and net of a floor: the same reply's similarity to
  another item's reference, drawn at random once per item, since long texts in one manner
  look alike whatever they say. Where the draw fell in the item's own conversation the item
  has no floor and no net: a reply from the same conversation is about the same things.
- **BERTScore** precision, recall and F with `microsoft/deberta-xlarge-mnli`, by the
  `bert-score` package with its defaults. The model reads 512 tokens, so texts are scored in
  pieces of whole paragraphs of at most 400 tokens: for recall each piece of the reference
  takes its best-matching piece of the reply, for precision the reverse, pieces weighted by
  their length (`scorers.bertscore_pieces`).
- **ROUGE-L F**, a lexical control (`rouge-score`, its defaults).

On the Markdown, plain counts with no judgement in them, each beside the same count for the
references: words, log length ratio, headings, list items, bold spans, tables, rule lines,
emoji, whether it ends with a question, ends with an offer to do more, has a question at all.

And what replying was like on this computer: seconds to the first visible word, tokens of
thought and of reply, tokens a second read and written, and how often a conversation had to
be cut. Timings are shown with their medians: the GPU driver compiles what a model needs the
first time it meets a new shape of work, which makes a few replies seconds slower. A phone's
speeds are measured on the phone, not estimated from these.

Every measure is reported per model as a mean with a standard error clustered by
conversation. `analyze.py` then compares every pair of models on each closeness measure with
a paired bootstrap over conversations (10,000 draws) and says which differences are
separated (the 95% interval leaves out zero) and which are not. Two anchors say what the
numbers are worth: the floor, and the gap between a model and a deliberately weaker one
(`ANCHORS` in `analyze.py`): a measure that can't separate those can't rank the rest.

## The blind reading

The measures say how close a reply is to the reference; whether it is a reply the writer
would rather have had is theirs to say. `blind.py` draws items every model replied to (a
model's empty replies are counted in the tables, not shown), and `taste/taste.py` makes one
page of them: each screen shows the writer's message, the exchange before it to open, and two
replies with no names, one pair of players an item, every pair as often as the others. The
players are the reference and the models named with `--players` (without it, every key in the
items, `model+something` configurations too). The reader picks a reply or calls them the same.
The page fetches nothing when it opens (its Markdown renderer, marked, is inside it), keeps the
picks in the reader's browser, and saves them to a file when asked: which reply was picked each
time, not the replies. For a reader on a phone, a page made with `taste.py --send-picks` is
served by `taste/serve.py` on the local network, at an address with a random token in it, and
sends that same record back at each pick into the file `--picks` names; stop the server when the
reading is done. `taste/picks.py` ranks the players from that file as Chatbot Arena ranks
its models (Bradley-Terry, a tie half a win each way), with intervals from a bootstrap of the
picks by conversation. The page quotes the test set: `taste.py` only writes it inside a folder
named `private` (unless given `--anywhere`), and `serve.py` only serves a page, and keeps picks, inside one.

## Adding a model

One entry in `MODELS` in `models.py`: the repository, revision, file and its SHA-256, and the
sampling its card recommends. `fetch.py KEY` downloads and checks it; `run.py check --models
KEY` shows whether it loads, takes the app's conversations and keeps its thought apart; then
`run.py all --models KEY` adds its replies and scores to the logs.

A key of the form `model+something` is a configuration of `model` to compare with it (the
same file, run differently): `analyze.py` sets it against `model` alone and leaves it out of
the comparison between models. `nemotron-3.5-bolt-e4b+context` is one: not how the app runs,
but the app's model given as many of the newest exchanges as its context holds, to measure
what the app's cut to 24,000 characters costs.

## Tests

```sh
cd eval && ../build/model-pick/venv/bin/python -m unittest discover -s tests -t .
```

They use made-up text only. The blind reading's page is read through in a stand-in for a
browser when jsdom is there (`npm install --prefix eval/taste jsdom`); without it that one
test is skipped.
