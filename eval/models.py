"""The models compared, each a 4-bit GGUF a phone would hold. Adding one is one entry in `MODELS`.

Each runs the way the app runs its model: llama.cpp's server with the chat template in the
GGUF, thinking on with the thought capped (`server.py`), and its maker's recommended sampling
for thinking mode, from its model card. `sampling` holds only what the card names: `request`
turns it into the server's sampler chain, so none of llama.cpp's own defaults (top-k 40,
min-p 0.05) or the defaults a GGUF carries get in.
"""
from __future__ import annotations

from dataclasses import dataclass, field, replace
from pathlib import Path


@dataclass(frozen=True)
class Model:
    key: str
    name: str
    # Where the file comes from: a Hugging Face repository, one revision of it, and the file.
    repo: str
    revision: str
    file: str
    sha256: str
    bytes: int
    # The maker's sampling for thinking mode: temperature, top_p, and where the card gives
    # them, top_k and presence_penalty.
    sampling: dict[str, float]
    # Arguments for the model's chat template, where its card asks for one on every request.
    template: dict[str, object] = field(default_factory=dict)
    # How a conversation too long for the context is cut: "app" (`app_prompt.fit`, as the app
    # does) or "fill" (`app_prompt.fill`: a configuration to compare with, not the app's).
    rule: str = "app"
    note: str = ""

    def path(self, models: Path) -> Path:
        # A configuration named `model+something` runs the same file as `model`.
        return models / self.key.partition("+")[0] / self.file

    def request(self) -> dict[str, object]:
        """The sampling as llama.cpp's server takes it: a chain of only the samplers the card
        names, in llama.cpp's order (penalties, top-k, top-p, temperature), as the app builds
        its own (top-p, temperature)."""
        chain, body = [], {}
        if self.sampling.get("presence_penalty"):
            chain.append("penalties")
            body |= {"presence_penalty": self.sampling["presence_penalty"], "frequency_penalty": 0.0, "repeat_penalty": 1.0}
        if self.sampling.get("top_k"):
            chain.append("top_k")
        chain += ["top_p", "temperature"]
        body |= {
            "samplers": chain,
            "temperature": self.sampling["temperature"],
            "top_p": self.sampling["top_p"],
            "top_k": int(self.sampling.get("top_k", 0)),
            "min_p": 0.0,
        }
        if self.template:
            body["chat_template_kwargs"] = dict(self.template)
        return body


MODELS: dict[str, Model] = {
    m.key: m
    for m in [
        Model(
            key="nemotron-3.5-bolt-e4b",
            name="NVIDIA Nemotron 3.5 Bolt E4B",
            repo="bartowski/NVIDIA-Nemotron-3.5-Bolt-E4B-GGUF",
            revision="7a243bc11b80212594a71d2ecddde5798a43e265",
            file="NVIDIA-Nemotron-3.5-Bolt-E4B-Q4_K_M.gguf",
            sha256="5f0f982d11bc1408783d13e4440b06e6c1e989024ac26f9a2999cb4c496bedcc",
            bytes=5_162_292_576,
            sampling={"temperature": 1.0, "top_p": 0.95},
            note="The app's model: the file, revision and checksum in App/Sources/AI/LlamaModel.swift.",
        ),
        Model(
            key="gemma-4-e4b",
            name="Google Gemma 4 E4B",
            repo="google/gemma-4-E4B-it-qat-q4_0-gguf",
            revision="4b4a2c1d584be7264f87aac328a1bc739ce81b6c",
            file="gemma-4-E4B_q4_0-it.gguf",
            sha256="676c35070db6dbe52f93e9c864ee0fba4eddea94b9c875d9cb10daff453fbaee",
            bytes=5_154_941_280,
            sampling={"temperature": 1.0, "top_p": 0.95, "top_k": 64},
        ),
        Model(
            key="gemma-4-e2b",
            name="Google Gemma 4 E2B",
            repo="google/gemma-4-E2B-it-qat-q4_0-gguf",
            revision="675cff42a74c774d6cb76f76d8eacb49b48c9b93",
            file="gemma-4-E2B_q4_0-it.gguf",
            sha256="fa401b55b07ee70a54c6dae3903c783a6e65064312529ea57175cb5f8dec6634",
            bytes=3_349_516_256,
            sampling={"temperature": 1.0, "top_p": 0.95, "top_k": 64},
            note="The deliberately weaker anchor: its gap to E4B is the measures' sensitivity.",
        ),
        Model(
            key="qwen3.5-4b",
            name="Alibaba Qwen3.5-4B",
            repo="unsloth/Qwen3.5-4B-GGUF",
            revision="e87f176479d0855a907a41277aca2f8ee7a09523",
            file="Qwen3.5-4B-Q4_K_M.gguf",
            sha256="00fe7986ff5f6b463e62455821146049db6f9313603938a70800d1fb69ef11a4",
            bytes=2_740_937_888,
            sampling={"temperature": 1.0, "top_p": 0.95, "top_k": 20, "presence_penalty": 1.5},
            note="Its card's thinking mode for general tasks.",
        ),
        Model(
            key="spark-x2.6-4b",
            name="Spark-X2.6-4B",
            repo="XHToken/Spark-X2.6-4B-GGUF",
            revision="9d716770ac7477776de5f891f70cdf98b003a5cd",
            file="Spark-X2.6-4B-Q4_K_M.gguf",
            sha256="91cb2811aebb47ac916aa619d27d4cdd7f4143106b7917accb8ead4cd7f5cbd9",
            bytes=3_543_441_312,
            sampling={"temperature": 1.0, "top_p": 0.95},
        ),
        Model(
            key="k2-horizon-3.7b",
            name="K2-Horizon-3.7B",
            repo="IFM/K2-Horizon-3.7B-GGUF",
            revision="839b82cdd4e8b7c824b509172ae0cd1fab56576e",
            file="K2-Horizon-4B-Q4_K_M.gguf",
            sha256="07773aed93890d4f5d08b421430000d5c8d73cefc74fbdc32e67d820f23207b2",
            bytes=3_156_598_144,
            sampling={"temperature": 1.0, "top_p": 0.95},
            template={"reasoning_effort": "high"},
            note="Its card asks for reasoning_effort high on every request (also the template's default). "
            "The template in the GGUF takes earlier replies as they are: it gives each an empty thought.",
        ),
        Model(
            key="ling-3.0-tiny",
            name="inclusionAI Ling-3.0-tiny",
            repo="inclusionAI/Ling-3.0-tiny-GGUF",
            revision="01b850e29ed5b44e2b810160ff980a9bb353296f",
            file="Ling-3.0-tiny-Q4_K_M.gguf",
            sha256="246d67d45f5b0c7447ca0ce0bdb8b46b8a47b593c5068635dc16422c051d7be9",
            bytes=4_823_894_944,
            sampling={"temperature": 1.0, "top_p": 0.95, "top_k": 20},
        ),
    ]
}

# NOT how the app runs today: the app's model with the newest exchanges that fill its context,
# in place of the app's fall from the whole conversation to its last 24,000 characters. It
# measures what that cut costs.
MODELS["nemotron-3.5-bolt-e4b+context"] = replace(
    MODELS["nemotron-3.5-bolt-e4b"], key="nemotron-3.5-bolt-e4b+context",
    name="NVIDIA Nemotron 3.5 Bolt E4B, context filled (not the app's rule)", rule="fill",
    note="Not how the app runs: the newest exchanges that fit the 15,384-token prompt limit.")

# The models the scorers measure with, each at one revision (repository, revision).
EMBEDDER = ("Qwen/Qwen3-Embedding-0.6B", "97b0c614be4d77ee51c0cef4e5f07c00f9eb65b3")
BERT = ("microsoft/deberta-xlarge-mnli", "5b07a9086c1dbb79981ff7b05b4d1ad83b3af51c")
