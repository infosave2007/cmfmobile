//! Who answers a chat turn on the phone, and the built-in tools.
//!
//! The upstream C ABI knows one kind of routing, the lookup records; a file
//! whose router picks a *task* always runs the backbone there. Embryo-340M
//! holds both: ready answers as records, and the tasks `tools` and `hermes`,
//! trained over the frozen core and stored beside it. This module does what
//! `cortiq serve` does for it (`SkillRouter`, `/v1/completions` with
//! `builtin_tools`), without the server:
//!
//! - [`Router`] makes the one decision of a request, on its system turn (the
//!   offered functions included) and its last user message: a record answers,
//!   or a task, or the core. It keeps one pipeline per task, loaded on first
//!   use. The weights are one mapped file; a lane owns only its sequence state.
//! - [`rounds`] answers the calls of `calc` and `table` the model wrote with
//!   the engine's exact functions and lets the model go on from the result,
//!   up to [`ROUNDS`] times.

use std::collections::BTreeMap;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};

use cortiq_core::CmfModel;
use cortiq_engine::lookup::{self, LookupMode, LookupOutcome, LookupTable, LookupTables};
use cortiq_engine::router::{self, PromptFrame, RouteDecision, RouteOptions};
use cortiq_engine::tokenizer::Tokenizer;
use cortiq_engine::{Pipeline, ProbePrefix, SamplerConfig, tools};
use serde_json::{Value, json};

/// Tool rounds of one answer, as `cortiq serve` bounds them.
const ROUNDS: usize = 4;

/// A conversation as a client sends it: messages in the shape the chat
/// templates read (`tool_calls`, `reasoning_content` and the rest kept), and
/// the functions it offers.
#[derive(Debug, Default, Clone, PartialEq)]
pub(crate) struct Talk {
    pub messages: Vec<Value>,
    pub tools: Option<Vec<Value>>,
}

impl Talk {
    pub(crate) fn of_user(text: &str) -> Self {
        Self { messages: vec![json!({"role": "user", "content": text})], tools: None }
    }

    /// `[{"role","content",…}]`, or `{"messages":[…],"tools":[…]}`.
    pub(crate) fn parse(text: &str) -> Result<Self, String> {
        let (messages, tools) = match serde_json::from_str(text).map_err(|e| format!("messages: {e}"))? {
            Value::Array(m) => (m, None),
            Value::Object(mut o) => {
                let Some(Value::Array(m)) = o.remove("messages") else {
                    return Err("messages is not an array".into());
                };
                let tools = match o.remove("tools") {
                    None | Some(Value::Null) => None,
                    Some(Value::Array(t)) => Some(t).filter(|t| !t.is_empty()),
                    Some(_) => return Err("tools is not an array".into()),
                };
                (m, tools)
            }
            _ => return Err("messages is not an array".into()),
        };
        if messages.is_empty() {
            return Err("messages is empty".into());
        }
        let messages = messages.into_iter().map(message).collect::<Result<_, _>>()?;
        Ok(Self { messages, tools })
    }

    pub(crate) fn turns(&self) -> Vec<(&str, &str)> {
        self.messages.iter().map(|m| (role(m), content(m))).collect()
    }

    /// Nothing but roles and texts: any template renders it.
    pub(crate) fn plain(&self) -> Option<Vec<(String, String)>> {
        let plain = self.tools.is_none()
            && self.messages.iter().all(|m| m.as_object().is_some_and(|o| o.keys().all(|k| k == "role" || k == "content")));
        plain.then(|| self.turns().into_iter().map(|(r, t)| (r.to_string(), t.to_string())).collect())
    }
}

fn role(m: &Value) -> &str {
    m["role"].as_str().unwrap_or("")
}

fn content(m: &Value) -> &str {
    m["content"].as_str().unwrap_or("")
}

/// The arguments of a call go into the template as an object: OpenAI's wire
/// format has them as a string.
fn message(mut m: Value) -> Result<Value, String> {
    if !m["role"].is_string() {
        return Err("messages: a message has no role".into());
    }
    match &m["content"] {
        Value::String(_) => {}
        Value::Null => m["content"] = json!(""),
        _ => return Err("messages: content is not a string".into()),
    }
    for call in m.get_mut("tool_calls").and_then(Value::as_array_mut).into_iter().flatten() {
        if let Some(arguments) = call.get_mut("function").and_then(|f| f.get_mut("arguments"))
            && let Some(Ok(v @ Value::Object(_))) = arguments.as_str().map(serde_json::from_str)
        {
            *arguments = v;
        }
    }
    Ok(m)
}

/// What a request is routed on.
#[derive(Debug, PartialEq)]
pub(crate) struct Request {
    /// The leading system turn, with the functions the template writes in it.
    pub system: Option<String>,
    /// The user's messages, the last one first.
    pub turns: Vec<String>,
    /// `None`: the file's own template renders it.
    pub frame: Option<PromptFrame>,
}

impl Request {
    pub(crate) fn of_talk(talk: &Talk, tokenizer: &Tokenizer) -> Option<Self> {
        let turns: Vec<String> = talk
            .messages
            .iter()
            .rev()
            .filter(|m| role(m) == "user")
            .map(|m| content(m).to_string())
            .take(lookup::MEMORY_TURNS)
            .collect();
        if turns.is_empty() {
            return None;
        }
        let leading = talk
            .messages
            .first()
            .filter(|m| role(m) == "system" && !content(m).is_empty())
            .map(|m| content(m).to_string());
        let system = match &talk.tools {
            Some(tools) => with_tools(tokenizer, leading, tools),
            None => leading,
        };
        Some(Self { system, turns, frame: None })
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
        Some(Self { system, turns: vec![user.to_string()], frame: Some(PromptFrame::CmfImV1) })
    }
}

/// The system turn as the model reads it: the template puts the functions in.
fn with_tools(tokenizer: &Tokenizer, leading: Option<String>, tools: &[Value]) -> Option<String> {
    let mut messages: Vec<Value> = leading.iter().map(|s| json!({"role": "system", "content": s})).collect();
    messages.push(json!({"role": "user", "content": "x"}));
    tokenizer
        .render_chat_json(&messages, Some(tools), None)
        .as_deref()
        .and_then(router::cmf_im_v1_system_user_turn)
        .map(|(system, _)| system.to_owned())
        .or(leading)
}

/// One request, decided.
pub(crate) struct Decided {
    pub route: RouteDecision,
    pub outcome: LookupOutcome,
    /// The layers the router has run, for the pipeline that answers.
    pub prefix: Option<ProbePrefix>,
    /// The task that answers; `None`: a record or the core.
    pub task: Option<String>,
}

pub(crate) struct Router {
    /// φ runs here: its prefill resets the sequence, and on the generation
    /// pipeline that would throw the conversation away.
    probe: Mutex<Pipeline>,
    records: Arc<LookupTables>,
    lanes: Mutex<BTreeMap<String, Pipeline>>,
    cancel: Arc<AtomicBool>,
}

impl Router {
    /// `None` for a file whose router can pick neither a record nor a task,
    /// and for a V4.1 file, which never routes: those chats stay unchanged.
    pub(crate) fn open(model: &Arc<CmfModel>, cancel: &Arc<AtomicBool>) -> Result<Option<Self>, String> {
        if !router::is_router_v2(model) || model.arch().deepseek_v41.is_some() {
            return Ok(None);
        }
        let records = lookup::tables_of(model);
        let tasks = router::routable_skills(&model.header, RouteOptions::default())
            .iter()
            .any(|s| !LookupTable::is_lookup(model, &s.id));
        if !tasks && !records.any() {
            return Ok(None);
        }
        for id in records.ids() {
            records.get(&id)?;
        }
        let mut probe =
            Pipeline::from_model(model, SamplerConfig::default()).map_err(|e| format!("router probe: {e}"))?;
        // Its layers up to φ are the backbone's too: the answer starts there.
        probe.set_probe_keep(true);
        Ok(Some(Self { probe: Mutex::new(probe), records, lanes: Mutex::new(BTreeMap::new()), cancel: cancel.clone() }))
    }

    /// `SkillRouter::decide_lookup_turns_system` of `cortiq serve`.
    pub(crate) fn decide(&self, model: &Arc<CmfModel>, r: &Request) -> Result<Decided, String> {
        let opts = RouteOptions::default();
        let turns: Vec<&str> = r.turns.iter().map(String::as_str).collect();
        let last = *turns.first().ok_or("nothing to route on")?;
        let reads_system = model.header.router.as_ref().is_some_and(|p| p.phi.system.is_some());
        let mut probe = self.probe.lock().unwrap_or_else(|e| e.into_inner());
        let frame = r.frame.unwrap_or_else(|| router::chat_frame(&probe.tokenizer));
        // The router is fitted on the exact φ, and a phone's GPU path would
        // spend its first walk on arbitrating kernels.
        let d = cortiq_engine::gpu::cpu_scope(|| {
            if reads_system {
                router::route_request_system(model, &mut probe, r.system.as_deref(), last, opts)
            } else {
                router::route_turns_keyed(model, &mut probe, &turns, opts)
            }
        });
        let prefix = probe.take_probe_prefix().filter(|_| reads_system);
        drop(probe);
        let d = router::enforce_prompt_contract(&model.header, d, frame, false).0;
        let gate = lookup::KeyFirstGate::new(opts, frame);
        let (route, outcome) = lookup::resolve_lookup_gated(&self.records, d, Some(gate), &turns, LookupMode::Answer)?;
        let task = route.skill().filter(|id| !LookupTable::is_lookup(model, id)).map(str::to_string);
        let prefix = prefix.filter(|p| task.as_deref().is_none_or(|id| shares_layers(model, id, p.layer())));
        Ok(Decided { route, outcome, prefix, task })
    }

    /// The messages the network reads: an exchange a ready answer settled is
    /// left out, a small model repeats it otherwise.
    pub(crate) fn network_turns(&self, talk: &mut Talk) {
        let mut keep = self.records.network_turns(&talk.turns()).into_iter();
        talk.messages.retain(|_| keep.next().unwrap_or(true));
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
            widen(model, &mut lane);
            // `cortiq_cancel` stops whichever pipeline answers.
            lane.cancel = self.cancel.clone();
            lanes.insert(task.to_string(), lane);
        }
        let lane = lanes.get_mut(task).expect("just inserted");
        lane.set_sampler_config(sampler.clone());
        f(lane)
    }
}

/// The positions Embryo's conversations may take on the CPU.
const EMBRYO_CONTEXT: usize = 65_536;

/// The engine stops every file at 32768 positions, and agents (Hermes) refuse
/// a model with fewer than 64000. Embryo is made for 131072 and its rows are
/// small and taken as they come, so its window opens wider. Not on a GPU,
/// which reserves the whole window at once, and not over `CMF_MAX_SEQ`.
pub(crate) fn widen(model: &CmfModel, pipeline: &mut Pipeline) {
    let arch = &model.header.arch;
    if arch.arch_name == "cortiq_embryo"
        && std::env::var_os("CMF_MAX_SEQ").is_none()
        && !cortiq_engine::pipeline::GLOBAL_USE_GPU.load(std::sync::atomic::Ordering::Relaxed)
    {
        pipeline.kv_cache.max_seq_len = arch.max_position_embeddings.min(EMBRYO_CONTEXT);
    }
}

/// Does the lane of `task` have the core's layers `0..=layer`?
fn shares_layers(model: &CmfModel, task: &str, layer: usize) -> bool {
    model.header.skills.iter().find(|s| s.id == task).is_some_and(|s| s.layers.iter().all(|&l| l > layer))
}

/// The functions a reply may call: the client's, and the ones answered here
/// when they are on. `None` leaves the reply free.
pub(crate) fn callable(tools: Option<&[Value]>, builtin: bool) -> Option<Vec<Value>> {
    let mut all = tools?.to_vec();
    if builtin {
        all.extend(tools::descriptions().into_iter().filter(|d| d["name"] == "calc" || d["name"] == "table"));
    }
    Some(all)
}

/// What the built-in tools did during one answer.
#[derive(Default)]
pub(crate) struct Tools {
    calls: Vec<Value>,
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
        json!({"calls": self.calls, "transcript": self.transcript, "text": text}).to_string()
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
    prompt: String,
    text: String,
    cancel: &AtomicBool,
    emit: &mut dyn FnMut(&str) -> bool,
    generate: &mut dyn FnMut(&str) -> Result<(String, usize), String>,
) -> Result<(String, usize, Tools), String> {
    let (mut so_far, mut text, mut tokens, mut done) = (prompt, text, 0, Tools::default());
    for _ in 0..ROUNDS {
        if cancel.load(Ordering::Relaxed) || !all_builtin(&text) {
            break;
        }
        let Some(round) = tools::round(&so_far, &text) else { break };
        let next = tools::continue_prompt(&so_far, &text, &round);
        done.transcript.push_str(&next[so_far.len()..]);
        let mut shown = String::new();
        for (name, arguments, result) in &round.calls {
            done.calls.push(json!({"name": name, "arguments": arguments, "result": result}));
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
        rounds(PROMPT.into(), call.into(), &AtomicBool::new(false), &mut |_| true, &mut |_| {
            turns += 1;
            Ok((call.into(), 1))
        })
        .unwrap();
        assert_eq!(turns, ROUNDS);
    }

    #[test]
    fn a_request_is_the_leading_system_turn_and_the_user_messages() {
        let r = Request::of_prompt(PROMPT).unwrap();
        assert_eq!(r.system.as_deref(), Some("tools"));
        assert_eq!(r.turns.len(), 1);
        assert!(Request::of_prompt("plain text").is_none());
    }

    #[test]
    fn messages_come_with_or_without_tools() {
        let t = Talk::parse(r#"[{"role":"user","content":"hi"}]"#).unwrap();
        assert_eq!(t, Talk::of_user("hi"));
        assert_eq!(t.plain().unwrap(), [("user".to_string(), "hi".to_string())]);
        let t = Talk::parse(
            r#"{"messages":[{"role":"user","content":"hi"},
                {"role":"assistant","content":null,"tool_calls":[{"id":"1","function":{"name":"f","arguments":"{\"a\": 1}"}}]},
                {"role":"tool","tool_call_id":"1","content":"ok"}],
               "tools":[{"type":"function","function":{"name":"f"}}]}"#,
        )
        .unwrap();
        assert!(t.plain().is_none());
        assert_eq!(t.messages[1]["content"], "");
        assert_eq!(t.messages[1]["tool_calls"][0]["function"]["arguments"], json!({"a": 1}));
        assert_eq!(t.tools.as_ref().unwrap().len(), 1);
        for bad in ["[]", "{}", r#"[{"content":"x"}]"#, r#"[{"role":"user","content":[1]}]"#, "nope"] {
            assert!(Talk::parse(bad).is_err(), "{bad}");
        }
        assert!(Talk::parse(r#"{"messages":[{"role":"user","content":"x"}],"tools":[]}"#).unwrap().tools.is_none());
    }

    #[test]
    fn the_built_in_tools_join_the_offered_ones() {
        let mine = [json!({"type": "function", "function": {"name": "f"}})];
        assert_eq!(callable(None, true), None);
        assert_eq!(callable(Some(&mine), false).unwrap().len(), 1);
        assert_eq!(callable(Some(&mine), true).unwrap().len(), 3);
    }
}
