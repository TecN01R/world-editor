"""Runs llama.cpp's server for one model, set up as the app sets up its own.

The server is the release the app links (`BUILD`), on one GPU, bound to 127.0.0.1 with a
key of its own. Its settings follow `LlamaModel.load` in App/Sources/AI/LlamaModel.swift:
a 16,384-token context, one conversation at a time, batches of 512, every layer on the GPU,
the model memory-mapped with its large tables read on demand, sliding-window layers keeping
only their window; thinking on and capped as `--reasoning-budget` caps it; nothing kept
between requests.
"""
from __future__ import annotations

import ctypes
import os
import secrets
import signal
import socket
import subprocess
import time
from pathlib import Path

import httpx

import app_prompt
from models import Model

BUILD = "b12633"
ROOT = Path(__file__).resolve().parent.parent
# Where the big files live, on disk and out of git: binaries, models, caches.
WORK = Path(os.environ.get("MODEL_PICK_WORK", ROOT / "build" / "model-pick"))
LLAMA = WORK / "llama" / f"llama-{BUILD}"
MODELS = WORK / "models"
# The app's cap on a thought (`LlamaModel.thinkingBudget`).
THINKING_BUDGET = 128
# The machine is shared: a run starts only with this much memory available and the GPU free
# (one job on it at a time), and stops if the server passes these.
MIN_AVAILABLE_GB = 10
MAX_GPU_IN_USE_MIB = 1000
MAX_VRAM_MIB = 7000
MAX_RSS_MIB = 8000
# What `fewer_layers` leaves free on the GPU when the model loads: the room to the limit above,
# and what a server was seen to grow by as it works.
FIT_MARGIN_MIB = 2700
# Made-up words for the text a model warms up on, and that `run.py check` tries it with.
MADE_UP_WORDS = "harbour tide bell fisher salt rope lantern gull storm net quay mist keel anchor reef widow chapel oar brine shoal".split()


def check_room() -> None:
    """Raises unless there is memory to start in and nothing else is using the GPU."""
    if available_gb() < MIN_AVAILABLE_GB:
        raise MemoryError(f"only {available_gb():.1f} GB of memory available; {MIN_AVAILABLE_GB} wanted to start")
    if gpu_used_mib() > MAX_GPU_IN_USE_MIB:
        raise MemoryError(f"the GPU is in use ({gpu_used_mib()} MiB): one job on it at a time")


def available_gb() -> float:
    """MemAvailable, as `free -g` shows it."""
    for line in Path("/proc/meminfo").read_text().splitlines():
        if line.startswith("MemAvailable:"):
            return int(line.split()[1]) / 1024 / 1024
    raise RuntimeError("no MemAvailable in /proc/meminfo")


def gpu_used_mib(pid: int | None = None) -> int:
    """The memory in use on the NVIDIA GPU: by the process `pid`, or by every process."""
    query = "--query-gpu=memory.used" if pid is None else "--query-compute-apps=pid,used_memory"
    out = subprocess.run(["nvidia-smi", query, "--format=csv,noheader,nounits"], capture_output=True, text=True, check=True).stdout
    if pid is None:
        return int(out.split()[0])
    return sum(int(used) for line in out.splitlines() for owner, _, used in [line.partition(",")] if owner.strip() == str(pid))


def _child_setup() -> None:
    # The server ends with the run that started it, however that ends, and is first in line if
    # the machine runs out of memory (the shared machine's rule for long jobs).
    ctypes.CDLL("libc.so.6", use_errno=True).prctl(1, signal.SIGTERM)  # PR_SET_PDEATHSIG
    Path("/proc/self/oom_score_adj").write_text("600")


class LlamaServer:
    def __init__(self, model: Model, log: Path, fewer_layers: bool = False, gpu: str = "NVIDIA", threads: int = 4):
        self.model = model
        self.log = log
        # The remedy for a model that doesn't fit the GPU whole: llama.cpp puts on it as many
        # layers as leave `FIT_MARGIN_MIB` free, and runs the rest on the processor.
        self.fewer_layers = fewer_layers
        self.gpu = gpu
        self.threads = threads
        self.key = secrets.token_urlsafe(24)
        self.url = ""
        self.process: subprocess.Popen | None = None
        self.load_seconds = 0.0
        self.peak_vram_mib = 0
        self.peak_rss_mib = 0
        # Third-party Vulkan layers (overlays, frame generation) stay out of the server; they
        # also change the order devices are listed in, so the GPU is found by name.
        self.env = os.environ | {"LD_LIBRARY_PATH": str(LLAMA), "VK_LOADER_LAYERS_DISABLE": "~implicit~",
                                 "LLAMA_API_KEY": self.key}

    def device(self) -> str:
        """The device llama.cpp calls the GPU whose name has `gpu` in it."""
        listing = subprocess.run([str(LLAMA / "llama-server"), "--list-devices"], env=self.env,
                                 capture_output=True, text=True).stdout
        for line in listing.splitlines():
            name, _, description = line.strip().partition(": ")
            if self.gpu.lower() in description.lower():
                return name
        raise RuntimeError(f"llama.cpp lists no device named {self.gpu!r}:\n{listing}")

    def start(self, timeout: float = 300) -> None:
        file = self.model.path(MODELS)
        if not file.exists():
            raise FileNotFoundError(f"{file}: run fetch.py first")
        check_room()
        with socket.socket() as probe:   # a free high port
            probe.bind(("127.0.0.1", 0))
            port = probe.getsockname()[1]
        command = [
            str(LLAMA / "llama-server"), "-m", str(file), "--alias", self.model.key,
            "--host", "127.0.0.1", "--port", str(port), "--cors-origins", "localhost", "--no-webui", "--no-slots", "--offline",
            "-c", str(app_prompt.CONTEXT_TOKENS), "-np", "1", "-b", "512", "-ub", "512",
            "--device", self.device(), "-t", str(self.threads),
            *(["-ngl", "auto", "--fit", "on", "--fit-target", str(FIT_MARGIN_MIB)] if self.fewer_layers
              else ["-ngl", "all", "--fit", "off"]),
            "--load-mode", "mmap", "--lazy-mode", "on",
            "--jinja", "--reasoning", "on", "--reasoning-budget", str(THINKING_BUDGET),
            "--cache-ram", "0", "--ctx-checkpoints", "0",
        ]
        self.log.parent.mkdir(parents=True, exist_ok=True)
        began = time.monotonic()
        with self.log.open("a") as out:
            self.process = subprocess.Popen(command, env=self.env, stdout=out, stderr=subprocess.STDOUT,
                                            start_new_session=True, preexec_fn=_child_setup)
        self.url = f"http://127.0.0.1:{port}"
        while True:
            if self.process.poll() is not None:
                raise RuntimeError(f"llama-server exited with {self.process.returncode} while loading: see {self.log}")
            try:
                if httpx.get(self.url + "/health", trust_env=False, timeout=2).status_code == 200:
                    break
            except httpx.HTTPError:
                pass
            if time.monotonic() - began > timeout:
                self.stop()
                raise TimeoutError(f"llama-server did not load {self.model.key} in {timeout:.0f} s: see {self.log}")
            time.sleep(0.5)
        self.load_seconds = time.monotonic() - began
        self.warm_up()
        self.check_memory()

    def warm_up(self) -> None:
        """Has the model read and write a little made-up text, twice. The GPU driver compiles
        what a model needs the first time it is used (some 20 seconds, once a model): that
        happens here, not in the first reply that is timed."""
        body = {"messages": [{"role": "user", "content": " ".join(MADE_UP_WORDS[n * 7 % 20] for n in range(900))}],
                "max_tokens": 16, "cache_prompt": False, "seed": 1}
        for _ in range(2):
            httpx.post(self.url + "/v1/chat/completions", json=body, headers={"Authorization": f"Bearer {self.key}"},
                       trust_env=False, timeout=600).raise_for_status()

    def check_memory(self) -> None:
        """Notes the server's memory, and stops the run if it passes the shared machine's limits."""
        assert self.process is not None
        status = Path(f"/proc/{self.process.pid}/status").read_text()
        rss = next(int(line.split()[1]) for line in status.splitlines() if line.startswith("VmRSS:")) // 1024
        vram = gpu_used_mib(self.process.pid)
        self.peak_rss_mib, self.peak_vram_mib = max(self.peak_rss_mib, rss), max(self.peak_vram_mib, vram)
        if vram > MAX_VRAM_MIB or rss > MAX_RSS_MIB:
            self.stop()
            raise MemoryError(f"llama-server passed the limits: {vram} MiB on the GPU, {rss} MiB of memory")

    def properties(self) -> dict:
        """The server's own account of itself: its build, and the model's chat template."""
        response = httpx.get(self.url + "/props", headers={"Authorization": f"Bearer {self.key}"}, trust_env=False, timeout=10)
        response.raise_for_status()
        return response.json()

    def stop(self) -> None:
        if self.process is None or self.process.poll() is not None:
            return
        self.process.terminate()
        try:
            self.process.wait(timeout=20)
        except subprocess.TimeoutExpired:
            self.process.kill()
            self.process.wait()

    def __enter__(self) -> "LlamaServer":
        self.start()
        return self

    def __exit__(self, *_: object) -> None:
        self.stop()
