//! Task lanes and built-in tools of a chat turn, on the phone.
//!
//! The upstream C ABI knows one kind of routing, the lookup records of
//! Embryo-56M; a file whose router picks a *task* always ran the backbone
//! there. Embryo-340M ships such a task: `tools`, trained over the frozen
//! core and stored beside it, which the router (φ after layer 7) chooses when
//! the system turn offers tools and the request needs one. This module does
//! what `cortiq serve` does for it (`SkillRouter`, `/v1/completions` with
//! `builtin_tools`), without the server:
//!
//! - [`TaskRouter`] decides a request on its leading system turn and its last
//!   user message and keeps one pipeline per task, loaded on first use. The
//!   weights are one mapped file; a lane owns only its sequence state.
//! - [`rounds`] answers the calls of `calc` and `table` the model wrote with
//!   the engine's exact functions and lets the model go on from the result,
//!   up to [`ROUNDS`] times.

use std::collections::BTreeMap;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};

use cortiq_core::CmfModel;
use cortiq_engine::lookup::LookupTable;
use cortiq_engine::router::{self, PromptFrame, RouteDecision, RouteOptions};
use cortiq_engine::{Pipeline, ProbePrefix, SamplerConfig, tools};

/// Tool rounds of one answer, as `cortiq serve` bounds them.
const ROUNDS: usize = 4;

/// What a request is routed on: its leading system turn and its last user
/// message.
pub(crate) struct Request {
    pub system: Option<String>,
    pub user: String,
    pub frame: PromptFrame,
}

impl Request {
    /// A conversation, rendered by the file's own template (`frame`).
    pub(crate) fn of_history(history: &[(String, String)], frame: PromptFrame) -> Option<Self> {
        let user = history.iter().rev().find(|(role, _)| role == "user")?.1.clone();
        let system = history
            .first()
            .filter(|(role, text)| role == "system" && !text.is_empty())
            .map(|(_, text)| text.clone());
        Some(Self { system, user, frame })
    }

    /// A raw prompt that is exactly one user turn, with or without a system
    /// turn before it. Anything else has no single turn to route on.
    pub(crate) fn of_prompt(prompt: &str) -> Option<Self> {
        let (system, user) = match router::cmf_im_v1_single_user_turn(prompt) {
            Some(q) => (None, q),
            None => {
                let (s, q) = router::cmf_im_v1_system_user_turn(prompt)?;
                (Some(s.to_string()), q)
            }
        };
        Some(Self { system, user: user.to_string(), frame: PromptFrame::CmfImV1 })
    }
}

pub(crate) struct TaskRouter {
    /// φ runs here: its prefill resets the sequence, and on the generation
    /// pipeline that would throw the conversation away.
    probe: Mutex<Pipeline>,
    lanes: Mutex<BTreeMap<String, Pipeline>>,
    cancel: Arc<AtomicBool>,
}

impl TaskRouter {
    /// `None` for a file whose router can pick no task.
    pub(crate) fn open(model: &Arc<CmfModel>, cancel: &Arc<AtomicBool>) -> Result<Option<Self>, String> {
        let tasks = router::is_router_v2(model)
            && router::routable_skills(&model.header, RouteOptions::default())
                .iter()
                .any(|s| !LookupTable::is_lookup(model, &s.id));
        if !tasks {
            return Ok(None);
        }
        let mut probe =
            Pipeline::from_model(model, SamplerConfig::default()).map_err(|e| format!("router probe: {e}"))?;
        // Its layers up to φ are the backbone's too: the answer starts there.
        probe.set_probe_keep(true);
        Ok(Some(Self { probe: Mutex::new(probe), lanes: Mutex::new(BTreeMap::new()), cancel: cancel.clone() }))
    }

    /// The decision, and the probe's rows when the backbone answers (a task
    /// that replaces the layers below φ reads the prompt from the start).
    pub(crate) fn decide(&self, model: &Arc<CmfModel>, r: &Request) -> (RouteDecision, Option<ProbePrefix>) {
        let mut probe = self.probe.lock().unwrap_or_else(|e| e.into_inner());
        // The router is fitted on the exact φ, and a phone's GPU path would
        // spend its first walk on arbitrating kernels.
        let d = cortiq_engine::gpu::cpu_scope(|| {
            router::route_request_system(model, &mut probe, r.system.as_deref(), &r.user, RouteOptions::default())
        });
        let prefix = probe.take_probe_prefix();
        drop(probe);
        let d = router::enforce_prompt_contract(&model.header, d, r.frame, false).0;
        let prefix = prefix.filter(|_| d.skill().is_none());
        (d, prefix)
    }

    /// Runs `f` on the lane of `task`, loading it the first time.
    pub(crate) fn on_lane<T>(
        &self,
        model: &Arc<CmfModel>,
        task: &str,
        sampler: &SamplerConfig,
        f: impl FnOnce(&mut Pipeline) -> Result<T, String>,
    ) -> Result<T, String> {
        let mut lanes = self.lanes.lock().unwrap_or_else(|e| e.into_inner());
        if !lanes.contains_key(task) {
            let mut lane = Pipeline::from_model_with_skill(model, sampler.clone(), Some(task))
                .map_err(|e| format!("task '{task}': {e}"))?;
            // `cortiq_cancel` stops whichever pipeline answers.
            lane.cancel = self.cancel.clone();
            lanes.insert(task.to_string(), lane);
        }
        let lane = lanes.get_mut(task).expect("just inserted");
        lane.set_sampler_config(sampler.clone());
        f(lane)
    }
}

/// What the built-in tools did during one answer.
#[derive(Default)]
pub(crate) struct Tools {
    calls: Vec<serde_json::Value>,
    /// The turns between the prompt and the last answer, as the model read them.
    transcript: String,
}

impl Tools {
    /// `{"calls":[{"name","arguments","result"}],"transcript":"…","text":"…"}`,
    /// `text` being the last answer alone; `{}` when no tool ran.
    pub(crate) fn json(&self, text: &str) -> String {
        if self.calls.is_empty() {
            return "{}".to_string();
        }
        serde_json::json!({"calls": self.calls, "transcript": self.transcript, "text": text}).to_string()
    }
}

/// Are all calls of `text` ones this module answers? `help` reads the man
/// pages of the machine, which a phone does not have: the client's.
fn all_builtin(text: &str) -> bool {
    let calls = tools::turn_calls(text);
    !calls.is_empty() && calls.iter().all(|c| matches!(c, Some((n, _)) if n == "calc" || n == "table"))
}

/// Answers the calls of `text` (the model's turn after `prompt`) and lets
/// `generate` go on from them while the model keeps calling. `emit` receives
/// each result as `<tool_response>…</tool_response>`, so a reader of the
/// stream sees the call and its answer; it returns false to stop. Yields the
/// tokens generated here and the last turn's text.
pub(crate) fn rounds(
    manual: Option<&crate::portable::Memory>,
    prompt: String,
    text: String,
    cancel: &AtomicBool,
    emit: &mut dyn FnMut(&str) -> bool,
    generate: &mut dyn FnMut(&str) -> Result<(String, usize), String>,
) -> Result<(String, usize, Tools), String> {
    let (mut so_far, mut text, mut tokens, mut done) = (prompt, text, 0, Tools::default());
    for _ in 0..ROUNDS {
        if cancel.load(Ordering::Relaxed) {
            break;
        }
        let round = if all_builtin(&text) {
            let Some(r) = tools::round(&so_far, &text) else { break };
            r
        } else if let Some(m) = manual
            && let [Some((name, args))] = tools::turn_calls(&text).as_slice()
            && name == "lookup"
            && let Some(q) = args.get("query").and_then(|s| s.as_str())
            && q.bytes().all(|c| c.is_ascii_alphanumeric() || matches!(c, b'_' | b'-'))
            && let Some(card) = m.answer(&format!("manual {q}"))
        {
            tools::Round {
                calls: vec![(name.clone(), args.clone(), card.to_string())],
                tool_turns: format!("<|im_start|>tool\n<tool_response>\n{card}\n</tool_response><|im_end|>\n"),
            }
        } else {
            break;
        };
        let next = tools::continue_prompt(&so_far, &text, &round);
        done.transcript.push_str(&next[so_far.len()..]);
        let mut shown = String::new();
        for (name, arguments, result) in &round.calls {
            done.calls.push(serde_json::json!({"name": name, "arguments": arguments, "result": result}));
            shown.push_str(&format!("\n<tool_response>\n{result}\n</tool_response>\n"));
        }
        so_far = next;
        if !emit(&shown) {
            break;
        }
        let (t, n) = generate(&so_far)?;
        text = t;
        tokens += n;
    }
    Ok((text, tokens, done))
}

#[cfg(test)]
mod tests {
    use super::*;

    const PROMPT: &str = "<|im_start|>system\ntools<|im_end|>\n<|im_start|>user\nOutput of `wc -l *.log`:\n  542 db.log\n  391 debug.log\n  220 boot.log\n\nHow many lines do boot.log and debug.log have together?<|im_end|>\n<|im_start|>assistant\n";

    #[test]
    fn a_table_call_is_answered_and_the_model_goes_on() {
        let call = r#"<tool_call>{"name": "table", "arguments": {"op": "sum", "column": 1, "rows": ["boot.log", "debug.log"]}}</tool_call>"#;
        let mut shown = String::new();
        let mut seen = String::new();
        let (text, n, done) = rounds(
            None,
            PROMPT.into(),
            call.into(),
            &AtomicBool::new(false),
            &mut |s| {
                shown.push_str(s);
                true
            },
            &mut |p| {
                seen = p.to_string();
                Ok(("611".into(), 3))
            },
        )
        .unwrap();
        assert_eq!((text.as_str(), n), ("611", 3));
        assert_eq!(shown, "\n<tool_response>\n611\n</tool_response>\n");
        assert!(seen.ends_with("<tool_response>\n611\n</tool_response><|im_end|>\n<|im_start|>assistant\n"), "{seen}");
        let v: serde_json::Value = serde_json::from_str(&done.json(&text)).unwrap();
        assert_eq!(v["calls"][0]["result"], "611");
        assert_eq!(format!("{PROMPT}{}", v["transcript"].as_str().unwrap()), seen);
    }

    #[test]
    fn a_call_of_the_client_or_a_plain_answer_stays_as_it_is() {
        for text in [
            "The answer is 4.",
            r#"<tool_call>{"name": "terminal", "arguments": {"command": "ls"}}</tool_call>"#,
            r#"<tool_call>{"name": "help", "arguments": {"command": "tar"}}</tool_call>"#,
            "<tool_call>not json</tool_call>",
        ] {
            let (t, n, done) = rounds(
                None,
                PROMPT.into(),
                text.into(),
                &AtomicBool::new(false),
                &mut |_| panic!("nothing to show"),
                &mut |_| panic!("nothing to go on from"),
            )
            .unwrap();
            assert_eq!((t.as_str(), n, done.json(&t).as_str()), (text, 0, "{}"));
        }
    }

    #[test]
    fn a_model_that_keeps_calling_is_stopped() {
        let call = r#"<tool_call>{"name": "calc", "arguments": {"expression": "1+1"}}</tool_call>"#;
        let mut turns = 0;
        rounds(None, PROMPT.into(), call.into(), &AtomicBool::new(false), &mut |_| true, &mut |_| {
            turns += 1;
            Ok((call.into(), 1))
        })
        .unwrap();
        assert_eq!(turns, ROUNDS);
    }

    #[test]
    fn a_request_is_the_leading_system_turn_and_the_last_user_message() {
        let turn = |r: &str, t: &str| (r.to_string(), t.to_string());
        let h = [turn("system", "S"), turn("user", "one"), turn("assistant", "a"), turn("user", "two")];
        let r = Request::of_history(&h, PromptFrame::CmfImV1).unwrap();
        assert_eq!((r.system.as_deref(), r.user.as_str()), (Some("S"), "two"));
        assert!(Request::of_history(&h[..1], PromptFrame::CmfImV1).is_none());
        let r = Request::of_prompt(PROMPT).unwrap();
        assert_eq!(r.system.as_deref(), Some("tools"));
        assert!(Request::of_prompt("plain text").is_none());
    }
}
