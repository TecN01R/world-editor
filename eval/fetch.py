"""Fetches what the suite runs on, each file checked against a published checksum.

    python fetch.py [MODEL KEY…]      (no keys: every model in models.py)

- llama.cpp's server: the official Linux Vulkan build of the release the app links, checked
  against the SHA-256 GitHub's release API reports for it.
- The models named: one file each from Hugging Face, at the revision and with the SHA-256
  in `models.py`.
- The two models the scorers use, at the revisions in `models.py`.

This is the only part of the suite that uses the network, and it sends nothing but requests
for these public files (Hugging Face's telemetry is switched off).
"""
from __future__ import annotations

import hashlib
import json
import os
import sys
import tarfile
import urllib.request
from pathlib import Path

from models import BERT, EMBEDDER, MODELS
from server import BUILD, LLAMA, MODELS as MODEL_FILES, WORK

ASSET = f"llama-{BUILD}-bin-ubuntu-vulkan-x64.tar.gz"
RELEASE = f"https://api.github.com/repos/ggml-org/llama.cpp/releases/tags/{BUILD}"


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as file:
        while chunk := file.read(8 << 20):
            digest.update(chunk)
    return digest.hexdigest()


def get(url: str) -> bytes:
    with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "curl"}), timeout=60) as response:
        return response.read()


def llama() -> None:
    if (LLAMA / "llama-server").exists():
        return
    asset = next(a for a in json.loads(get(RELEASE))["assets"] if a["name"] == ASSET)
    archive = WORK / "dl" / ASSET
    archive.parent.mkdir(parents=True, exist_ok=True)
    if not archive.exists():
        urllib.request.urlretrieve(asset["browser_download_url"], archive)
    if "sha256:" + sha256(archive) != asset["digest"]:
        archive.unlink()
        sys.exit(f"{ASSET} failed its checksum: removed")
    LLAMA.parent.mkdir(parents=True, exist_ok=True)
    with tarfile.open(archive) as tar:
        tar.extractall(LLAMA.parent, filter="data")
    print(f"llama.cpp {BUILD}: {asset['digest']}")


def models(keys: list[str]) -> None:
    from huggingface_hub import hf_hub_download

    for key in keys:
        model = MODELS[key]
        path = model.path(MODEL_FILES)
        if not path.exists():
            hf_hub_download(model.repo, model.file, revision=model.revision, local_dir=path.parent)
        found = sha256(path)
        if found != model.sha256 or path.stat().st_size != model.bytes:
            sys.exit(f"{key}: {path} is not the file in models.py (SHA-256 {found}, {path.stat().st_size} bytes)")
        print(f"{key}: {model.repo}@{model.revision[:8]} {model.file} {found}")


def scoring() -> None:
    from huggingface_hub import snapshot_download

    for repo, revision in (EMBEDDER, BERT):
        snapshot_download(repo, revision=revision, ignore_patterns=["tf_model.h5", "*.msgpack", "*.onnx"])
        print(f"{repo}@{revision[:8]}")


def main() -> None:
    keys = sys.argv[1:] or list(MODELS)
    if unknown := [key for key in keys if key not in MODELS]:
        sys.exit(f"not in models.py: {', '.join(unknown)}")
    (WORK / "tmp").mkdir(parents=True, exist_ok=True)
    os.environ |= {"HF_HOME": str(WORK / "hf"), "HF_HUB_DISABLE_TELEMETRY": "1", "DO_NOT_TRACK": "1", "TMPDIR": str(WORK / "tmp")}
    llama()
    scoring()
    models(keys)


if __name__ == "__main__":
    main()
