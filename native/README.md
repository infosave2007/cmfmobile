# Native Cortiq runtime (0.9.44)

Mobile 1.3.3 builds a single `libcortiq_ffi` from `native/runtime`, preserving
all chat/companion exports and adding `cortiq_decision_load`,
`cortiq_decision_request` and `cortiq_decision_free`. Decision handles must
never be passed to chat functions. Returned JSON is borrowed thread-local
memory and must be copied before another native JSON call. Unload waits for
queued requests before freeing a handle.

Mobile 1.3.6 (runtime 0.8.56) adds two things on top:

- `cortiq_chat*` route a question through the model's lookup records first
  (Embryo-56M's herbs, countries, …, and its "I don't know" record). A hit
  returns the record text through the token callback with a token count of
  0; `cortiq_last_route(handle)` tells which (`{"target", "lookup_hit"}`).
- A third handle type for speech-to-text: `cortiq_stt_load(path)` opens a
  Whisper CMF, `cortiq_stt_transcribe(handle, wav_path, options_json)`
  returns `{"text", "elapsed_ms", …}` for one WAV file (PCM or float, any
  rate; options `language`, `task`, `max_tokens`, `trim_encoder`), and
  `cortiq_stt_free(handle)` releases it. Like decision handles, an STT handle
  must never reach the chat functions. The adapter is `src/transcribe.rs`.

Mobile 1.3.13 (runtime 0.9.44) adds the task lanes and tools of Embryo-340M:

- A file whose router picks a task by the request (`router.phi`, Embryo-340M
  `tools`) answers from that task's weights, as `cortiq serve` does; the choice
  is in `cortiq_last_route(handle)`. The adapter is `src/agent.rs`.
- `cortiq_set_options` takes `"builtin_tools": true`: the runtime computes the
  model's `calc` and `table` calls and lets it go on, up to four rounds. The
  token callback gets each result between `<tool_response>` tags, and
  `cortiq_last_tools(handle)` returns the calls (`{"calls", "transcript",
  "text"}`). Calls of other tools come back to the app in the text.
- When a file's chat template opens the reasoning block itself (LFM2.5 2.6B
  ends its prompt with `<think>`), the first token callback starts with
  `<think>\n`, so the reply carries both ends of the block. With
  `"enable_thinking": false` such a block is closed empty in the prompt and
  the model answers at once.
- `examples/agent_smoke.rs` sends requests from a JSONL file through the C ABI
  on a desktop: `cargo run --release --example agent_smoke -- FILE.cmf
  requests.jsonl`.

Compatible ready-to-run LFM3 text CMFs use the existing chat ABI. The chat
path accepts text prompts only; raw LFM3 conversion and visual inputs are not
exposed here. Audio goes through the STT handle, not through chat.

```bash
scripts/build_native.sh android        # all 3 ABIs; arm64/x86_64 retain GPU
scripts/build_native.sh android-arm64  # connected-phone development
# Apple: GitHub Actions uses scripts/build_native.sh ios
```

The script selects 16 KB ELF alignment on Android. `native/runtime/Cargo.lock`
pins dependencies. Its iOS path also pins native dependencies to the Runner
deployment target (iOS 15.0), rather than the installed Xcode SDK version.
See [provenance](runtime/UPSTREAM.md) and the
[mobile Decision guide](../docs/mobile-decision.md). Generated native libraries
are intentionally not stored in Git. Build them before a local Flutter build.

> **Archived reference only — do not follow these as build instructions.** The
> material below records the retired 0.5.82 packaging and historical Companion
> measurements. For Mobile 1.3+, use the source-build commands above; the
> generated libraries are ignored and must never be copied or committed.

---

## Historical runtime notes

CMF Mobile binds the cortiq inference engine through the C ABI of the
[`cortiq-ffi`](https://github.com/infosave2007/cmf/tree/master/crates/cortiq-ffi)
crate (header mirrored here as [`cortiq_ffi.h`](cortiq_ffi.h)):

```
cortiq_version / cortiq_last_error
cortiq_load(path) -> handle          # mmap, NULL on error
cortiq_free(handle)
cortiq_chat(handle, prompt, max_tokens, cb, user)      # single user turn
cortiq_chat_messages(handle, messages_json, ...)       # multi-turn (0.3.10+)
cortiq_complete(handle, prompt, max_tokens, cb, user)  # raw prompt
cortiq_set_options(handle, options_json)               # sampler (0.3.10+)
cortiq_set_gpu(enable) / cortiq_gpu_available()        # GPU graph (0.5.30+)
cortiq_set_threads(n)                                  # pool size (0.5.30+)
cortiq_worker_tids(out, cap)                           # ADPF hints (0.5.30+)
cortiq_cancel(handle)                                  # stops a prefill too (0.5.32+)
cortiq_execution_info() -> json                        # simd/threads/gpu (0.5.33+)
cortiq_worker_start(config_json)                       # serve layer spans (0.5.70+)
cortiq_set_peer(config_json)                           # borrow a peer's (0.5.70+)
cortiq_peer_stats() -> json                            # what the peer costs (0.5.70+)
```

Everything from `cortiq_set_gpu` down is looked up optionally, so an older
runtime still loads — the app then sizes the pool through `CMF_THREADS`,
skips the performance hints, can only cancel between tokens, assembles the
About line itself, and offers no companion.

The Dart side prefers `cortiq_chat_messages` (conversation as
`[{"role","content"},…]` through the file's own chat template) and pushes
temperature/top-p via `cortiq_set_options` before each generate; on
pre-0.3.10 libraries it falls back to a transcript through `cortiq_chat`.

The token callback fires synchronously on the calling thread, so the Dart
side (`lib/data/services/inference/native_engine.dart`) runs the blocking
call in a long-lived worker isolate — the engine pins that thread to the
big cores on its first call, so it is kept across generations. Cancelling
goes through `cortiq_cancel`, which the runtime also checks between prefill
chunks; the older path (returning `false` from the token callback) only ever
took effect once tokens were flowing, so Stop did nothing during a long
prompt's first minute.

Tuning knobs beyond the thread count still travel in the process
environment, which `lib/data/services/inference/engine_tuning.dart` writes
before `cortiq_load`. See [TUNING.md](TUNING.md) for the `CMF_*` variables
the shipped binary understands, the measurements taken on a real device, and
what is left open in the engine.

When the library is missing the app falls back to a clearly-labeled
**demo engine**.

## Archived Android packaging notes (0.5.82)

All three ABIs are checked into `android/app/src/main/jniLibs/`
(arm64-v8a, armeabi-v7a, x86_64), built from the cmf release tag
[v0.5.82](https://github.com/infosave2007/cmf/releases/tag/v0.5.82).

**The build flags differ per ABI, and neither difference is optional.** The
64-bit ABIs carry Vulkan compute, which is behind a non-default cargo
feature — build them without `--features gpu` and you get a library that
loads, runs, reports the right version, and has quietly lost the GPU (the
`.so` drops from ~14 MB to ~6.8 MB, which is the fastest way to notice).
32-bit ARM stays CPU-only by choice, and it is the one that needs the page
size forced: NDK 28 aligns 64-bit output to 16 KB on its own but leaves
armeabi-v7a at 4 KB, and a 4 KB-aligned `.so` will not load on an Android 15
device with 16 KB pages — the app then falls back to the demo engine.

```bash
# from a worktree of the cmf repo at the release tag
cargo ndk -t arm64-v8a -t x86_64 --platform 26 \
  build --release -p cortiq-ffi --features gpu
RUSTFLAGS="-C link-arg=-Wl,-z,max-page-size=16384" \
  cargo ndk -t armeabi-v7a --platform 26 build --release -p cortiq-ffi
```

Copy each `target/<triple>/release/libcortiq_ffi.so` into
`jniLibs/<abi>/`, then check all three before committing — every line of
this is a bug that has actually shipped or nearly shipped:

```bash
llvm-readelf -lW android/app/src/main/jniLibs/*/libcortiq_ffi.so \
  | awk '$1=="LOAD"{print $NF}' | sort -u          # must be 0x4000 or larger
strings -a jniLibs/arm64-v8a/libcortiq_ffi.so | grep -c -i vulkan   # non-zero
llvm-nm --defined-only jniLibs/arm64-v8a/libcortiq_ffi.so \
  | grep -c cortiq_set_peer                        # the ABI you expect to bind
```

## Archived iOS linking notes (0.5.82)

`ios/Frameworks/libcortiq_ffi.a` (arm64, from the same release) is linked
via `ios/Flutter/Cortiq.xcconfig`. Getting it into the binary takes three
settings that all have to hold at once, and losing any one of them puts the
app back on the demo engine **without failing the build** — the Dart side
looks the ABI up at runtime, so a missing symbol is a fallback, not an error:

- `-force_load` pulls in every archive member, but it exports nothing: a
  static library's symbols do not reach an executable's export trie on their
  own, and that trie is the table `dlsym` reads. Through 1.1.24 the runtime's
  code sat in the binary with no way to call into it.
- `-Wl,-exported_symbol,_cortiq_*` puts the entry points in that trie. It also
  makes them roots, which keeps alive the code behind them — including the
  `cblas_sgemm` call that makes Accelerate necessary below.
- `STRIP_STYLE = non-global`, because Xcode's default for an app ("all")
  empties that trie again when the archive is stripped.

The same xcconfig links Accelerate (the engine's Apple sgemm path calls
`cblas_sgemm`) and, from 0.5.31, Metal, QuartzCore, CoreGraphics and
IOSurface for the wgpu backend. That backend is behind the same non-default
cargo feature Android needs, so both slices are built with it — an `.a`
around 53 MB instead of 88 MB is one built without `--features gpu`:

```bash
cargo build --release -p cortiq-ffi --target aarch64-apple-ios --features gpu
cargo build --release -p cortiq-ffi --target aarch64-apple-ios-sim --features gpu
```

No Xcode project surgery required; drop in a newer `.a` to update — then
check the built binary actually exports the ABI, because nothing else will
tell you:

```bash
xcrun dyld_info -exports build/ios/iphoneos/Runner.app/Runner | grep -c cortiq
```

`libcortiq_ffi_sim.a` (simulator) has no release asset, so it is built from
the release tag in a worktree of the cmf checkout — which keeps it level
with the device slice instead of lagging it:

```bash
git -C <cmf checkout> worktree add --detach /tmp/cmf-<VER> v<VER>
cd /tmp/cmf-<VER> && cargo build --release -p cortiq-ffi \
  --target aarch64-apple-ios-sim
cp target/aarch64-apple-ios-sim/release/libcortiq_ffi.a \
  ios/Frameworks/libcortiq_ffi_sim.a
```

Apple's `nm` cannot read these archives ("Unknown attribute kind", a newer
rustc LLVM than Xcode's reader), and neither can it list the archive index —
`nm -g` comes back empty on a perfectly good `.a`. To check that the symbols
the app looks up are really there, link against it instead:

```bash
xcrun --sdk iphoneos clang -arch arm64 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" \
  -miphoneos-version-min=13.0 probe.c \
  -Wl,-force_load,ios/Frameworks/libcortiq_ffi.a \
  -framework Metal -framework Foundation -framework QuartzCore \
  -framework CoreGraphics -framework IOSurface -o /tmp/probe
```

where `probe.c` declares the entry points and references them from `main` —
a missing symbol fails the link, which is the same thing the app's own build
would hit.

## Archived Companion protocol notes (historical measurements)

`cortiq_set_peer` routes every later generation through a desktop holding
the **same** `.cmf` file, and `cortiq_worker_start` does the reverse — this
device serves a span of its own copy to somebody else's coordinator. The
Companion screen drives both; `lib/data/models/companion.dart` holds the
roles and the peer-stats shape.

What the engine measured, and why the screen offers roles rather than a
percentage (`docs/MOBILE_SPLIT.ru.md` in the cmf repo):

- **A split does not make a token faster.** A token walks the layers in
  order, so distribution buys memory, not parallelism: every configuration
  where both sides compute measured slower than the faster side alone
  (Bonsai 1.7B — Mac 28.6 tok/s, phone 14.3, halved over USB 14.0). So the
  app never offers to "speed up" a model that already fits.
- **`head: true` is the cheap win.** The head does not shrink as layers move
  away — 29 ms of a 73 ms token on a phone — so the app always hands it to
  the peer along with the sampler and takes back a token id: 12.6 → 26.0
  tok/s on Bonsai, 9.1 → 15.7 on a 34.7B MoE. The wire drops to 16 bytes a
  token.
- **The transport is ranked by its tail, not its bandwidth.** A 4 KB round
  trip is 1.89 ms p50 / 2.94 ms p99 on a cable against 8.95 / 94.81 on good
  5 GHz Wi-Fi. One round trip per token means the p99 is what the user sees,
  so the screen labels the transport and warns on Wi-Fi.
- The file must be on **both** sides even at `split: 0` — the tokenizer and
  chat template are read locally — and the handshake compares `dir_hash`, so
  a mismatched model is refused rather than silently producing a chimera.
- The token travels in clear text and there is no call to stop a started
  worker; the screen says both.

### Running one, end to end

Verified 2026-08-12 on a Xiaomi 12 Lite over USB against a MacBook M4, both
on engine 0.5.70:

```bash
# 1. Desktop: serve the model. Same .cmf the phone holds — the handshake
#    compares dir_hash and refuses a stranger.
cortiq worker ~/models/bonsai-1.7b-q1.cmf --listen 127.0.0.1:9911 --token cmfsplit
#    → worker: qwen3 | layers 28 | dir_hash 39f6fdae31ba0fc1 | wire v5 | listening

# 2. Cable: point the phone's loopback at the desktop's. This is why the
#    address is 127.0.0.1 — no discovery needed, and no Wi-Fi tail.
adb reverse tcp:9911 tcp:9911
```

3. Phone: **Split** → *On the desktop* → address `127.0.0.1:9911`, the same
   token → **Check**. The desktop logs the assignment:
   `assigned layers 0..=27, wire F16, head mine` — all the layers, the head
   and the sampler on that side, the tokenizer on this one.

Measured on that run, same model and same phone:

| | tok/s |
|---|---|
| phone alone | 12.5 |
| through the desktop | **30.9** |

The reply text legitimately differs between the two: the sides are on
different backends (the phone's NEON against the Mac's Metal) and the wire is
`f16`. Byte-identical output needs the same backend on both sides.

A model must be loaded on the phone even though the desktop does the
computing — the tokenizer and chat template are read locally.

## Desktop smoke test

Real end-to-end inference through the same binding the app uses:

```bash
cargo build --release -p cortiq-ffi          # in the cmf workspace
CORTIQ_FFI_LIB=/path/to/libcortiq_ffi.dylib \
  dart run tool/ffi_smoke.dart /path/to/model.cmf "your prompt"
```

Verified 2026-07-18 with qwen3-5-4b.cmf (Q8_2F), ffi 0.3.9 and 0.3.10
(multi-turn `cortiq_chat_messages` + `cortiq_set_options`): mmap load
~210 ms, streaming on an M-series Mac.

## Verify in the app

Settings → About shows `engine: cortiq-native <version>` instead of
`engine: demo`, and the demo banner disappears from the chat.

## NPU lane (Android, optional)

The runtime exports `cortiq_set_npu`, `cortiq_npu_set_lib_dir` and
`cortiq_npu_status` (`runtime/src/npu.rs`) over `cortiq_engine::npu`. With the
switch on, a prompt chunk's q4tp matrix products are split by rows: the
Hexagon DSP takes a share for all the chunk's vectors while the CPU computes
the rest. Writing the answer stays on the CPU (a token is bound by memory,
which the two share).

The DSP side is Cortiq's own module, not a vendor runtime (`npu/README.md`):
`libcortiq_npu.so` (FastRPC client, ~12 KB) and `libcortiq_hvx_skel.so`
(integer HVX, unsigned PD, Hexagon v68 and newer, ~18 KB), prebuilt in
`npu/prebuilt/arm64-v8a` and copied into `jniLibs` by `scripts/build_native.sh`.

On the Android side: the libraries stay uncompressed inside the APK (no
legacy packaging, so nothing is extracted at install); `MainActivity` copies
only `libcortiq_hvx_skel.so` (18 KB) into `files/npu` on first use, because
the DSP reads its module as a file, and the `cmf/native_dir` channel's
`npuDir` hands Dart that directory. `libcortiq_npu.so` is loaded by name.
The manifest declares `uses-native-library libcdsprpc.so` (Android 12+).

The engine measures the lane against the CPU on the first long prompt and
keeps it only where it is faster; the verdict is remembered beside the model
(`cortiq-npu-probe.tsv`). The weights it copies for the DSP take at most a
fifth of the memory available when the first lane is built (512 MB cap).

Measured in the app on a Xiaomi 12 Lite (Snapdragon 778G, Hexagon V68),
LFM3-1.7B q4tp, the same 296-token text: 17.3-17.5 s per answer with the CPU,
12.5 s with the NPU (14.7 s for the first prompt after loading, which copies
the weights); the prompt is read at about 36 tokens/s instead of 23. Phones without Hexagon (MediaTek, Exynos, Tensor) show the module as
unavailable.

### Embryo ONE: integration checks

Use the actual app runtime (not the upstream desktop ABI). Exports
`cortiq_one_info` and `cortiq_one_export` are for a live text handle only,
one call at a time. Copy the returned JSON before calling another getter.
Writes are independent of chat, limited to new single-file models and
require explicit approval in the local app UI. There is no HTTP write API.
Do not use this append-only mechanism to erase sensitive data.

From `native/runtime`, set `M` to the absolute path of the original ONE CMF
(SHA-256 `b361131639ba97fdee52812f05f8373ac279b81a5fd5613533364383b8b34e37`):

```sh
cargo test --locked --release --lib
cargo build --locked --release --examples
python3 examples/one_checks.py "${CARGO_TARGET_DIR:-target}/release/examples/agent_smoke" "$M"
"${CARGO_TARGET_DIR:-target}/release/examples/one_export_smoke" "$M"
```

Before store rollout repeat in a physical Android and iOS build: open the
file offline, try the commands in the README, save a fact and a schema
to successive copies, reopen after force quit, confirm a second write
cannot overwrite the first, test cancellation/low storage, then switch to
a non-ONE model. Check that no ONE menu appears for older models and that
the original model, STT and decision paths still load.

The optional Flutter/FFI integration test reads metadata, exports a fact
during unload, reopens, adds a tool to another copy, and checks both on
reload. From the app root on a host with the native library built:

```sh
CMF_GPU=0 CORTIQ_FFI_LIB=/absolute/path/libcortiq_ffi.dylib ONE_CMF="$M" \
  flutter test --no-pub tool/one_native_test.dart
```

The library proposes slash commands as JSON text (`executed:false`),
not as permission to perform a host action. It does not reinterpret
unsupported function names, guess missing table rows or validate a model’s
proposed command line. For release testing include new inputs beyond the
three built-in checks. An unsupported tool name, a mistaken row or a wrong
filename in a terminal proposal are still possible.
