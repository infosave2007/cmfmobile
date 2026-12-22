/* cortiq-ffi — C ABI over the CMF runtime.
 *
 * Threading: one call at a time per handle (internally serialized);
 * calls may come from any thread. Streaming callbacks fire
 * synchronously on the calling thread.
 * Errors: functions return NULL / -1; cortiq_last_error() describes the
 * most recent failure on the calling thread.
 */
#ifndef CORTIQ_H
#define CORTIQ_H

#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Engine version, static UTF-8. */
const char *cortiq_version(void);

/* Most recent failure on this thread (UTF-8, valid until next failure). */
const char *cortiq_last_error(void);

/* Decision ABI: a separate handle type; never pass it to chat functions.
 * JSON envelope {status, body}; borrowed until next JSON call on this thread.
 * Caller serializes requests and waits before free. NULL/error handling as above.
 */
void *cortiq_decision_load(const char *path);
void cortiq_decision_free(void *handle);
const char *cortiq_decision_request(void *handle, const char *method,
                                   const char *path, const char *json_body);

/* Speech-to-text ABI (mobile runtime): a separate handle type for Whisper
 * CMFs (arch "whisper"), which the chat pipeline cannot build. Never pass
 * it to the chat functions. cortiq_stt_transcribe blocks for seconds to
 * minutes — call it off the UI thread. options_json (may be NULL):
 * {"language":"ru","task":"transcribe","max_tokens":200,"trim_encoder":true}.
 * Result JSON {"text":…,"elapsed_ms":…} is borrowed until the next JSON
 * getter on this thread; NULL on error (cortiq_last_error). */
void *cortiq_stt_load(const char *path);
void cortiq_stt_free(void *handle);
const char *cortiq_stt_transcribe(void *handle, const char *wav_path,
                                  const char *options_json);

/* Open a .cmf file (memory-mapped — keep it on storage). NULL on error. */
void *cortiq_load(const char *path);

/* Globally enable or disable the discrete GPU graph. Must be called before load. */
void cortiq_set_gpu(bool enable);

/* True when this build has a working GPU backend and the device can
 * bring an adapter up (Vulkan on Android, Metal on iOS/macOS). A
 * CPU-only library returns false while cortiq_set_gpu still accepts
 * the flag. */
bool cortiq_gpu_available(void);

/* Worker-pool size from the embedder (instead of the process-wide
 * CMF_THREADS environment variable). 0 = automatic. Call before
 * cortiq_load. */
void cortiq_set_threads(int32_t n);

/* Kernel thread ids of the current worker pool (Android/Linux; for
 * ADPF work-duration reporting). Copies up to cap ids into out and
 * returns the total count; 0 before a load or on other platforms. */
int32_t cortiq_worker_tids(int32_t *out, int32_t cap);

/* Cancel the generation currently running on this handle (thread-safe;
 * cortiq_chat* blocks its caller, so call this from another thread).
 * The run finishes with finish_reason "cancelled". */
void cortiq_cancel(void *handle);

/* Execution summary JSON for status/About surfaces:
 * {"simd":"neon","threads":4,"gpu_backend":true}. threads is the real
 * worker-pool resolution (forced > CMF_THREADS > topology). Process-
 * lifetime string; do not free. */
const char *cortiq_execution_info(void);

/* Release a handle. NULL is a no-op. */
void cortiq_free(void *handle);

/* Streaming callback: token is NUL-terminated UTF-8, valid only during
 * the call; return true to continue generating, false to stop early. */
typedef bool (*cortiq_token_cb)(const char *token, void *user);

/* One chat turn through the file's own chat template (models without a
 * template fall back to plain completion). Returns generated-token
 * count, or -1. cb may be NULL (generate without streaming). */
int32_t cortiq_chat(void *handle, const char *prompt, uint32_t max_tokens,
                    cortiq_token_cb cb, void *user);

/* Raw completion: the prompt reaches the model verbatim (plus the
 * tokenizer's BOS contract). Same contract as cortiq_chat. */
int32_t cortiq_complete(void *handle, const char *prompt,
                        uint32_t max_tokens, cortiq_token_cb cb, void *user);

/* Multi-turn chat: messages_json is [{"role": "...", "content": "..."},
 * ...] rendered through the file's own chat template (roles the
 * template knows — typically system / user / assistant). Same
 * streaming/return contract as cortiq_chat. The mobile runtime also takes
 * {"messages": [...], "tools": [...]}, messages with tool_calls, tool_call_id
 * and reasoning_content included: the template offers the functions, the
 * router reads them, and an Embryo reply calls only these. */
int32_t cortiq_chat_messages(void *handle, const char *messages_json,
                             uint32_t max_tokens, cortiq_token_cb cb,
                             void *user);

/* The routing decision of the last generate on this handle, as JSON — the
 * object `cortiq serve` returns as x_cortiq_route (cortiq-ffi >= 0.8.56).
 * "target" is the record id or "backbone"; "lookup_hit" true means the
 * answer came from that record word for word (the generate returned 0).
 * "{}" when nothing was routed. Borrowed until the next JSON getter. */
const char *cortiq_last_route(void *handle);

/* The memory a file carries: approved cards, tables it was taught to read, and
 * new lessons. Without further calls cortiq_chat and cortiq_chat_messages
 * answer a person's message from a card when it is exactly one of the card's
 * questions; after {"do":"project","name":"..."} also a pasted table (a header
 * "id,a,b" and its rows) of a topic of that project. Such an answer comes
 * through cb as one piece, the call returns 0 and cortiq_last_route gives
 *   {"target":"portable_card"|"field_card"|"field_blocked","generated":false,
 *    "table":{...}}
 * where "table" (tables only) has "answer", "blocked", "reason", and for
 * unknown words "words" and "reading": what to show when offering a lesson;
 * for a question that does not say what to count, "columns".
 *
 * One call is one JSON object, "do" names it:
 *   {"do":"info"}         project, projects, tables, methods, cards, tools, system
 *   {"do":"project","name":"home"}    answer the tables of this project; null = none.
 *                         A new name is allowed: its first lesson opens it.
 *   {"do":"ask","question":"...","table":"id,a,b\n...","topic":"halls"}   topic optional
 *   {"do":"preview","schema":{...},"question":"...","table":"..."}
 *                         how it would be read; "confirm" is what learn expects
 *   {"do":"learn","schema":{...},"question":"...","table":"...","confirm":"max:b:21"}
 *                         only after the person agreed with the answer of preview
 *   {"do":"revoke","project":"home","topic":"halls","op":"max","column":"b"}
 *   {"do":"remember","keys":["Wi-Fi"],"answer":"On the shelf"}
 *   {"do":"forget","key":"Wi-Fi"}
 *   {"do":"save"}         write the memory into the open file ("path": a copy of it)
 * schema: {"project":"home","topic":"halls","a":"rows","b":"seats",
 *   "en":{"entity":"hall","a":"rows","b":"seats in one row","mul":"seats"},
 *   "ru":{"entity":"зал","a":"ряды","b":"места в одном ряду","mul":"места"}}
 *
 * Changes count at once and are lost on cortiq_free unless saved. A save does
 * not move the tensors; cut short, it leaves the earlier memory.
 * Returns the reply as JSON, valid until the next JSON getter on this thread,
 * or NULL with cortiq_last_error. */
const char *cortiq_memory(void *handle, const char *request_json);

/* The engine's own tools (calc, table) the last generate on this handle
 * called, with "builtin_tools" on: {"calls":[{"name","arguments","result"}],
 * "transcript":"…","text":"…"}; "{}" without any. Mobile runtime only.
 * Borrowed until the next JSON getter. */
const char *cortiq_last_tools(void *handle);

/* The counts of the last generate: {"prompt_tokens","cached_tokens" (not read
 * again),"completion_tokens","finish_reason"}. Mobile runtime only. Borrowed
 * until the next JSON getter. */
const char *cortiq_last_usage(void *handle);

/* The positions a conversation may take, prompt and answer together: 32768 or
 * less, what the file allows for a Turbo file, 65536 for Embryo on the CPU
 * (agents such as Hermes refuse less than 64000), CMF_MAX_SEQ where it is set.
 * Mobile runtime only. */
int32_t cortiq_context_length(void *handle);

/* How many tokens the messages_json of cortiq_chat_messages takes, or -1.
 * Generates nothing. Mobile runtime only. */
int32_t cortiq_count_tokens(void *handle, const char *messages_json);

/* Partial sampler options as JSON — absent keys keep their current
 * values; applies to every later generate on this handle. Keys:
 * temperature, top_p, top_k, repetition_penalty, min_p, seed,
 * greedy (true = argmax), enable_thinking (false = the template's direct
 * answer), presence_penalty, and in the mobile runtime builtin_tools (true =
 * run calc and table calls) and reset (true = the file's own sampling first,
 * so nothing stays of the last request). Defaults: 0.7 / 0.9 / 40 / 1.1 / 0.05 /
 * random. Returns 0, or -1. */
int32_t cortiq_set_options(void *handle, const char *options_json);

/* ---- Network split (wire v5) -------------------------------------
 * A phone can be either side of a layer split: the worker that holds a
 * span of someone else's model, or the coordinator that borrows a
 * desktop's. Both are additive; an app that calls neither is unchanged.
 */

/* Serve layer spans to a coordinator — `cortiq worker` as a call, for
 * platforms that cannot spawn a binary. Runs on a background thread.
 * config_json: {"model":"/path/x.cmf","listen":"0.0.0.0:9911",
 *               "token":"secret"}
 * A token is REQUIRED beyond loopback. Returns 0 once the port is
 * known-bindable and the file exists, -1 with cortiq_last_error. */
int32_t cortiq_worker_start(const char *config_json);

/* Run every later generate through a peer holding the SAME model.
 * config_json: {"addr":"192.168.1.5:9911","token":"secret","split":0,
 *               "dtype":"f16","head":true}
 *   split - first layer the peer runs; 0 = all of them, this side keeps
 *           only the tokenizer. Default: half the stack.
 *   head  - the peer also owns lm_head and the sampler and answers token
 *           ids. Worth ~29 ms of a 73 ms token on a phone, because the
 *           head does not shrink as you move layers away.
 *   dtype - f32 reproduces local text bit for bit; f16 halves the wire.
 * NULL or {} clears it. The dial happens on the next generate, so an
 * unreachable peer fails there, with a message. Returns 0 or -1. */
int32_t cortiq_set_peer(const char *config_json);

/* What the peer is worth right now, as JSON: thermal_mc, powered,
 * cpu_khz_cur/max, mem_avail_kb, threads, platform. Absent fields mean
 * the platform does not expose them - never assume zero. "{}" when no
 * peer is connected. Valid until the next call on this thread. */
const char *cortiq_peer_stats(void);

/* NPU lane (Android, Snapdragon with Hexagon v68+): a prompt chunk's matrix
 * products are split between the CPU and the Hexagon DSP (our own integer-HVX
 * module over FastRPC). The engine times both ways and keeps the NPU only
 * where it is faster. cortiq_npu_status returns JSON valid until the next call
 * from the thread: supported, requested, available, prompt_verdict and
 * decode_verdict ("untested" | "npu" | "cpu") with their two timings, lanes,
 * weights_mb, calls, fallbacks, error. */
void cortiq_set_npu(bool enable);
void cortiq_npu_set_lib_dir(const char *dir);
const char *cortiq_npu_status(void);

#ifdef __cplusplus
}
#endif
#endif /* CORTIQ_H */
