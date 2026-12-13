# Source provenance

`src/lib.rs` is the C ABI from `infosave2007/cmf` tag `v0.9.43`
(crates.io `cortiq-ffi` 0.9.43; the file is unchanged there since
`v0.8.56`), with the modules `agent.rs`, `decision.rs`, `npu.rs` and
`transcribe.rs` beside it. 0.8.56 brought the
lookup-record router into `cortiq_chat*` (Embryo answers from its records) and
`cortiq_last_route`. Upstream Apache-2.0 license is retained in `LICENSE`.

`transcribe.rs` is the mobile speech-to-text adapter: `cortiq_stt_load`,
`cortiq_stt_transcribe` and `cortiq_stt_free` over the published
**cortiq-engine =0.9.43** Whisper path (`cortiq_engine::whisper::transcribe`,
the same code `cortiq transcribe` runs). A Whisper file needs this handle
type because `cortiq_load` builds the text pipeline, which that layout has
no place in.

`decision.rs` is the mobile adapter. Core parsing, encoder, reconstruction,
confidence gates, skill rubrics and typed decision protocol come from the
published **cortiq-decision =0.9.43** crate, not a reimplementation or a text
classification prompt. The adapter disables native cloud calls and learning.

A single static/shared Rust library contains both ABIs. Linking two Rust
static libraries independently would duplicate runtime symbols. Cargo.lock
pins transitive dependencies; Rust 1.96.0, Flutter 3.44.1 and NDK 28.2.13676358
are selected by the build pipelines. Generated binaries are not committed.

`agent.rs` is what `cortiq serve` does around a generate and the upstream C ABI
does not: the task router of a file (Embryo-340M `tools`), its lanes, and the
engine's `calc` and `table` tools. `lib.rs` calls it from `run_generate_ids`,
adds `cortiq_last_tools` and the `builtin_tools` key of `cortiq_set_options`,
and answers `cortiq_execution_info` for the current thread count instead of
the one at the first call.

`npu.rs` is the app's NPU switch: `cortiq_set_npu`, `cortiq_npu_set_lib_dir` and
`cortiq_npu_status` over `cortiq_engine::npu` (Android; elsewhere the status
says `supported: false`).
