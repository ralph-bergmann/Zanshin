// SPDX-License-Identifier: MIT

//! A panic caught inside an FFI call reaches the log file with its location and message.
//!
//! One `#[test]`, run in its own process (`test_helpers::own_process!`): it points
//! `ZANSHIN_LOG_DIR` at a temp dir before the process-wide tracing is initialised.

use std::{env, fs};

use zanshin_ffi::envelope::{catch, FfiErrorObj};
use zanshin_ffi::tracing_init::init_tracing;

#[test]
fn a_caught_panic_is_logged_with_its_location_and_message() {
    test_helpers::own_process!("a_caught_panic_is_logged_with_its_location_and_message");
    let dir = tempfile::tempdir().unwrap();
    // SAFETY: single-threaded — this test runs alone in its own process (`own_process!`).
    unsafe { env::set_var("ZANSHIN_LOG_DIR", dir.path()) };
    init_tracing();

    let line = line!() + 1;
    let _ = catch(|| -> Result<Vec<u8>, FfiErrorObj> { panic!("panic-log-marker") });

    let logged: String = fs::read_dir(dir.path())
        .unwrap()
        .map(|entry| fs::read_to_string(entry.unwrap().path()).unwrap())
        .collect();
    let location = format!("panic_log_ffi.rs:{line}");
    assert!(
        logged
            .lines()
            .any(|l| l.contains("ERROR") && l.contains("panic-log-marker") && l.contains(&location)),
        "the log file holds the panic's location {location} and message: {logged:?}"
    );
}
