# Model selection and licence validation

Validated 2026-11-20. Your initial picks were treated as suggestions; each
function uses the best-fitting openly licensed model that runs on an iPhone.

| Function | Recommended | Licence | Runtime | Size | Was suggested |
|---|---|---|---|---|---|
| Search by meaning | **Qwen3-Embedding-0.6B** (Q8_0 GGUF) | Apache-2.0 | llama.cpp (MIT) | ~640 MB | EmbeddingGemma 300M |
| Re-ranking (optional) | Qwen3-Reranker-0.6B | Apache-2.0 | llama.cpp | ~640 MB | — |
| Writing companion | **Nemotron 3.5 Bolt E4B** (bartowski's Q4_K_M GGUF) | OpenMDW-1.1 (post-trained from Gemma 4 E4B, Apache-2.0) | llama.cpp (MIT) | 5.2 GB in storage, ~3.5-4 GB in memory | Gemma 4 |
| Facts & continuity | **Apple Foundation Models** (on-device) | System framework | iOS 26+ | 0 (built in) | same |
| Illustration | **Stable Diffusion 1.5** + **ControlNet 1.1** (Core ML) | CreativeML OpenRAIL-M | apple/ml-stable-diffusion | ~2.1 GB + ~0.7 GB | same |

## Why these

**Qwen3-Embedding-0.6B over EmbeddingGemma 300M.** Higher on text retrieval
(Google's own EmbeddingGemma 2 report lists MTEB Multilingual v2: 64.34 for
Qwen3-Embedding-0.6B vs 61.15 for EmbeddingGemma 300M), a 32K-token context so
whole notes embed without chunking, and Apache-2.0. EmbeddingGemma uses the
Gemma Terms of Use: redistribution needs the terms passed on plus a NOTICE,
and §3.2 lets Google "restrict (remotely or otherwise)" use. The cost is size
(~640 MB vs ~300 MB). EmbeddingGemma remains a drop-in alternative if space matters
more than quality.

**Gemma 4 E2B for the companion** (chosen 2026-11-23, replacing Qwen3.5-4B).
On the Duo, E2B writes about 50 tokens a second after a ~12 s first load. It ran
through Hugging Face's AnyLanguageModel (Foundation Models' session API over
llama.cpp), with Gemma's recommended sampling (temperature 1, top-p 0.95, top-k
64, no repetition penalty).

**Gemma 4 E4B was the companion's model** (a trial from 2026-11-23; standard on
2026-11-24, Kevin: "E4B shouldn't be trial now"), the 4.2 GB build
(`unsloth/gemma-4-E4B-it-qat-GGUF`, UD-Q4_K_XL). The Duo holds it in memory,
replying in a few seconds.

**Gemma 4 26B-A4B was the companion's model** (2026-11-24 to 2026-11-25). It
doesn't fit in the phone's memory whole, but only ~4B of its parameters work per
token: TurboFieldfare (Swift + Metal, Apache 2.0) kept ~2 GB in memory and
streamed the experts each token needs from storage. On the Duo it wrote about 7
tokens a second and read its prompt slowly (30 s for 1,650 tokens), and an iPhone
15 Pro would be slower still.

**The 26B, tried again on the higher memory limit** (2026-11-25, debug builds,
removed the same day). With the patched xtool the app has about 6.4 GB on the
Duo, and the 26B kept 32 experts a layer in memory instead of 16. Its first
reply still hadn't finished after more than three minutes, and Kevin dropped
it: "too slow ... go back to the previous model and then continue our search
for an even faster more powerful model". Its download, TurboFieldfare's
installer, had also refused it at first: that installer counted only empty
space, not what iOS clears for a download (6.8 GB of 70).

**Ling-3.0-tiny** (inclusionAI) was tried stock on 2026-11-25 as a faster
alternative and not taken: the bar is faster *and* stronger (Kevin).

**Nemotron 3.5 Bolt E4B is the companion's model** (Kevin, 2026-11-25: "Yes",
after the shortlist for 8 GB+ iPhones). NVIDIA post-trained it from Gemma 4
E4B for multi-turn tool use and instruction following. It runs stock (Kevin:
"only run models stock from now on"), with NVIDIA's thinking cap of 128 tokens.
It reads a prompt in seconds and writes well above reading speed, so it needs
no saved cache, and it fits the 15 Pro's memory.

Getting it ready (2026-11-26): when the companion opens with nothing due from it,
the model is loaded and reads the conversation so far (`warmUp`), and again after
filing has used the model, so a reply reads only the author's new message. A
memory warning unloads it only when the app has less than 1 GB left or is in the
background: iOS warns when the phone as a whole is short, and unloading on every
warning made 11 of 13 replies load the model again (2 to 3 s each).

**Pictures** (Kevin, 2026-11-26: "do pictures"): Gemma 4 E4B's vision projector, as
bartowski ships it beside the model (`mmproj-NVIDIA-Nemotron-3.5-Bolt-E4B-f16.gguf`,
990 MB, pinned revision and SHA-256), downloaded the first time the author attaches a
picture, and run by llama.cpp's mtmd (`Loaded.prompt`, `Loaded.see`), at most 280 tokens a
picture (Gemma 4's own default budget). NVIDIA's card says text in, text out: the
projector was trained with Gemma, not with Nemotron's post-training, so how well it sees
is judged by using it. Pictures are kept as JPEGs (at most 1,536 pixels on the longer
side) in the world's conversations folder, `Pictures/`.

**NVIDIA's DFlash helper** (built 2026-11-30; Kevin: "I'd like to try to get it up to like
45 if possible", from about 27 tokens a second): a 360M-parameter helper
(`nvidia/NVIDIA-Nemotron-3.5-Bolt-E4B-4GB-DFlash`, one BF16 GGUF, 737 MB, pinned revision
and SHA-256) that guesses up to 7 tokens at a time for the model to check in one pass.
NVIDIA measures 3.4 to 3.9 tokens kept a pass on a desktop GPU; on a phone's GPU each
pass of guesses costs more of a token, so the gain is measured on the Duo (below).

- *Installed* quietly, on Wi-Fi, once the model is here: after the model's own download,
  or at the next launch for those who have it (`LlamaModel.fetchHelper`, from `warmUp`).
  Nothing is shown; a failed try is tried again at the next launch.
- *Loaded* with the model, on the GPU, when its file is here and the app would still have
  1.5 GB left with it (`Loaded.attachHelper`); otherwise HELPER SKIPPED, and replies run
  as before. A file that arrives while the model is loaded is used from its next load.
- *How it runs* (`Helper`, the port of llama.cpp b12633's
  `common_speculative_impl_draft_dflash`, whose `common` library the Apple framework
  leaves out): the model hands over its inner state at five of its layers for every token
  it reads, through host memory (the framework has no device-buffer path), and the
  helper reads it into its own cache, so its cache follows the model's. From the model's
  last token the helper guesses a block in one pass, its most likely token at each place.
  The model reads that token and the guesses in one pass and chooses its own token at each
  place in turn, sampled exactly as it would one at a time (its thought's budget included),
  keeping the guesses while its choices agree (`Speculation`, in WriterKit, tested): so it
  writes what it would have written alone. The guesses it didn't keep are taken back from
  both caches. Replies and filing both use it. A picture (read by mtmd) is a gap in the
  helper's cache that it guesses past.
- *If it fails* (won't load, refuses the model's state): HELPER FAILED in the log, the
  helper is dropped, and the model writes a token at a time, as before; a file that won't
  load is removed, to download again.
- *Measured* in each PASS line: `helper yes`, `passes`, `guessed`, `guesses kept`, `tokens
  a pass`, beside the pass's `rate … a second`; SPEED's reply rate compares with today's
  about 27 a second.

Its GGUF names NVIDIA's evaluation licence while the model card says OpenMDW-1.1, to be
settled before the app is offered to anyone but Kevin. Google's Gemma 4 E4B helper (99 MB)
was trained on Gemma, not Bolt. Guessing from earlier text (n-gram lookup) needs no helper
but rarely helps free-flowing thought.

How it runs (`LlamaModel`): llama.cpp's prebuilt Apple framework, release
b12633 (`scripts/fetch-llama.sh`, checksum checked), on the GPU through Metal.
The model is bartowski's 4-bit file
(`bartowski/NVIDIA-Nemotron-3.5-Bolt-E4B-GGUF`,
`NVIDIA-Nemotron-3.5-Bolt-E4B-Q4_K_M.gguf`, 5.2 GB) at one pinned revision with
its SHA-256, rather than NVIDIA's own 4-bit file (6.2 GB, its embeddings at 8 bits).
Its per-layer embeddings (1.9 GB) stay in storage and are read a row at a time
(llama.cpp's lazy reading), so about 2.3 GB of weights are in memory, plus
the conversation's (16,384 tokens, the whole conversation since the limits were
lifted, 2026-11-25; its sliding-window layers keep only their window). With the
increased-memory-limit entitlement (the patched xtool) the Duo gives the app
about 6.4 GB. A follow-up reads only from
where its prompt differs from the last, unless that's further back than the
window still covers, when it reads from the start (as llama.cpp's server does).

The prompt is the model file's own chat template, rendered by the app
(`GemmaChat`, tested against what llama.cpp's server renders from that
template). The model thinks before each reply; once its thought has run
128 tokens, the end of its thought is forced, as llama.cpp's server does with
`--reasoning-budget 128` (`ThinkingBudget`), and each thought after a tool call
gets its own 128. Its tools: `list_pages` and `search_pages` (the world's pages),
`look_up` (Wikipedia), `add_instruction` (the writer's Instructions…) and
`search_document` (a long attached document). There's no budget per tool, only
a guard against a runaway loop (ten calls; then, or if it says nothing, it is
asked once more without the tools). What it looked up shows in its collapsed
thinking. Sampling is NVIDIA's (temperature 1, top-p 0.95, a new seed each
reply); filing is greedy without thinking, which is faster.

The download goes over Wi-Fi only, in one file with HTTP range requests, so
it resumes from where it stopped, even after the app is closed; on cellular,
a hotspot or Low Data Mode it waits and says why. A connection that keeps
failing pauses it (Download Paused). Before it starts it checks there's room
(the rest of the file and half a gigabyte). Once it's all here the whole file
is checked against its SHA-256; a damaged one is removed and the download
offered again. Once the model has loaded, the app deletes the 26B's files
(14.3 GB) and any older models'. iOS gives a background app no GPU, so leaving
the app stops a reply or filing before its next piece of GPU work; once the
author is back, a reply goes on from what it had written and filing starts
over. The screen stays on while the model works.

First measured on the Duo (2026-11-25, `candidates.log`): it loads in 3.3 s;
the memory iOS counts against the app went from 3.46 GB free to 3.15 GB (the
weights read from storage aren't counted), 3.10 GB after a reply; it read a
1,795-token prompt in 1.3 s and wrote 23 tokens a second; the first words came
7.4 s after asking, the load included; filing took 1.1 s. Still to measure: a
long conversation, heat over time, and how it does held to the 15 Pro's memory.

**Updates to the companion's model.** It comes from one pinned revision and
checksum, so the menu offers no updates: a new one arrives with the app.

**Apple Foundation Models for extraction.** Built into iOS (no download),
guided generation returns typed structures, and it runs on the Neural Engine.
iOS 27 can also route the same API to server models (Private Cloud Compute,
third-party providers); the app only ever constructs `SystemLanguageModel.default`.

**SD 1.5 + ControlNet.** The most mature phone-sized diffusion stack with Core
ML conversions, ControlNet conditioning and inpainting masks: exactly the
controls needed to keep unknown areas unpainted. Larger, newer models
(SDXL, SD3.x, FLUX) don't fit an iPhone's memory comfortably and offer less
spatial control at this size. Apple Image Playground can't be constrained.

**The comparison against his own ChatGPT history** (2026-11-28; `eval/`, its numbers in
git-ignored `private/model-pick/`). Kevin, 2026-11-27: "pick the model that best reproduces
those results and that user experience on device". 261 of his world-building turns from 40
conversations were replayed through seven stock models that fit the phone, each run as the
app runs its model, and scored against what ChatGPT actually replied by reference-based
measures (no AI judge, no rubric of ours), with intervals from a paired bootstrap by
conversation. On this computer's GPU:

| Model | embedding, net of floor | BERTScore F | ROUGE-L | words a reply | writes, tokens/s | first word, s |
|---|---|---|---|---|---|---|
| ChatGPT's own replies (the reference) | | | | 373 | | |
| Nemotron 3.5 Bolt E4B (on the phone) | 0.489 | 0.581 | 0.156 | 323 | 52 | 3.3 |
| Qwen3.5-4B | 0.493 | 0.585 | 0.150 | 440 | 60 | 3.6 |
| Ling-3.0-tiny | 0.491 | 0.583 | 0.163 | 459 | 150 | 1.9 |
| Spark-X2.6-4B | 0.488 | 0.581 | 0.152 | 556 | 58 | 3.9 |
| Gemma 4 E4B | 0.479 | 0.577 | 0.150 | 454 | 63 | 2.9 |
| Gemma 4 E2B (the deliberately weaker one) | 0.468 | 0.578 | 0.151 | 449 | 110 | 1.5 |
| K2-Horizon-3.7B | 0.460 | 0.572 | 0.141 | 554 | 49 | 3.1 |

What it says: Nemotron is separated above Gemma 4 E4B, E2B and K2-Horizon on nearly every
measure; Qwen3.5-4B, Ling-3.0-tiny and Spark are not separated from it either way on most
(Qwen a little closer by BERTScore, Nemotron and Ling by ROUGE-L). The measures can tell a
stronger model from a weaker one only on raw embedding, so they do not rank the leaders:
his blind reading does (four models and ChatGPT's own replies, names hidden, ranked as
Chatbot Arena ranks its models). Spark hit the reply-length guard on 13% of items and
K2-Horizon often skipped its thinking; neither is in the reading. Ling writes three times
as fast as Nemotron and starts sooner, so if he reads it as no worse, it meets the bar
(faster and stronger) on the phone, to be measured there.

Filling the model's context with the conversation, in place of the app's cut to its newest
24,000 characters, changed nothing that could be measured (BERTScore F +0.002 on the 137
items the cut touched) and made the first word a third slower: the cut stays.

## Obligations

- **OpenMDW-1.1** (Nemotron 3.5 Bolt E4B): use, change and share freely,
  outputs unrestricted; whoever distributes the model keeps the licence and
  NVIDIA's notices with it. The app downloads it from NVIDIA's repository
  rather than shipping it; Acknowledgements should still carry the licence.
  Its base, Gemma 4 E4B, is Apache-2.0.
- **Apache-2.0** (Qwen and Gemma models) and **MIT** (llama.cpp): include
  the licences and notices in Acknowledgements (the app has none yet).
- **CreativeML OpenRAIL-M** (SD 1.5, ControlNet conversions): show the use
  restrictions (Attachment A) before first download and include the licence.
  Users must agree to the restrictions.
- **Apple Foundation Models:** Apple's acceptable-use requirements for the
  framework apply.

## Not yet done (before any model is enabled)

- Pin the exact file URL and SHA-256 for each model in `ModelCatalog`
  (downloads stay disabled until then).
- Verify that each GGUF/Core ML build loads and runs within memory on the iPhone Duo.
- Confirm the licence of `apple/ml-stable-diffusion` and the exact ControlNet
  1.1 Core ML conversion used, and record it here.
