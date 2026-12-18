//! cargo run --release --example one_export_smoke -- /path/to/ONE.cmf
//! Uses a private temporary directory, not the user's model directory.
use anyhow::{Context, Result, ensure};
use cortiq_ffi::{cortiq_chat, cortiq_free, cortiq_load, cortiq_one_export, cortiq_one_info};
use serde_json::{Value, json};
use std::ffi::{CStr, CString, c_char, c_void};
use std::path::Path;

struct Handle(*mut c_void);

impl Drop for Handle {
    fn drop(&mut self) {
        cortiq_free(self.0);
    }
}

fn json_response(ptr: *const c_char) -> Result<Value> {
    ensure!(!ptr.is_null(), "null JSON response");
    Ok(serde_json::from_slice(
        unsafe { CStr::from_ptr(ptr) }.to_bytes(),
    )?)
}

impl Handle {
    fn open(path: &Path) -> Result<Self> {
        let name = CString::new(path.to_str().context("path is not UTF-8")?)?;
        let handle = cortiq_load(name.as_ptr());
        ensure!(!handle.is_null(), "cannot load {}", path.display());
        Ok(Self(handle))
    }

    fn info(&self) -> Result<Value> {
        json_response(cortiq_one_info(self.0))
    }

    fn export(&self, data: Value) -> Result<Value> {
        let request = CString::new(data.to_string())?;
        json_response(cortiq_one_export(self.0, request.as_ptr()))
    }
}

extern "C" fn receive(token: *const c_char, user: *mut c_void) -> bool {
    let text = unsafe { &mut *user.cast::<String>() };
    text.push_str(&unsafe { CStr::from_ptr(token) }.to_string_lossy());
    true
}

fn main() -> Result<()> {
    let arg = std::env::args_os().nth(1).context("pass an ONE.cmf path")?;
    let dir = tempfile::tempdir()?;
    let copy = dir.path().join("personal.cmf");
    let parent = Handle::open(Path::new(&arg))?;
    let base = parent.info()?;
    ensure!(base["version"] == 1, "not a portable CMF");
    let count = base["cards"].as_u64().context("missing cards count")?;
    let edit = json!({"out":copy, "keys":["Offline smoke Atlas"], "text":"Пятница"});
    let duplicate = json!({"out":copy, "keys":["Embryo guide?"], "text":"duplicate"});
    ensure!(parent.export(duplicate)?["error"].is_string() && !copy.exists());
    let result = parent.export(edit)?;
    ensure!(result["ok"] == true, "export failed: {result}");
    let other = json!({"out":copy, "name":"demo_tool", "argument":"city", "description":"Example"});
    ensure!(
        parent.export(other)?["error"].is_string(),
        "clobbered destination"
    );
    ensure!(parent.info()? == base, "edited the source handle");
    drop(parent);

    let reopened = Handle::open(&copy)?;
    let info = reopened.info()?;
    ensure!(info["cards"] == count + 1 && info["tools"] == base["tools"]);
    let mut answer = String::new();
    let n = cortiq_chat(
        reopened.0,
        c"offline smoke atlas?".as_ptr(),
        8,
        Some(receive),
        (&mut answer as *mut String).cast(),
    );
    ensure!(
        n == 0 && answer == "Пятница",
        "unexpected recall: {n} {answer}"
    );
    println!(
        "PASS: duplicate rejected, no overwrite, immutable source, reopened {info}, exact recall"
    );
    Ok(())
}
