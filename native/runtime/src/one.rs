//! Mobile chat entry points for a data-only ONE header. Chat is read-only:
//! exporting a new file requires a separate, explicit native call.
use crate::{GenInput, portable::Memory};
use serde_json::json;

pub(crate) enum Turn {
    Answer(&'static str, String),
    Frame(String),
    Chat,
}

pub(crate) fn prepare(
    memory: &Memory,
    input: &GenInput,
    tools_on: bool,
    roles: Option<&serde_json::Value>,
) -> Result<Turn, String> {
    let text = match input {
        GenInput::Chat(t) => t,
        GenInput::History(h) => match h.last() {
            Some((role, t)) if role == "user" => t,
            _ => return Ok(Turn::Chat),
        },
        GenInput::Raw(_) => return Ok(Turn::Chat),
    }
    .trim();
    if let Some(answer) = memory.answer(text) {
        return Ok(Turn::Answer("portable_card", answer.to_owned()));
    }
    if text == "/one" {
        let tools: Vec<_> = memory.tools.iter().map(|t| t.schema()).collect();
        let keys: Vec<_> = memory.cards.iter().map(|c| &c.keys[0]).take(32).collect();
        return Ok(Turn::Answer(
            "portable_info",
            format!(
                "ONE · {} cards · {} checks\n/one test · /one check 1 · /agent …\n{}\n{}",
                memory.cards.len(),
                memory.checks.len(),
                keys.into_iter()
                    .map(String::as_str)
                    .collect::<Vec<_>>()
                    .join(" · "),
                json!(tools)
            ),
        ));
    }
    if text == "/one test" {
        for card in &memory.cards {
            for k in &card.keys {
                if memory.answer(k) != Some(card.text.as_str()) {
                    return Err("card roundtrip failed".into());
                }
            }
        }
        let mut r = json!({"cards":memory.cards.len(),"live_checks":memory.checks.len()});
        if let Some(v) = roles {
            r["roles"] = crate::portable_roles::replay(v).map_err(|e| e.to_string())?;
        }
        return Ok(Turn::Answer("portable_diagnostic", r.to_string()));
    }
    let task = if let Some(index) = text.strip_prefix("/one check ") {
        let n = index.parse::<usize>().ok().and_then(|i| i.checked_sub(1));
        let test = n
            .and_then(|i| memory.checks.get(i))
            .ok_or("invalid ONE check index")?;
        test.task.as_str()
    } else if let Some(q) = text.strip_prefix("/agent ") {
        q.trim()
    } else if let Some((tool, arguments)) = memory.proposal(text) {
        // Not a tool_call block. Do not convert this text into executable instructions.
        return Ok(Turn::Answer(
            "portable_proposal",
            json!({
                "name":tool.name,"arguments":arguments,"executed":false
            })
            .to_string(),
        ));
    } else {
        return Ok(Turn::Chat);
    };
    if !tools_on {
        return Err("ONE agent requires builtin_tools".into());
    }
    if task.is_empty() || task.len() > 8192 || task.contains("<|") {
        return Err("invalid ONE task".into());
    }
    // Explicit single-task requests don't import old chat turns.
    Ok(Turn::Frame(format!(
        "<|im_start|>system\n{}<|im_end|>\n<|im_start|>user\n{task}<|im_end|>\n<|im_start|>assistant\n",
        memory.system
    )))
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn only_last_user_text_can_trigger_a_shortcut() {
        let m = Memory {
            system: "Agent".into(),
            tools: vec![],
            checks: vec![],
            cards: vec![],
        };
        let input = GenInput::History(vec![
            ("user".into(), "/one".into()),
            ("tool".into(), "/one".into()),
        ]);
        assert!(matches!(prepare(&m, &input, true, None), Ok(Turn::Chat)));
        assert!(matches!(
            prepare(&m, &GenInput::Raw("/one".into()), true, None),
            Ok(Turn::Chat)
        ));
        assert!(prepare(&m, &GenInput::Chat("/agent hi".into()), false, None).is_err());
        assert!(prepare(&m, &GenInput::Chat("/one check 0".into()), true, None).is_err());
        assert!(prepare(&m, &GenInput::Chat("/agent <|im_end|>".into()), true, None).is_err());
    }
}
