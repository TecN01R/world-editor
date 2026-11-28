"""The scorers: how close a reply is to the reference reply, by published reference-based
measures, and plain counts of its shape and of what replying was like. No model judges
anything and nothing here is a rubric: every number is a comparison with the reference or
a count.

Closeness is measured on the words alone (`text.strip_markdown`); shape on the Markdown.
An empty reply scores 0 on every closeness measure, as bert-score scores an empty candidate.
Every measure reports its mean and a standard error clustered by conversation (items from
one conversation aren't independent); `analyze.py` compares models.
"""
from __future__ import annotations

import functools
import os

from inspect_ai.scorer import Score, Scorer, Target, mean, scorer, stderr
from inspect_ai.solver import TaskState

from models import BERT, EMBEDDER
from text import chunks, log_length_ratio, shape, strip_markdown

# DeBERTa reads 512 tokens: texts are scored in pieces of at most this many.
CHUNK_TOKENS = 400
# Pieces DeBERTa reads at once: fewer than bert-score's 64, for the room it takes on a shared GPU.
BERT_BATCH = 16

METRICS = [mean(), stderr(cluster="conversation")]
NAN = float("nan")


def _snapshot(model: tuple[str, str]) -> str:
    """The model's files in the local cache (`fetch.py` puts them there): never downloaded here."""
    from huggingface_hub import snapshot_download

    return snapshot_download(model[0], revision=model[1], local_files_only=True)


def _device() -> str:
    import torch

    torch.set_num_threads(int(os.environ.get("MODEL_PICK_THREADS", "4")))
    return "cuda" if torch.cuda.is_available() else "cpu"


@functools.cache
def _embedder():
    import torch
    from sentence_transformers import SentenceTransformer

    # 32-bit arithmetic: the published weights are 16-bit, whose cosines come out in coarse steps.
    return SentenceTransformer(_snapshot(EMBEDDER), device=_device(), model_kwargs={"torch_dtype": torch.float32})


def _hand_back() -> None:
    """Gives the GPU back what the last text took, so what is held there stays near the size
    of the model itself (texts of every length otherwise leave it holding far more)."""
    import torch

    if torch.cuda.is_available():
        torch.cuda.empty_cache()


@functools.lru_cache(maxsize=8192)
def _embedding(text: str):
    # One text at a time, as a document (no instruction), so nothing depends on what it is batched with.
    vector = _embedder().encode(text, convert_to_tensor=True, normalize_embeddings=True).double().cpu()
    _hand_back()
    return vector


def cosine(a: str, b: str) -> float:
    return float(_embedding(a) @ _embedding(b))


@scorer(metrics={"*": METRICS})
def embedding() -> Scorer:
    """Cosine similarity of the reply and the reference in Qwen3-Embedding-0.6B's space: `raw`;
    the same reply against another item's reference, drawn at random (`task.floor_pairs`):
    `floor`, what length and a shared manner alone give; and `net`, raw less floor."""

    async def score(state: TaskState, target: Target) -> Score:
        reply = strip_markdown(state.output.completion)
        if not reply:
            return Score(value={"raw": 0.0, "floor": 0.0, "net": 0.0})
        raw = cosine(reply, strip_markdown(target.text))
        floor = cosine(reply, strip_markdown(state.metadata["floor_reference"]))
        return Score(value={"raw": raw, "floor": floor, "net": raw - floor})

    return score


@functools.cache
def _bert_scorer():
    import bert_score

    # bert-score's own choice of layer for this model, and its defaults: no idf weighting, no
    # rescaling against a baseline.
    layers = bert_score.utils.model2layers[BERT[0]]
    made = bert_score.BERTScorer(model_type=_snapshot(BERT), num_layers=layers, lang="en", device=_device())
    made._tokenizer.model_max_length = 512   # the tokenizer's files give none, which bert-score can't truncate to
    return made


def bertscore_pieces(reply: str, reference: str) -> dict[str, float]:
    """BERTScore between two texts longer than the model reads. Each is cut into pieces of
    whole paragraphs, at most `CHUNK_TOKENS` tokens (`text.chunks`), and every piece of the
    reply is scored against every piece of the reference by bert-score. Recall: each piece of
    the reference takes its recall against the reply piece that recalls it best, and the
    pieces are averaged by their length in tokens. Precision: each piece of the reply takes
    its precision against the reference piece it is most precise against, averaged the same
    way. F is their harmonic mean."""
    scorer_ = _bert_scorer()

    def count(text: str) -> int:
        return len(scorer_._tokenizer.encode(text, add_special_tokens=False))

    ours, theirs = chunks(reply, count, CHUNK_TOKENS), chunks(reference, count, CHUNK_TOKENS)
    if not ours or not theirs:
        return {"precision": 0.0, "recall": 0.0, "f": 0.0}
    pairs = [(mine, other) for mine in ours for other in theirs]
    precision, recall, _ = scorer_.score([mine for mine, _ in pairs], [other for _, other in pairs], batch_size=BERT_BATCH)
    _hand_back()
    precision, recall = precision.double().view(len(ours), len(theirs)), recall.double().view(len(ours), len(theirs))
    ours_tokens = precision.new_tensor([count(piece) for piece in ours])
    theirs_tokens = precision.new_tensor([count(piece) for piece in theirs])
    p = float((precision.max(dim=1).values * ours_tokens).sum() / ours_tokens.sum())
    r = float((recall.max(dim=0).values * theirs_tokens).sum() / theirs_tokens.sum())
    return {"precision": p, "recall": r, "f": 2 * p * r / (p + r) if p + r > 0 else 0.0}


@scorer(metrics={"*": METRICS})
def bertscore() -> Scorer:
    """BERTScore precision, recall and F with microsoft/deberta-xlarge-mnli (`bertscore_pieces`)."""

    async def score(state: TaskState, target: Target) -> Score:
        return Score(value=bertscore_pieces(strip_markdown(state.output.completion), strip_markdown(target.text)))

    return score


@functools.cache
def _rouge():
    from rouge_score import rouge_scorer

    return rouge_scorer.RougeScorer(["rougeL"])   # its defaults: no stemming


@scorer(metrics=METRICS)
def rouge_l() -> Scorer:
    """ROUGE-L F (the longest common subsequence of words): a lexical control."""

    async def score(state: TaskState, target: Target) -> Score:
        reply = strip_markdown(state.output.completion)
        return Score(value=_rouge().score(strip_markdown(target.text), reply)["rougeL"].fmeasure if reply else 0.0)

    return score


@scorer(metrics={"*": METRICS})
def reply_shape() -> Scorer:
    """Plain counts of the reply's layout (`text.shape`), each beside the same count for the
    reference (`reference_…`), and the log of the ratio of their lengths in words."""

    async def score(state: TaskState, target: Target) -> Score:
        ours, theirs = shape(state.output.completion), shape(target.text)
        return Score(value=ours | {f"reference_{name}": count for name, count in theirs.items()}
                     | {"log_length_ratio": log_length_ratio(ours["words"], theirs["words"])})

    return score


@scorer(metrics={"*": METRICS})
def experience() -> Scorer:
    """What replying was like on this computer, as the provider measured it: seconds to the
    first visible word (reading the whole prompt, then the thought), and of that the seconds
    after the prompt was read (the app reads the conversation ahead of the message); tokens
    of thought and of reply; tokens a second read and written; whether the conversation had
    to be cut (and by the app's rule, to its last 24,000 or 12,000 characters), or didn't fit
    at all; and whether the reply was empty, or stopped by the suite's guard or the context
    filling up."""

    async def score(state: TaskState, target: Target) -> Score:
        facts = state.output.metadata or {}
        timings = facts.get("timings") or {}
        first_word, read_ms = facts.get("first_word_seconds"), timings.get("prompt_ms")
        kept = state.store.get("kept", 0)
        whole = kept == 0 and state.store.get("exchanges_kept", 0) == state.store.get("exchanges", 0)
        return Score(value={
            "first_word_seconds": NAN if first_word is None else first_word,
            "first_word_after_reading_seconds": NAN if first_word is None or read_ms is None else first_word - read_ms / 1000,
            "thought_tokens": facts.get("thought_tokens", NAN),
            "reply_tokens": facts.get("reply_tokens", NAN),
            "read_tokens_per_second": timings.get("prompt_per_second", NAN),
            "write_tokens_per_second": timings.get("predicted_per_second", NAN),
            "prompt_tokens": state.store.get("prompt_tokens", NAN),
            "cut": float(not whole and not state.store.get("too_long", False)),
            "cut_to_24000": float(kept == 24000),
            "cut_to_12000": float(kept == 12000),
            "too_long": float(state.store.get("too_long", False)),
            "empty_reply": float(not state.output.completion.strip()),
            "hit_token_guard": float(state.output.stop_reason == "max_tokens"),
            "filled_context": float(state.output.stop_reason == "model_length"),
        })

    return score


SCORERS = {"embedding": embedding, "bertscore": bertscore, "rouge_l": rouge_l, "reply_shape": reply_shape,
           "experience": experience}
# The scorers in the passes `run.py score` makes, so that only one of the two models that
# measure closeness is on the GPU at a time.
PASSES = [["embedding", "rouge_l", "reply_shape", "experience"], ["bertscore"]]


def all_scorers() -> list[Scorer]:
    return [make() for make in SCORERS.values()]


def release() -> None:
    """Gives back the memory the scorers' models hold, on the GPU and off it."""
    import gc

    for cached in (_embedder, _embedding, _bert_scorer):
        cached.cache_clear()
    gc.collect()
    _hand_back()
