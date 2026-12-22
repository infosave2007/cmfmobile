//! Requests through the C ABI on this machine, as the app makes them.
//!
//! `cargo run --release --example agent_smoke -- FILE.cmf requests.jsonl`,
//! one request a line: `{"messages": [...], "tools": [...]}` or `{"prompt": "..."}`, with
//! optional `max_tokens`, `options` (the JSON of `cortiq_set_options`).
//! Prints one JSON line a request: the streamed text, the route, the tools.

use std::ffi::{CStr, CString, c_char, c_void};

extern "C" fn on_token(token: *const c_char, user: *mut c_void) -> bool {
    let out = unsafe { &mut *(user as *mut String) };
    out.push_str(&unsafe { CStr::from_ptr(token) }.to_string_lossy());
    true
}

fn text(p: *const c_char) -> String {
    unsafe { CStr::from_ptr(p) }.to_string_lossy().into_owned()
}

fn main() {
    let args: Vec<String> = std::env::args().collect();
    // As the app loads a model: the GPU is off unless asked for.
    cortiq_ffi::cortiq_set_gpu(std::env::var("GPU").as_deref() == Ok("1"));
    let file = CString::new(args[1].as_str()).unwrap();
    let h = cortiq_ffi::cortiq_load(file.as_ptr());
    assert!(!h.is_null(), "{}", text(cortiq_ffi::cortiq_last_error()));
    for line in std::fs::read_to_string(&args[2]).unwrap().lines() {
        let r: serde_json::Value = serde_json::from_str(line).unwrap();
        if let Some(o) = r.get("options") {
            let o = CString::new(o.to_string()).unwrap();
            assert_eq!(cortiq_ffi::cortiq_set_options(h, o.as_ptr()), 0, "{}", text(cortiq_ffi::cortiq_last_error()));
        }
        let max = r["max_tokens"].as_u64().unwrap_or(200) as u32;
        let mut out = String::new();
        let user = &mut out as *mut String as *mut c_void;
        let t0 = std::time::Instant::now();
        let n = if let Some(p) = r["prompt"].as_str() {
            let p = CString::new(p).unwrap();
            cortiq_ffi::cortiq_complete(h, p.as_ptr(), max, Some(on_token), user)
        } else {
            let m = serde_json::json!({"messages": r["messages"], "tools": r["tools"]});
            let m = CString::new(m.to_string()).unwrap();
            cortiq_ffi::cortiq_chat_messages(h, m.as_ptr(), max, Some(on_token), user)
        };
        let error = if n < 0 { text(cortiq_ffi::cortiq_last_error()) } else { String::new() };
        let parse = |s: String| serde_json::from_str::<serde_json::Value>(&s).unwrap_or_default();
        println!(
            "{}",
            serde_json::json!({
                "id": r["id"], "tokens": n, "ms": t0.elapsed().as_millis() as u64, "text": out, "error": error,
                "route": parse(text(cortiq_ffi::cortiq_last_route(h))),
                "tools": parse(text(cortiq_ffi::cortiq_last_tools(h))),
                "usage": parse(text(cortiq_ffi::cortiq_last_usage(h))),
            })
        );
    }
    cortiq_ffi::cortiq_free(h);
}
