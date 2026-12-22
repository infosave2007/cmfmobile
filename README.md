<p align="center">
  <img src="assets/branding/logo_dark.svg#gh-dark-mode-only" alt="Cortiq" width="420"/>
  <img src="assets/branding/logo_light.svg#gh-light-mode-only" alt="Cortiq" width="420"/>
</p>

# CMF Mobile

**Run local AI models on your phone. Serve them to your network. Convert them straight from Hugging Face.**

[![cortiq-core downloads](https://img.shields.io/crates/d/cortiq-core?label=cortiq-core%20downloads&color=2ea44f&logo=rust)](https://crates.io/crates/cortiq-core)
[![Model downloads](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Finfosave2007%2Fcmf%2Fbadges%2Fmodel-downloads.json)](https://huggingface.co/infosave)
[![Flutter](https://img.shields.io/badge/Flutter-3.44-02569B?logo=flutter)](https://flutter.dev)
[![Platforms](https://img.shields.io/badge/platforms-Android%20%7C%20iOS-brightgreen)]()
[![License](https://img.shields.io/badge/license-Apache--2.0-blue)](LICENSE)
[![Protocol](https://img.shields.io/badge/CMF-v2-00d4aa)](https://github.com/infosave2007/cmf)

CMF Mobile is the mobile companion of the [CMF ecosystem](https://github.com/infosave2007/cmf)
(Cortiq Model Format): a Flutter app that turns an Android or iOS device into a
local-first AI workstation — chat, model library, on-device Hugging Face
converter, and an OpenAI-compatible server speaking the CMF protocol.

*Читайте также: [README.ru.md](README.ru.md) — документация на русском.*

---

## Features

### Decisions and an optional oracle

Cortiq Mobile 1.3.3 supports **CMF Decision / Cortiq 0.8.54** alongside chat models.
The library labels **Chat**, **Decisions** and non-standalone **Skill add-ons**.
Loading a decision model opens its skills instead of a chat input.

It also accepts CMF chat models with native **SlidingAttention** layers, such
as Spark-X2.5 q4mix. Cortiq 0.8.54 adds support for compatible ready-to-run
**LFM3 text CMFs** while keeping the structural Q/K/V/O preflight. Download a
preconverted `.cmf` for LFM3: on-device conversion of raw LFM3 checkpoints is
not available yet, and the mobile chat interface accepts text prompts only.

### Record routing and speech-to-text (1.3.6, Cortiq 0.8.56)

A chat model that carries lookup records, such as `infosave/Embryo-56M-cmf`,
answers from those records first, word for word, and says "I don't know"
where they have nothing; the stats line under such a reply names the record.
**Whisper** CMF files load as **Speech-to-text** models: with one loaded, the
Chat tab shows a microphone instead of the text field (tap to record, tap to
stop) and a button that transcribes a WAV file. Everything runs on the
device; the recording is a temporary file deleted after the run.

### Embryo's memory (1.3.14, Cortiq 0.9.61)

`infosave/Embryo-340M-cmf` carries a memory inside the model file. The book icon
above the chat opens it.

- **Tables.** Paste a question, an empty line and a small CSV table (`id` and two
  columns of whole numbers). The model picks the operation and the column, the
  engine computes over the whole table; the line under the answer says how the
  question was read. The published file knows theatres, schools, hotels and
  orchards.
- **Your own table.** "Teach this table" asks for the names of its columns in
  English and Russian, shows the answer, and keeps the method once you confirm it.
- **Exact answers.** A question and its answer, given back word for word.
- A question the memory cannot answer is refused, with the columns to choose from
  or the words it does not know.

The file also answers questions about itself in seven languages from ready
records, at once; the questions such an answer suggests are buttons under it.

Everything is written into the `.cmf` file as plain text. Deleting the model or
downloading it again erases it; the app warns about both. The same memory answers
requests to the phone's API.

- Local decisions use reconstruction error, with a visible abstention when uncertain.
- **Settings → Oracle**: optional HTTPS provider, model ID and securely stored API key.
  Off by default; every external request requires confirmation and may incur charges.
- Phone API: `/v1/decide`, `/v1/decisions` and `/v1/skills`.
- Seven UI languages; API identifiers are unchanged.

[Quickstart, API and oracle guide](docs/mobile-decision.md) · [Privacy](PRIVACY.md)

### 💬 Chat
- Streaming replies with **per-message token statistics**: latency, prompt/completion tokens, tok/s
- **Persistent chat topics** — every conversation keeps its own context, like GPT-style apps
- **Document attachments** (txt/md/code/json/…) inlined into the prompt when the model supports them
- Markdown rendering, copy, regenerate, stop
- **Disable thinking** — reasoning models (Qwen3/3.5) answer directly with no `<think>` step

### 📦 Models
- Local `.cmf` library with parsed metadata: architecture, quantization, layers, context, task masks
- **RAM fit check** before loading — a warning instead of an OOM kill
- One-tap load / **unload** (frees model memory)
- Import `.cmf` files from device storage

### ⬇️ Hugging Face converter (like cortiq-gateway, but on the phone)
- Search the HF Hub, pick a model, pick a quantization, watch live progress
- **On-device, multi-threaded conversion** of safetensors repos to CMF v2
  (reference-exact encoders, isolate pool sized by the CPU-threads setting):
  - Dense Qwen3.5 GatedDeltaNet and Gemma 1/3/4 architecture descriptors
  - `Q4TP` — **recommended**: 4-bit tiles on a per-row scale ladder, the same
    format the desktop tools produce
  - `Q2TP` — the 2/4 MoE profile: gate/up experts at 2-bit, the rest q4tp
  - `Q8_2F` — 8-bit two-field (𝒲×θ), highest-fidelity quantization
  - `Q8_ROW` — 8-bit per-row
  - `Q1T` — **training-free ternary** ({−s, 0, +s}, ~2.25–3 bit, below q4) with a
    per-row f16 outlier overlay
  - `Q1` — **1.5-bit for 1-bit-trained models** (Bonsai/BitNet: a 27B model fits in ~5 GB)
  - `F16` — no quantization
- **Estimated sizes up front** — the conversion sheet shows the download size
  and an approximate output size next to every quantization option
- **Featured models** pinned on top — every ready-`.cmf` repo of
  [huggingface.co/infosave](https://huggingface.co/infosave) (tag `cmf`),
  fetched live with file sizes; one tap downloads
- Repos that ship ready `.cmf` files download directly — the sheet detects
  them and offers Download instead of quantization options
- On-device conversion supports canonical Qwen MoE and LFM2-MoE/ShortConv
  checkpoints, including sidecar chat templates
- **Resilient downloads** — parallel byte-range fetches survive minutes-long
  mobile network / DNS drops (`Failed host lookup`, resets, TLS, timeouts):
  retry within a 5-minute no-progress window with capped backoff, **resume from
  the last written byte**, and break a silently-stalled socket via a 30 s idle
  timeout instead of aborting a multi-gigabyte download after a brief blip
- Job queue with phases, logs, cancel — same flow as the gateway's Import view

### 📡 Server
- The phone becomes a **CMF protocol server** (OpenAI-compatible):

  | Endpoint | Purpose |
  |---|---|
  | `POST /v1/chat/completions` | Chat, JSON + SSE streaming |
  | `POST /v1/responses` | OpenAI Responses API: `stream`, `background`, `previous_response_id`, `conversation`, function tools, `text.format` |
  | `GET`, `DELETE /v1/responses/{id}` · `GET …/input_items` · `POST …/cancel` · `POST /v1/responses/input_tokens` | A stored response, its input, stopping a background one, the size of a request |
  | `POST /v1/conversations` · `GET`, `DELETE /v1/conversations/{id}` · `GET …/items` | Conversations for `conversation` |
  | `POST /v1/completions` | Legacy completions |
  | `GET /v1/models` · `GET /v1/models/{id}` | Loaded model with its context size |
  | `GET /v1/cortiq/status` | Uptime, tokens, tok/s |
  | `GET /v1/cortiq/masks` | Task masks baked into the model |
  | `POST /v1/cortiq/switch` | Switch active task |
  | `GET /health`, `GET /healthz` | Health check |

- **Function calling** in chat and Responses: `tools`, `tool_choice` (`auto`,
  `none` or one function), parallel calls, streamed calls and `tool` results. The model's own chat
  template writes them, so any model whose template knows functions can use them
- `response_format` for JSON, the usual sampling fields, `reasoning_effort`,
  `stream_options.include_usage` and `cached_tokens` in the usage. A long prompt
  that begins like the last one is read only from where they differ
- Agents (Hermes and others) can use the phone as their model. Embryo-340M takes
  conversations of up to 65 536 tokens (Hermes refuses less than 64 000) and has a
  part trained for Hermes; it is a small model, so let the agent ask before it
  writes or deletes anything
- QR code with the base URL, LAN address list, request log, live counters
- Optional **Bearer-token auth** (a mobile addition — the desktop server is local-first)
- Keep-awake while serving

### 🔗 Companion (network split with a desktop)
- Pair the phone with a desktop running `cortiq worker` and let the desktop
  hold the layers, the head and the sampler — the phone keeps the tokenizer
  and draws. This is what makes a **34.7B MoE usable on a phone with 2 GB
  free: 16.3 tok/s**
- Or the other way round: the phone **serves a span of its layers** so a
  desktop can run a model larger than its own memory
- Roles, not a load percentage — a token walks the layers in order, so a
  split buys memory rather than speed, and the app never offers to "speed
  up" a model that already fits
- Honest about the wire: the transport is labeled (cable vs Wi-Fi) and Wi-Fi
  is called out, because one round trip per token puts a 95 ms p99 in front
  of the user against 2.9 ms on a cable
- Live peer readout — clock, temperature, free memory, threads — with
  absent fields shown as *not reported* rather than zero

Step-by-step, with the desktop command and the cable setup:
[native/README.md → Running one, end to end](native/README.md#running-one-end-to-end).
Measured on a Xiaomi 12 Lite against a MacBook M4 over USB, same 1.7B model:
**12.5 tok/s on the phone alone, 30.9 through the desktop.**

### 🌍 Localization
Seven languages, matching cortiq-gateway: **English, Русский, Deutsch, Français, Español, 中文, Türkçe**.

## Quick start

```bash
flutter pub get
flutter gen-l10n
flutter run
```

**The app ships with the real Cortiq runtime** — Android and iOS artifacts are
built from the pinned **Cortiq 0.9.61** source in CI, including this app's
Decision and speech-to-text adapters. Generated `.so` and `.a` files are intentionally not stored
in Git; the shared native-build action produces every Android ABI and the iOS
static library before packaging. If a development build lacks that library,
the app falls back to a clearly labelled **demo engine**; details are in
[native/README.md](native/README.md).

## Architecture

```
lib/
├── core/            theme, providers (Riverpod), utils
├── data/
│   ├── models/      domain: LocalModel, ChatSession, ConversionJob, …
│   └── services/
│       ├── cmf_format.dart       CMF v2 reader/writer (envelope, dir, hash64)
│       ├── safetensors.dart      safetensors parser + f16/bf16 decode
│       ├── converter_service.dart HF → .cmf pipeline (Q8_ROW / Q1 / F16)
│       ├── cmf_server.dart       on-device CMF protocol server (dart:io)
│       ├── inference/            engine abstraction: FFI native ⇄ demo
│       └── …                     model repo, chat store, settings, HF API
├── features/        chat / models / server / settings screens
└── l10n/            ARB translations (7 languages)
```

Key design points:

- **CMF v2 is parsed natively in Dart** — 128-byte envelope (`CMF\x01`),
  JSON header, 56-byte tensor directory records, murmur3-fmix64 integrity
  hashes. The writer produces spec-compliant files verified by unit tests.
- **Conversion is streaming**: tensors are quantized in ≤8 MB row slabs, so
  multi-GB models convert in constant memory.
- **The inference engine is pluggable**: `NativeCortiqEngine` binds the
  cortiq Rust runtime over `dart:ffi`; `DemoEngine` keeps development and
  simulators productive.

## Testing

```bash
flutter analyze   # 0 issues
flutter test      # format round-trip, hash, f16, safetensors
```

## License

[Apache-2.0](LICENSE) — same as the CMF ecosystem.
