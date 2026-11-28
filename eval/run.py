"""Runs the comparison: replies from each model, then their scores.

    python run.py check --logs DIR [--models KEY…]
    python run.py all --dataset SET.jsonl --logs DIR [--models KEY…] [--limit N]
    python run.py generate --dataset SET.jsonl --logs DIR [--models KEY…] [--limit N]
    python run.py score --logs DIR [--models KEY…] [--again]

`check` loads each model and tries on made-up text what a run will ask of it. `generate`
starts llama.cpp's server for one model at a time (`server.py`), has it reply to every item
(`task.py`) and stops it; an interrupted run goes on from the items it has. `score` runs the
scorers (`scorers.py`) over the logs once no server is using the GPU. `all` does both a
model at a time, so a stop loses one model at most, and notes each in DIR/progress.txt. Then
`analyze.py` compares the models.

All of them run where there is no network but this machine's own loopback (a network
namespace), so nothing in a test set can leave it, whatever a library might try.
"""
from __future__ import annotations

import argparse
import asyncio
import collections
import hashlib
import json
import os
import socket
import sys
import threading
import time
from pathlib import Path

import httpx

import server as llama
from server import WORK

# A model is given up on after this many starts that added no reply, and moved to fewer
# layers on the GPU after this many stops for passing the memory limits.
FRUITLESS_STARTS = 3
STOPS_BEFORE_FEWER_LAYERS = 2


def isolate() -> None:
    """Starts over inside a network namespace that has only loopback, and checks it. Root in
    a first namespace brings loopback up; a second maps back to the user, so the GPU driver
    and everything else see who they always see."""
    if os.environ.get("MODEL_PICK_NETWORK") != "loopback":
        os.environ["MODEL_PICK_NETWORK"] = "loopback"
        inside = 'ip link set lo up && user="$1" group="$2" && shift 2 && exec unshare --user --map-user="$user" --map-group="$group" "$@"'
        os.execvp("unshare", ["unshare", "--user", "--map-root-user", "--net", "sh", "-c", inside, "sh",
                              str(os.getuid()), str(os.getgid()), sys.executable, *sys.argv])
    try:
        socket.create_connection(("1.1.1.1", 443), timeout=2).close()
    except OSError:
        return
    sys.exit("the network is reachable from here: not running")


def environment(logs: Path) -> None:
    """Caches on disk, nothing fetched, nothing reported; what Inspect keeps beside its logs
    (traces) goes with them."""
    for folder in ("tmp", "cache"):
        (WORK / folder).mkdir(parents=True, exist_ok=True)
    os.environ |= {
        "HF_HOME": str(WORK / "hf"), "HF_HUB_OFFLINE": "1", "TRANSFORMERS_OFFLINE": "1",
        "HF_HUB_DISABLE_TELEMETRY": "1", "DO_NOT_TRACK": "1", "TOKENIZERS_PARALLELISM": "false",
        "TMPDIR": str(WORK / "tmp"), "XDG_CACHE_HOME": str(WORK / "cache"), "XDG_DATA_HOME": str(logs / ".inspect"),
        "TRITON_DEFAULT_FP_FUSION": "1",
    }
    os.environ.pop("INSPECT_TELEMETRY", None)
    Path("/proc/self/oom_score_adj").write_text("600")   # the shared machine's rule for long jobs


def alone() -> object:
    """Makes this the only run of the suite on the machine (one job on the GPU at a time):
    exits if another holds the lock. The lock lasts as long as what this returns."""
    import fcntl

    lock = (WORK / "run.lock").open("w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        sys.exit("another run of the suite is going: one at a time")
    return lock


def note(logs: Path, line: str) -> None:
    """A line of progress, on the terminal and in the logs' progress.txt: numbers and names only."""
    print(line, flush=True)
    with (logs / "progress.txt").open("a") as file:
        file.write(f"{time.strftime('%Y-%m-%d %H:%M')} {line}\n")


def wait_for_room(logs: Path) -> None:
    """Waits until there is memory to start in and nothing else is on the GPU."""
    waiting = False
    while True:
        try:
            llama.check_room()
            return
        except MemoryError as error:
            if not waiting:
                note(logs, f"waiting: {error}")
                waiting = True
            time.sleep(60)


def replied(logs: Path, model: str) -> tuple[set[str], collections.Counter]:
    """The items `model` has replied to in the logs so far, and what stopped the others in
    its latest log (the error, shortened, and how often)."""
    from inspect_ai.log import list_eval_logs, read_eval_log, read_eval_log_sample_summaries

    done: set[str] = set()
    errors: collections.Counter = collections.Counter()
    for info in sorted(list_eval_logs(str(logs)), key=lambda info: info.name):
        header = read_eval_log(info.name, header_only=True).eval
        if header.task == "companion" and header.model == f"llama-server/{model}":
            summaries = read_eval_log_sample_summaries(info.name)
            done |= {str(summary.id) for summary in summaries if summary.error is None}
            errors = collections.Counter(str(summary.error)[:160] for summary in summaries if summary.error is not None)
    return done, errors


def replies(args: argparse.Namespace, key: str) -> dict:
    """Has the model `key` reply to every item it hasn't yet, starting its server again if it
    stops, with the one remedy for a model too big for the GPU. Returns what it noted."""
    from inspect_ai import eval as inspect_eval
    from inspect_ai.model import get_model

    from models import MODELS
    from task import companion, samples

    spec = MODELS[key]
    wanted = [str(sample.id) for sample in samples(args.dataset, args.set, args.limit)]
    # What an earlier, interrupted run of this model noted is kept and added to.
    saved = args.logs / f"run-{key}.json"
    earlier = json.loads(saved.read_text()) if saved.exists() else {}
    facts: dict = {"starts": 0, "fewer_layers": False, "stops": [], "minutes": 0.0} | earlier | {
        "model": {"name": spec.name, "repo": spec.repo, "revision": spec.revision, "file": spec.file, "sha256": spec.sha256},
        "request": spec.request(), "rule": spec.rule, "thinking_budget": llama.THINKING_BUDGET, "items": len(wanted),
    }
    began = time.monotonic()
    fruitless = 0
    done, errors = replied(args.logs, key)
    while not done.issuperset(wanted) and fruitless < FRUITLESS_STARTS:
        wait_for_room(args.logs)
        running = llama.LlamaServer(spec, log=args.logs / f"server-{key}.log", fewer_layers=facts["fewer_layers"])
        try:
            running.start()
        except (FileNotFoundError, RuntimeError, MemoryError, TimeoutError, httpx.HTTPError) as error:
            running.stop()
            facts["stops"].append(f"loading: {error}"[:200])
            if facts["fewer_layers"] or isinstance(error, FileNotFoundError):
                break
            facts["fewer_layers"] = True
            note(args.logs, f"{key}: did not load with every layer on the GPU ({str(error)[:120]}): trying with fewer")
            continue
        facts["starts"] += 1
        properties = running.properties()
        facts |= {
            "llama_cpp": properties.get("build_info"),
            "chat_template_sha256": hashlib.sha256(properties.get("chat_template", "").encode()).hexdigest(),
            "context_tokens": properties.get("default_generation_settings", {}).get("n_ctx"),
            "load_seconds": round(running.load_seconds, 1), "vram_mib_loaded": running.peak_vram_mib,
        }
        left = [item for item in wanted if item not in done]
        print(f"{key}: loaded in {running.load_seconds:.0f} s, {running.peak_vram_mib} MiB on the GPU; "
              f"{len(left)} of {len(wanted)} items to reply to", flush=True)
        stop = threading.Event()
        stopped: list[str] = []

        def watch() -> None:
            while not stop.wait(10):
                try:
                    running.check_memory()
                except (MemoryError, OSError) as error:   # past the limits, or the server gone
                    stopped.append(str(error)[:200])
                    return

        watcher = threading.Thread(target=watch, daemon=True)
        watcher.start()
        try:
            model = get_model(f"llama-server/{key}", base_url=running.url, api_key=running.key, memoize=False)
            inspect_eval(companion(dataset=str(args.dataset), which=args.set, limit=args.limit), model=model,
                         sample_id=left, log_dir=str(args.logs), log_format="eval", log_buffer=5, score=False,
                         max_samples=1, fail_on_error=False, display="none", metadata=facts)
        finally:
            stop.set()
            watcher.join()
            running.stop()
        facts["vram_mib_peak"] = max(facts.get("vram_mib_peak", 0), running.peak_vram_mib)
        facts["rss_mib_peak"] = max(facts.get("rss_mib_peak", 0), running.peak_rss_mib)
        before = len(done)
        done, errors = replied(args.logs, key)
        fruitless = 0 if len(done) > before else fruitless + 1
        if stopped:
            facts["stops"].append(stopped[0])
            note(args.logs, f"{key}: stopped at {len(done)} of {len(wanted)} replies ({stopped[0][:120]}): starting again")
            if len(facts["stops"]) >= STOPS_BEFORE_FEWER_LAYERS and not facts["fewer_layers"]:
                facts["fewer_layers"] = True
                note(args.logs, f"{key}: from here with fewer layers on the GPU")
    facts |= {"replies": len(done & set(wanted)), "failed": {} if done.issuperset(wanted) else dict(errors),
              "minutes": round(facts["minutes"] + (time.monotonic() - began) / 60, 1)}
    saved.write_text(json.dumps(facts, indent=1) + "\n")
    return facts


def scores(logs: Path, keys: list[str] | None, again: bool = False) -> int:
    """Scores the logs of the models `keys` (None: every model), a pass of scorers at a time
    so only one of their models is on the GPU. Returns the most memory they held there, in MiB."""
    import torch
    from inspect_ai import score as inspect_score
    from inspect_ai.log import list_eval_logs, read_eval_log, write_eval_log

    import provider  # noqa: F401  (the logs name its model provider)
    import scorers

    wait_for_room(logs)   # the scorers' models go on the GPU: never beside a server
    held = 0
    for names in scorers.PASSES:
        for info in list_eval_logs(str(logs)):
            log = read_eval_log(info.name)
            key = log.eval.model.split("/", 1)[-1]
            if log.eval.task != "companion" or (keys and key not in keys) or not log.samples:
                continue   # another task's, another model's, or a log a stopped run left empty
            have = set() if again or log.results is None else {entry.scorer for entry in log.results.scores}
            todo = [name for name in names if name not in have]
            if not todo:
                continue
            # Scores are added to a log; with --again the first pass replaces what it had.
            action = "overwrite" if again and names is scorers.PASSES[0] else "append"
            scored = inspect_score(log, [scorers.SCORERS[name]() for name in todo], action=action, display="none")
            write_eval_log(scored, info.name)
            print(f"{key}: {', '.join(todo)} for {len(scored.samples or [])} replies in {Path(info.name).name}", flush=True)
        if torch.cuda.is_available():
            # The most the scorers' tensors took, and what the driver has set up for this process besides.
            held = max(held, torch.cuda.max_memory_reserved() // 2**20
                       + max(0, llama.gpu_used_mib(os.getpid()) - torch.cuda.memory_reserved() // 2**20))
            torch.cuda.reset_peak_memory_stats()
        scorers.release()
    return held


def models_of(args: argparse.Namespace) -> list[str]:
    from models import MODELS

    if unknown := [key for key in args.models or [] if key not in MODELS]:
        sys.exit(f"not in models.py: {', '.join(unknown)}")
    return args.models or list(MODELS)


def generate(args: argparse.Namespace) -> None:
    for key in models_of(args):
        facts = replies(args, key)
        print(f"{key}: {facts['replies']} of {facts['items']} replies; peak {facts.get('vram_mib_peak')} MiB on the GPU, "
              f"{facts.get('rss_mib_peak')} MiB of memory", flush=True)


def score(args: argparse.Namespace) -> None:
    print(f"scoring's peak on the GPU: {scores(args.logs, args.models, args.again)} MiB", flush=True)


def everything(args: argparse.Namespace) -> None:
    keys = models_of(args)
    note(args.logs, f"started: {', '.join(keys)}")
    for key in keys:
        try:
            facts = replies(args, key)
        except Exception as error:   # whatever ends one model's run, the next still has its turn
            note(args.logs, f"{key}: failed: {type(error).__name__}: {str(error)[:200]}")
            continue
        line = (f"{key}: {facts['replies']} of {facts['items']} replies in {facts['minutes']} min, {facts['starts']} starts"
                + (", fewer layers on the GPU" if facts["fewer_layers"] else "")
                + f"; peak {facts.get('vram_mib_peak')} MiB on the GPU, {facts.get('rss_mib_peak')} MiB of memory")
        if facts["failed"]:
            line += f"; not replied to: {json.dumps(facts['failed'])}"
        try:
            line += f"; scored (peak {scores(args.logs, [key])} MiB on the GPU)" if facts["replies"] else "; nothing to score"
        except Exception as error:   # one model's scoring must not end the run: `score` does it again later
            line += f"; scoring failed: {type(error).__name__}: {str(error)[:160]}"
        note(args.logs, line)
    note(args.logs, "finished")


def check(args: argparse.Namespace) -> None:
    """Loads each model and tries, on made-up text, what a run will ask of it: the three
    shapes of conversation the app sends, a reply with its thought apart and capped, and a
    long prompt."""
    from inspect_ai.model import GenerateConfig

    import app_prompt
    import provider
    from models import MODELS
    from task import as_chat

    said = [("user", "I have a harbour town where the tide never goes out."),
            ("assistant", "A town where the tide never goes out. What keeps it in?"),
            ("user", "a drowned bell, i think. what would the fishermen believe about it?")]
    shapes = {"whole": said, "begins with a reply": said[1:], "has an empty message": [("user", ""), *said[1:]]}
    words = llama.MADE_UP_WORDS
    long = [("user" if n % 2 == 0 else "assistant", " ".join(words[(n + m * 7) % 20] for m in range(700))) for n in range(16)] + [said[-1]]

    def chat(turns: list[tuple[str, str]]):
        return as_chat([{"role": "system", "content": app_prompt.system_line()}] + [{"role": r, "content": c} for r, c in turns])

    async def tries(api: provider.LlamaServer, running: llama.LlamaServer) -> None:
        for name, turns in shapes.items():
            try:
                print(f"  {name}: {await api.count_tokens(chat(turns))} tokens")
            except RuntimeError as error:
                print(f"  {name}: REFUSED: {str(error)[:300]}")
        rendered = await api.client.render(api.chat(chat(shapes["whole"])), api.spec.template)
        print(f"  the whole one as the model reads it: {rendered!r}")
        for name, turns in (("a reply", shapes["whole"]), ("a reply after a long prompt", long)):
            try:
                output, _ = await api.generate(chat(turns), [], "none", GenerateConfig(seed=1, max_tokens=500))
            except RuntimeError as error:
                print(f"  {name}: FAILED: {str(error)[:300]}")
                continue
            facts, timings = output.metadata or {}, (output.metadata or {}).get("timings", {})
            marks = [mark for mark in ("<think", "</think", "<|channel", "<channel|", "think>") if mark in output.completion]
            running.check_memory()
            print(f"  {name}: read {output.usage.input_tokens} tokens at {timings.get('prompt_per_second', 0):.0f} a second; thought "
                  f"{facts.get('thought_tokens')} tokens, wrote {facts.get('reply_tokens')} at {timings.get('predicted_per_second', 0):.1f} "
                  f"a second, ended by {output.stop_reason}; thinking marks left in the reply: {marks or 'none'}; "
                  f"{running.peak_vram_mib} MiB on the GPU")

    for key in models_of(args):
        wait_for_room(args.logs)
        try:
            with llama.LlamaServer(MODELS[key], log=args.logs / f"check-{key}.log", fewer_layers=args.fewer_layers) as running:
                print(f"{key}: loaded in {running.load_seconds:.0f} s, {running.peak_vram_mib} MiB on the GPU", flush=True)
                asyncio.run(tries(provider.LlamaServer(key, base_url=running.url, api_key=running.key), running))
        except (RuntimeError, MemoryError, TimeoutError, httpx.HTTPError) as error:
            print(f"{key}: DID NOT RUN: {str(error)[:300]}", flush=True)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    commands = parser.add_subparsers(dest="command", required=True)
    for name in ("check", "all", "generate", "score"):
        command = commands.add_parser(name)
        command.add_argument("--logs", type=Path, required=True, help="where Inspect's logs go (keep it private)")
        command.add_argument("--models", nargs="*", help="keys from models.py (default: all)")
        if name in ("all", "generate"):
            command.add_argument("--dataset", type=Path, required=True, help="the test set (JSONL)")
            command.add_argument("--set", default="main", help="which of its sets to run")
            command.add_argument("--limit", type=int, default=0, help="only this many items, drawn at random (a trial)")
        if name == "score":
            command.add_argument("--again", action="store_true", help="score logs that have scores already")
        if name == "check":
            command.add_argument("--fewer-layers", action="store_true", help="as a model too big for the GPU is run")
    args = parser.parse_args()
    args.logs = args.logs.resolve()
    isolate()
    args.logs.mkdir(parents=True, exist_ok=True)
    environment(args.logs)
    lock = alone()   # noqa: F841  (held until the run ends)
    {"check": check, "all": everything, "generate": generate, "score": score}[args.command](args)


if __name__ == "__main__":
    main()
