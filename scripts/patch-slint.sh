#!/usr/bin/env bash
# Slint's Android backend does not expose pressure/tilt/tool type; add that.
set -euo pipefail
cd "$(dirname "$0")/.."
V=1.19.1; N=i-slint-backend-android-activity
rm -rf "vendor/$N"; mkdir -p vendor
curl -fsSL "https://static.crates.io/crates/$N/$N-$V.crate" | tar xz -C vendor
mv "vendor/$N-$V" "vendor/$N"
python3 - "vendor/$N" <<'PY'
import sys, pathlib
root = pathlib.Path(sys.argv[1])
adapter = root / "androidwindowadapter.rs"
anchor = "InputEvent::MotionEvent(motion_event) => {\n"
src = adapter.read_text()
assert src.count(anchor) == 1, "patch anchor changed"
adapter.write_text(src.replace(anchor, anchor +
    "if let Some(p) = motion_event.pointers().next() { crate::stylus::record(&p); }\n"))
with (root / "lib.rs").open("a") as f:
    f.write('''
pub mod stylus {
    use super::android_activity::input::{Axis, Pointer, ToolType};
    use std::sync::Mutex;

    #[derive(Clone, Copy)]
    pub struct Sample { pub tool: &'static str, pub pressure: f32, pub tilt: f32 }

    static LATEST: Mutex<Option<Sample>> = Mutex::new(None);

    pub(crate) fn record(p: &Pointer<'_>) {
        let tool = match p.tool_type() {
            ToolType::Stylus => "stylus",
            ToolType::Eraser => "eraser",
            ToolType::Finger => "finger",
            _ => "other",
        };
        if let Ok(mut latest) = LATEST.lock() {
            *latest = Some(Sample { tool, pressure: p.pressure(), tilt: p.axis_value(Axis::Tilt) });
        }
    }

    pub fn latest() -> Option<Sample> { LATEST.lock().ok().and_then(|s| *s) }
}
''')
PY
