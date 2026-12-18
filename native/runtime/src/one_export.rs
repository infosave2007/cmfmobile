//! Portable memory is immutable while loaded. Each explicit edit creates a
//! separate, verified CMF; no ambient destination, executable or overwrite.
use super::{Ctx, set_last_json};
use crate::portable::{Card, KEY, Memory, Tool};
use anyhow::{Context, Result, ensure};
use cortiq_core::CmfModel;
use serde::Deserialize;
use serde_json::json;
use std::ffi::{CStr, c_char, c_void};
use std::fs;
use std::io::{ErrorKind, Read, Write};
use std::panic::{AssertUnwindSafe, catch_unwind};
use std::path::{Path, PathBuf};

#[derive(Deserialize)]
#[serde(untagged, deny_unknown_fields)]
enum Edit {
    Remember {
        out: PathBuf,
        keys: Vec<String>,
        text: String,
    },
    Register {
        out: PathBuf,
        name: String,
        argument: String,
        description: String,
    },
}

fn checked(path: &Path) -> Result<CmfModel> {
    let model = CmfModel::open(path)?;
    ensure!(
        model.header.shard.is_none(),
        "portable export requires one file"
    );
    ensure!(model.verify().is_empty(), "CMF integrity check failed");
    Ok(model)
}

fn export(ctx: &Ctx, request: &[u8]) -> Result<()> {
    ensure!(request.len() <= 65536, "request too large");
    let mut memory = ctx.memory.clone().context("not a portable CMF")?;
    let out = match serde_json::from_slice::<Edit>(request)? {
        Edit::Remember { out, keys, text } => {
            memory.cards.push(Card { keys, text });
            out
        }
        Edit::Register {
            out,
            name,
            argument,
            description,
        } => {
            memory.tools.push(Tool {
                name,
                argument,
                description,
            });
            out
        }
    };
    memory.validate()?;
    ensure!(
        out.is_absolute() && out.extension().is_some_and(|e| e == "cmf"),
        "expected an absolute .cmf path"
    );
    let parent = out.parent().context("no destination directory")?;
    ensure!(
        parent.symlink_metadata()?.is_dir(),
        "expected a real destination directory"
    );
    let dir = parent.canonicalize()?;
    let dest = dir.join(out.file_name().context("invalid destination")?);
    // Includes dangling symlinks. persist_noclobber is the final race-safe check.
    ensure!(
        matches!(dest.symlink_metadata(), Err(e) if e.kind() == ErrorKind::NotFound),
        "output already exists or is inaccessible"
    );

    let model = &ctx.model;
    ensure!(
        model.header.shard.is_none(),
        "portable export requires one file"
    );
    ensure!(
        model.path.symlink_metadata()?.is_file(),
        "not a regular source file"
    );
    // A stale handle must not silently export a replacement at the old path.
    // Check the active header/directory pointers and hashes in the envelope;
    // copy only from the handle's own mapping, never from the reopened path.
    let bytes = model.primary_bytes();
    let mut envelope = [0u8; 128];
    let mut disk = fs::File::open(&model.path)?;
    disk.read_exact(&mut envelope)?;
    ensure!(
        disk.metadata()?.len() == bytes.len() as u64 && bytes.starts_with(&envelope),
        "source changed; reload first"
    );

    let mut temp = tempfile::NamedTempFile::new_in(dir)?;
    temp.write_all(bytes)?;
    temp.as_file().sync_all()?;
    let snapshot = checked(temp.path())?;
    ensure!(
        snapshot.dir_hash() == model.dir_hash()
            && serde_json::to_vec(&snapshot.header)? == serde_json::to_vec(&model.header)?,
        "source header changed; reload first"
    );
    drop(snapshot);

    let data = serde_json::to_value(&memory)?;
    CmfModel::update_header_append(temp.path(), |header| {
        if let Some(provenance) = header.provenance.as_mut() {
            provenance[KEY]["memory"] = data;
        }
    })?;
    temp.as_file().sync_all()?;
    let child = checked(temp.path())?;
    ensure!(
        child.dir_hash() == model.dir_hash()
            && Memory::read(&child.header)?.as_ref() == Some(&memory),
        "export readback failed"
    );
    drop(child);
    temp.persist_noclobber(dest)?;
    Ok(())
}

/// The caller owns a live text handle for the duration of this synchronous call.
#[unsafe(no_mangle)]
pub extern "C" fn cortiq_one_info(handle: *mut c_void) -> *const c_char {
    match catch_unwind(AssertUnwindSafe(|| {
        let memory = unsafe { handle.cast::<Ctx>().as_ref() }.and_then(|c| c.memory.as_ref());
        match memory {
            Some(m) => set_last_json(
                &json!({
                    "version": 1, "cards": m.cards.len(), "tools": m.tools.len()
                })
                .to_string(),
            ),
            None => set_last_json("{}"),
        }
    })) {
        Ok(ptr) => ptr,
        Err(_) => c"{}".as_ptr(),
    }
}

/// The JSON request must be a NUL-terminated UTF-8 string from the host app.
#[unsafe(no_mangle)]
pub extern "C" fn cortiq_one_export(
    handle: *mut c_void,
    request_json: *const c_char,
) -> *const c_char {
    match catch_unwind(AssertUnwindSafe(|| {
        let ctx = unsafe { handle.cast::<Ctx>().as_ref() };
        let result = match ctx {
            Some(ctx) if !request_json.is_null() => {
                export(ctx, unsafe { CStr::from_ptr(request_json) }.to_bytes())
            }
            _ => Err(anyhow::anyhow!("missing handle or request")),
        };
        match result {
            Ok(()) => set_last_json(r#"{"ok":true}"#),
            Err(e) => set_last_json(&json!({"error": e.to_string()}).to_string()),
        }
    })) {
        Ok(ptr) => ptr,
        Err(_) => c"{\"error\":\"portable export failed\"}".as_ptr(),
    }
}
