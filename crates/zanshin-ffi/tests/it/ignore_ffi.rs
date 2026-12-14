// SPDX-License-Identifier: MIT

//! The wire of `zanshin_ignore_options`, `zanshin_ignore_matches` and `zanshin_ignore`: the
//! readers, the payloads, the guards and the reports. What jj does with the rules is tested in
//! `crates/zanshin-jj/tests/it/ignore.rs`.

use std::fs;
use std::path::Path;

use flatbuffers::FlatBufferBuilder;
use zanshin_ffi::fbs::{self, IgnoreChoice, IgnorePlace, RequestKind};
use zanshin_ffi::ignore::{zanshin_ignore, zanshin_ignore_matches, zanshin_ignore_options};
use zanshin_ffi::snapshot::zanshin_snapshot;
use zanshin_ffi::{FFI_INVALID_ARGUMENT, FFI_INVALID_HANDLE, FFI_NULL_POINTER, JJ_INVALID_INPUT, JJ_PATH_NOT_IGNORED};
use zanshin_jj::Repo;

use crate::file_ops_ffi::{call, close_handle, head_op, open_handle, parse_envelope, read_and_free, untrack_fixture};

fn options_request(kind: RequestKind, path: Option<&str>, folder: bool) -> Vec<u8> {
    let mut b = FlatBufferBuilder::new();
    let path = path.map(|path| b.create_string(path));
    let req = fbs::IgnoreOptionsRequest::create(&mut b, &fbs::IgnoreOptionsRequestArgs { kind, path, folder });
    b.finish(req, None);
    b.finished_data().to_vec()
}

fn matches_request(kind: RequestKind, path: &str, place: IgnorePlace, rule: Option<&str>) -> Vec<u8> {
    let mut b = FlatBufferBuilder::new();
    let path = Some(b.create_string(path));
    let rule = rule.map(|rule| b.create_string(rule));
    let args = fbs::IgnoreMatchesRequestArgs {
        kind,
        path,
        place,
        rule,
    };
    let req = fbs::IgnoreMatchesRequest::create(&mut b, &args);
    b.finish(req, None);
    b.finished_data().to_vec()
}

fn ignore_request(kind: RequestKind, path: &str, place: IgnorePlace, rule: &str, untrack: Option<&[&str]>) -> Vec<u8> {
    let mut b = FlatBufferBuilder::new();
    let path = Some(b.create_string(path));
    let rule = Some(b.create_string(rule));
    let untrack = untrack.map(|paths| {
        let paths: Vec<_> = paths.iter().map(|path| b.create_string(path)).collect();
        b.create_vector(&paths)
    });
    let args = fbs::IgnoreRequestArgs {
        kind,
        path,
        place,
        rule,
        untrack,
    };
    let req = fbs::IgnoreRequest::create(&mut b, &args);
    b.finish(req, None);
    b.finished_data().to_vec()
}

fn error_of(bytes: &[u8]) -> (String, String) {
    let envelope = parse_envelope(bytes);
    let error = envelope.error().expect("an error");
    (
        error.code().unwrap_or_default().to_owned(),
        error.context().unwrap_or_default().to_owned(),
    )
}

#[test]
fn the_options_cross_with_every_place_and_choice() {
    let root = untrack_fixture();
    let handle = open_handle(&root);

    let bytes = call(
        zanshin_ignore_options,
        handle,
        &options_request(RequestKind::IgnoreOptions, Some("sub/out.min.log"), false),
    );
    let envelope = parse_envelope(&bytes);

    let options = envelope.data_as_ignore_options().expect("IgnoreOptions payload");
    let targets: Vec<_> = options
        .targets()
        .expect("targets")
        .iter()
        .map(|t| (t.place(), t.path()))
        .collect();
    assert_eq!(
        targets[..3],
        [
            (IgnorePlace::Project, Some(".gitignore")),
            (IgnorePlace::Folder, Some("sub/.gitignore")),
            (IgnorePlace::InfoExclude, Some(".jj/repo/store/git/info/exclude")),
        ]
    );
    assert_eq!(targets[3].0, IgnorePlace::Global);
    let rules: Vec<_> = options
        .rules()
        .expect("rules")
        .iter()
        .filter(|r| r.place() == IgnorePlace::InfoExclude)
        .map(|r| (r.choice(), r.rule()))
        .collect();
    assert_eq!(
        rules,
        [
            (IgnoreChoice::File, Some("/sub/out.min.log")),
            (IgnoreChoice::Name, Some("out.min.log")),
            (IgnoreChoice::Extension, Some("*.log")),
            (IgnoreChoice::DoubleExtension, Some("*.min.log")),
            (IgnoreChoice::ExtensionHere, Some("/sub/*.log")),
            (IgnoreChoice::Folder, Some("/sub/")),
        ]
    );

    let bytes = call(
        zanshin_ignore_options,
        handle,
        &options_request(RequestKind::IgnoreOptions, Some("sub"), true),
    );
    let envelope = parse_envelope(&bytes);
    let rules = envelope
        .data_as_ignore_options()
        .expect("payload")
        .rules()
        .expect("rules");
    assert!(
        rules.iter().all(|r| r.choice() == IgnoreChoice::Folder),
        "`folder` crosses"
    );
    close_handle(handle);
}

/// `@` of the fixture has `c.log` and `d.txt`; a new change on top makes them committed.
fn with_a_new_file(root: &Path) {
    let mut repo = Repo::open(root).expect("open");
    repo.new_change(&[zanshin_jj::ChangeId("@".to_owned())], &[], &[])
        .expect("new");
    fs::write(root.join("new.txt"), "x").expect("write");
    repo.snapshot().expect("snapshot");
}

#[test]
fn the_matches_cross_and_the_reads_take_no_snapshot() {
    let root = untrack_fixture();
    with_a_new_file(&root);
    let handle = open_handle(&root);
    fs::write(root.join("unrecorded.txt"), "x").expect("write");

    let matches = call(
        zanshin_ignore_matches,
        handle,
        &matches_request(
            RequestKind::IgnoreMatches,
            "new.txt",
            IgnorePlace::Global,
            Some("*.txt"),
        ),
    );
    let options = call(
        zanshin_ignore_options,
        handle,
        &options_request(RequestKind::IgnoreOptions, Some("new.txt"), false),
    );

    let envelope = parse_envelope(&matches);
    let files: Vec<_> = envelope
        .data_as_ignore_matches()
        .expect("IgnoreMatches payload")
        .files()
        .expect("files")
        .iter()
        .map(|f| (f.path(), f.committed()))
        .collect();
    assert_eq!(files, [(Some("d.txt"), true), (Some("new.txt"), false)]);
    for bytes in [&matches, &options] {
        let envelope = parse_envelope(bytes);
        assert!(envelope.precondition().is_none() && envelope.warnings().is_none());
    }
    // SAFETY: the handle is live; the token is fresh.
    let snapshot = unsafe { read_and_free(zanshin_snapshot(handle)) };
    let envelope = parse_envelope(&snapshot);
    assert!(
        envelope.precondition().expect("report").was_snapshot_taken(),
        "unrecorded.txt was still unrecorded"
    );
    close_handle(handle);
}

#[test]
fn ignore_returns_the_untrack_result_and_the_report_of_its_snapshot() {
    let root = untrack_fixture();
    let handle = open_handle(&root);

    let bytes = call(
        zanshin_ignore,
        handle,
        &ignore_request(
            RequestKind::Ignore,
            "d.txt",
            IgnorePlace::Project,
            "/d.txt",
            Some(&["d.txt", "nope"]),
        ),
    );
    let envelope = parse_envelope(&bytes);

    assert!(
        envelope.ok(),
        "{:?}",
        envelope.error().and_then(|error| error.context())
    );
    assert!(envelope.precondition().expect("report").was_snapshot_taken());
    let result = envelope.data_as_untrack_result().expect("UntrackResult payload");
    assert!(result.mutation().expect("mutation").committed());
    let unmatched: Vec<_> = result.unmatched_paths().expect("unmatched").iter().collect();
    assert_eq!(unmatched, ["nope"]);
    assert_eq!(head_op(handle).1, "untrack paths");
    assert_eq!(
        fs::read_to_string(root.join(".gitignore")).expect("read"),
        "*.log\n/d.txt\n"
    );

    let bytes = call(
        zanshin_ignore,
        handle,
        &ignore_request(RequestKind::Ignore, "x/y", IgnorePlace::Folder, "y", None),
    );
    let envelope = parse_envelope(&bytes);
    let result = envelope.data_as_untrack_result().expect("UntrackResult payload");
    assert!(
        !result.mutation().expect("mutation").committed(),
        "an absent `untrack` only writes the rule"
    );
    assert_eq!(fs::read_to_string(root.join("x/.gitignore")).expect("read"), "y\n");
    close_handle(handle);
}

#[test]
fn a_refused_ignore_has_jjs_paths_and_hint_and_restores_the_file() {
    let root = untrack_fixture();
    let handle = open_handle(&root);

    let bytes = call(
        zanshin_ignore,
        handle,
        &ignore_request(
            RequestKind::Ignore,
            "c.log",
            IgnorePlace::Project,
            "/c.log",
            Some(&["d.txt"]),
        ),
    );

    assert_eq!(error_of(&bytes), (JJ_PATH_NOT_IGNORED.to_owned(), "d.txt".to_owned()));
    let envelope = parse_envelope(&bytes);
    let hints: Vec<_> = envelope
        .error()
        .and_then(|error| error.hints())
        .expect("hints")
        .iter()
        .collect();
    assert_eq!(
        hints,
        ["Files that are not ignored will be added back by the next command.\nMake sure they're ignored, then try again."]
    );
    assert_eq!(fs::read_to_string(root.join(".gitignore")).expect("read"), "*.log\n");
    close_handle(handle);
}

#[test]
fn absent_strings_are_jjs_refusal_and_bad_buffers_are_ours() {
    let root = untrack_fixture();
    let handle = open_handle(&root);
    let invalid_input = JJ_INVALID_INPUT.to_owned();

    let bytes = call(
        zanshin_ignore_options,
        handle,
        &options_request(RequestKind::IgnoreOptions, None, false),
    );
    assert_eq!(error_of(&bytes).0, invalid_input);
    let bytes = call(
        zanshin_ignore_matches,
        handle,
        &matches_request(RequestKind::IgnoreMatches, "a", IgnorePlace::Project, None),
    );
    assert_eq!(error_of(&bytes).0, invalid_input);
    let bytes = call(
        zanshin_ignore,
        handle,
        &ignore_request(RequestKind::Ignore, "a", IgnorePlace::Project, " ", None),
    );
    assert_eq!(error_of(&bytes).0, invalid_input);

    let unknown = IgnorePlace(9);
    for (wrapper, request) in [
        (
            zanshin_ignore_matches as crate::file_ops_ffi::BufWrapper,
            matches_request(RequestKind::IgnoreMatches, "a", unknown, Some("a")),
        ),
        (
            zanshin_ignore,
            ignore_request(RequestKind::Ignore, "a", unknown, "a", None),
        ),
    ] {
        assert_eq!(
            error_of(&call(wrapper, handle, &request)),
            (FFI_INVALID_ARGUMENT.to_owned(), "unknown ignore place: 9".to_owned())
        );
    }

    let wrong_kind = RequestKind::FileUntrack;
    for (wrapper, good, wrong) in [
        (
            zanshin_ignore_options as crate::file_ops_ffi::BufWrapper,
            options_request(RequestKind::IgnoreOptions, Some("a"), false),
            options_request(wrong_kind, Some("a"), false),
        ),
        (
            zanshin_ignore_matches,
            matches_request(RequestKind::IgnoreMatches, "a", IgnorePlace::Project, Some("a")),
            matches_request(wrong_kind, "a", IgnorePlace::Project, Some("a")),
        ),
        (
            zanshin_ignore,
            ignore_request(RequestKind::Ignore, "a", IgnorePlace::Project, "a", None),
            ignore_request(wrong_kind, "a", IgnorePlace::Project, "a", None),
        ),
    ] {
        assert_eq!(error_of(&call(wrapper, 0, &good)).0, FFI_INVALID_HANDLE);
        assert_eq!(error_of(&call(wrapper, handle, &wrong)).0, FFI_INVALID_ARGUMENT);
        assert_eq!(error_of(&call(wrapper, handle, &[0xff; 8])).0, FFI_INVALID_ARGUMENT);
        // SAFETY: a null `data` is the documented null-pointer case; the token is fresh.
        let bytes = unsafe { read_and_free(wrapper(handle, std::ptr::null(), 0)) };
        assert_eq!(error_of(&bytes).0, FFI_NULL_POINTER);
    }
    assert_eq!(fs::read_to_string(root.join(".gitignore")).expect("read"), "*.log\n");
    close_handle(handle);
}
