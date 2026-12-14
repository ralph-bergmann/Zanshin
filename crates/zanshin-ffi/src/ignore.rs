// SPDX-License-Identifier: MIT

//! `zanshin_ignore_options`, `zanshin_ignore_matches` and `zanshin_ignore` — the ways to ignore a
//! file, what one rule matches, and writing that rule.
//!
//! The arguments cross as request BUFFERS (ADR-0001), with the same reader discipline as
//! `file_ops.rs`. The two reads run no pre-verb snapshot, so their envelopes carry no
//! `precondition`.

use flatbuffers::{FlatBufferBuilder, VerifierOptions};
use tracing::debug;
use zanshin_jj::{IgnoreChoice, IgnoreError, IgnoreMatch, IgnoreOptions, IgnorePlace};

use crate::envelope::{
    catch, expect_request_kind, finish_envelope, invalid_request, precondition_envelope, reject_null_request,
    session_from_handle, CallReport, FfiErrorObj, FFI_INVALID_ARGUMENT,
};
use crate::fbs;
use crate::ffi_strings::{vec_into_token, ZanshinBuf};
use crate::file_ops::untrack_result_to_envelope;
use crate::repo::map_mutate_err;

/// The error of a refused [`zanshin_jj::Repo::ignore`]: the one of the verb, and why the rule is
/// still in the file as a hint.
fn map_ignore_err(e: IgnoreError) -> FfiErrorObj {
    let mut error = map_mutate_err(e.error);
    error.hints.extend(e.rule_kept);
    error
}

// ── Request-buffer readers ───────────────────────────────────────────────────
//
// An ABSENT string becomes an EMPTY one, which the jj layer refuses with its one message.

fn read_place(place: fbs::IgnorePlace) -> Result<IgnorePlace, FfiErrorObj> {
    match place {
        fbs::IgnorePlace::Project => Ok(IgnorePlace::Project),
        fbs::IgnorePlace::Folder => Ok(IgnorePlace::Folder),
        fbs::IgnorePlace::InfoExclude => Ok(IgnorePlace::InfoExclude),
        fbs::IgnorePlace::Global => Ok(IgnorePlace::Global),
        unknown => Err(FfiErrorObj {
            report: None,
            hints: Vec::new(),
            code: FFI_INVALID_ARGUMENT.to_owned(),
            context: Some(format!("unknown ignore place: {}", unknown.0)),
        }),
    }
}

/// Parse an `IgnoreOptionsRequest` buffer into its `(path, folder)`.
///
/// # Errors
/// - `ffi.null_pointer` — `data` is a null pointer.
/// - `ffi.invalid_argument` — `data` does not verify as an `IgnoreOptionsRequest` buffer, or its
///   `kind` is not `IgnoreOptions`.
fn read_options_request(data: *const u8, len: usize) -> Result<(String, bool), FfiErrorObj> {
    reject_null_request(data)?;
    // SAFETY: caller-owned, borrowed for this call only.
    let bytes = unsafe { std::slice::from_raw_parts(data, len) };
    let req = flatbuffers::root_with_opts::<fbs::IgnoreOptionsRequest>(&VerifierOptions::default(), bytes)
        .map_err(|e| invalid_request(&e))?;
    expect_request_kind(req.kind(), fbs::RequestKind::IgnoreOptions)?;
    Ok((req.path().unwrap_or_default().to_owned(), req.folder()))
}

/// Parse an `IgnoreMatchesRequest` buffer into its `(path, place, rule)`.
///
/// # Errors
/// - `ffi.null_pointer` — `data` is a null pointer.
/// - `ffi.invalid_argument` — `data` does not verify as an `IgnoreMatchesRequest` buffer, its
///   `kind` is not `IgnoreMatches`, or its `place` is unknown.
fn read_matches_request(data: *const u8, len: usize) -> Result<(String, IgnorePlace, String), FfiErrorObj> {
    reject_null_request(data)?;
    // SAFETY: caller-owned, borrowed for this call only.
    let bytes = unsafe { std::slice::from_raw_parts(data, len) };
    let req = flatbuffers::root_with_opts::<fbs::IgnoreMatchesRequest>(&VerifierOptions::default(), bytes)
        .map_err(|e| invalid_request(&e))?;
    expect_request_kind(req.kind(), fbs::RequestKind::IgnoreMatches)?;
    Ok((
        req.path().unwrap_or_default().to_owned(),
        read_place(req.place())?,
        req.rule().unwrap_or_default().to_owned(),
    ))
}

/// Owned Rust form of an `IgnoreRequest` buffer.
struct IgnoreRequestOwned {
    path: String,
    place: IgnorePlace,
    rule: String,
    untrack: Vec<String>,
}

/// Parse an `IgnoreRequest` buffer into an owned [`IgnoreRequestOwned`].
///
/// # Errors
/// - `ffi.null_pointer` — `data` is a null pointer.
/// - `ffi.invalid_argument` — `data` does not verify as an `IgnoreRequest` buffer, its `kind` is
///   not `Ignore`, or its `place` is unknown.
fn read_ignore_request(data: *const u8, len: usize) -> Result<IgnoreRequestOwned, FfiErrorObj> {
    reject_null_request(data)?;
    // SAFETY: caller-owned, borrowed for this call only.
    let bytes = unsafe { std::slice::from_raw_parts(data, len) };
    let req = flatbuffers::root_with_opts::<fbs::IgnoreRequest>(&VerifierOptions::default(), bytes)
        .map_err(|e| invalid_request(&e))?;
    expect_request_kind(req.kind(), fbs::RequestKind::Ignore)?;
    Ok(IgnoreRequestOwned {
        path: req.path().unwrap_or_default().to_owned(),
        place: read_place(req.place())?,
        rule: req.rule().unwrap_or_default().to_owned(),
        untrack: req.untrack().into_iter().flatten().map(ToOwned::to_owned).collect(),
    })
}

// ── Payload builders ─────────────────────────────────────────────────────────

fn wire_place(place: IgnorePlace) -> fbs::IgnorePlace {
    match place {
        IgnorePlace::Project => fbs::IgnorePlace::Project,
        IgnorePlace::Folder => fbs::IgnorePlace::Folder,
        IgnorePlace::InfoExclude => fbs::IgnorePlace::InfoExclude,
        IgnorePlace::Global => fbs::IgnorePlace::Global,
    }
}

fn wire_choice(choice: IgnoreChoice) -> fbs::IgnoreChoice {
    match choice {
        IgnoreChoice::File => fbs::IgnoreChoice::File,
        IgnoreChoice::Name => fbs::IgnoreChoice::Name,
        IgnoreChoice::Extension => fbs::IgnoreChoice::Extension,
        IgnoreChoice::ExtensionHere => fbs::IgnoreChoice::ExtensionHere,
        IgnoreChoice::Folder => fbs::IgnoreChoice::Folder,
        IgnoreChoice::DoubleExtension => fbs::IgnoreChoice::DoubleExtension,
    }
}

/// Serialise [`IgnoreOptions`] into a finished `Envelope<IgnoreOptions>` buffer.
fn options_to_envelope(options: &IgnoreOptions) -> Vec<u8> {
    let mut b = FlatBufferBuilder::with_capacity(1024);
    let targets: Vec<_> = options
        .targets
        .iter()
        .map(|target| {
            let args = fbs::IgnoreTargetArgs {
                place: wire_place(target.place),
                path: Some(b.create_string(&target.path)),
            };
            fbs::IgnoreTarget::create(&mut b, &args)
        })
        .collect();
    let rules: Vec<_> = options
        .rules
        .iter()
        .map(|rule| {
            let args = fbs::IgnoreRuleArgs {
                choice: wire_choice(rule.choice),
                place: wire_place(rule.place),
                rule: Some(b.create_string(&rule.rule)),
            };
            fbs::IgnoreRule::create(&mut b, &args)
        })
        .collect();
    let args = fbs::IgnoreOptionsArgs {
        targets: Some(b.create_vector(&targets)),
        rules: Some(b.create_vector(&rules)),
    };
    let table = fbs::IgnoreOptions::create(&mut b, &args);
    finish_envelope(
        b,
        fbs::Payload::IgnoreOptions,
        Some(table.as_union_value()),
        &CallReport::default(),
    )
}

/// Serialise `&[IgnoreMatch]` into a finished `Envelope<IgnoreMatches>` buffer.
fn matches_to_envelope(files: &[IgnoreMatch]) -> Vec<u8> {
    let mut b = FlatBufferBuilder::with_capacity(256 + files.len() * 64);
    let files: Vec<_> = files
        .iter()
        .map(|file| {
            let args = fbs::IgnoreMatchArgs {
                path: Some(b.create_string(&file.path)),
                committed: file.committed,
            };
            fbs::IgnoreMatch::create(&mut b, &args)
        })
        .collect();
    let args = fbs::IgnoreMatchesArgs {
        files: Some(b.create_vector(&files)),
    };
    let table = fbs::IgnoreMatches::create(&mut b, &args);
    finish_envelope(
        b,
        fbs::Payload::IgnoreMatches,
        Some(table.as_union_value()),
        &CallReport::default(),
    )
}

// ── extern "C" wrappers ──────────────────────────────────────────────────────

/// Return the ways to ignore one path of the repo referenced by `handle`: the ignore files a rule
/// can go to, and the rule of every choice that fits each of them.
///
/// The arguments cross as an `IgnoreOptionsRequest` `FlatBuffers` request buffer. The read takes no
/// snapshot and writes nothing; its envelope carries no `precondition`. Returns a `FlatBuffers`
/// `Envelope` carrying an `IgnoreOptions` payload on success.
///
/// # Errors
/// - `ffi.invalid_handle` — `handle` is `0` (null) or the borrow yields `None`.
/// - `ffi.null_pointer` — `data` is a null pointer.
/// - `ffi.invalid_argument` — `data` does not verify as an `IgnoreOptionsRequest` buffer, or its
///   `kind` is not `IgnoreOptions`, i.e. the buffer was built for a different wrapper.
/// - `jj.invalid_input` — `path` is empty or absent, names the workspace root or escapes the
///   workspace.
/// - `jj.jj_lib_error` — the git repository could not be opened; detail in `context`.
///
/// # Safety
/// Same handle contract as `zanshin_file_track`.
/// `data` must be null or point to `len` bytes of a caller-owned buffer built and owned/freed by
/// Dart (`fbs.IgnoreOptionsRequestObjectBuilder(...).toBytes()`); Rust only borrows it for the
/// duration of the call.
/// The returned token must be freed exactly once via `zanshin_buffer_free_token`.
#[no_mangle]
pub unsafe extern "C" fn zanshin_ignore_options(handle: u64, data: *const u8, len: usize) -> *mut ZanshinBuf {
    debug!(fn_name = "zanshin_ignore_options", handle);
    let buf = catch(|| {
        let (path, folder) = read_options_request(data, len)?;
        // SAFETY: see `session_from_handle`.
        let session = unsafe { session_from_handle(handle) }?;
        let options = session.repo.ignore_options(&path, folder).map_err(map_mutate_err)?;
        Ok(options_to_envelope(&options))
    });
    vec_into_token(buf)
}

/// Return the files tracked in `@` that one ignore rule alone matches, in the repo referenced by
/// `handle`, when the rule stands in the ignore file of `place`.
///
/// The arguments cross as an `IgnoreMatchesRequest` `FlatBuffers` request buffer. jj's own ignore
/// reader decides. Unchanged files are among the matches; `committed` says that a parent of `@`
/// has the file. The read takes no snapshot and writes nothing; its envelope carries no
/// `precondition`. Returns a `FlatBuffers` `Envelope` carrying an `IgnoreMatches` payload on
/// success.
///
/// # Errors
/// - `ffi.invalid_handle` — `handle` is `0` (null) or the borrow yields `None`.
/// - `ffi.null_pointer` — `data` is a null pointer.
/// - `ffi.invalid_argument` — `data` does not verify as an `IgnoreMatchesRequest` buffer, its
///   `place` is unknown, or its `kind` is not `IgnoreMatches`, i.e. the buffer was built for a
///   different wrapper.
/// - `jj.invalid_input` — `path` as for `zanshin_ignore_options`, `rule` is blank or not one line,
///   or the project has no ignore file at `place`.
/// - `jj.no_working_copy` — the workspace has no `@` in the head view; no `context`.
/// - `jj.jj_lib_error` — the git repository, the head or a tree could not be read; detail in
///   `context`.
///
/// # Safety
/// Same handle contract as `zanshin_file_track`.
/// `data` must be null or point to `len` bytes of a caller-owned buffer built and owned/freed by
/// Dart (`fbs.IgnoreMatchesRequestObjectBuilder(...).toBytes()`); Rust only borrows it for the
/// duration of the call.
/// The returned token must be freed exactly once via `zanshin_buffer_free_token`.
#[no_mangle]
pub unsafe extern "C" fn zanshin_ignore_matches(handle: u64, data: *const u8, len: usize) -> *mut ZanshinBuf {
    debug!(fn_name = "zanshin_ignore_matches", handle);
    let buf = catch(|| {
        let (path, place, rule) = read_matches_request(data, len)?;
        // SAFETY: see `session_from_handle`.
        let session = unsafe { session_from_handle(handle) }?;
        let files = session
            .repo
            .ignore_matches(&path, place, &rule)
            .map_err(map_mutate_err)?;
        Ok(matches_to_envelope(&files))
    });
    vec_into_token(buf)
}

/// Add one rule to the ignore file of `place` and stop tracking the paths in `untrack`, in the repo
/// referenced by `handle` — editing the file and `jj file untrack <paths>` in one call.
///
/// The arguments cross as an `IgnoreRequest` `FlatBuffers` request buffer. The rule is written
/// first, then the untrack runs as `zanshin_file_untrack` does; its pre-verb snapshot records a
/// changed `.gitignore`, so undoing the untrack keeps the rule. A line the file already has is not
/// written again. With an empty `untrack` the call only writes the rule and takes the pre-verb
/// snapshot; `MutationResult.committed` is then false.
///
/// On an error the ignore file is as it was before the call, and what the call created is gone. When
/// the rule may still stand there (another program changed the file in the meantime, or it could not
/// be restored), the last entry of `hints` says so. After a refused untrack `@` can hold the rule
/// until the next snapshot.
///
/// Returns a `FlatBuffers` `Envelope` carrying an `UntrackResult` payload on success.
///
/// # Errors
/// - `ffi.invalid_handle` — `handle` is `0` (null) or the borrow yields `None`.
/// - `ffi.null_pointer` — `data` is a null pointer.
/// - `ffi.invalid_argument` — `data` does not verify as an `IgnoreRequest` buffer, its `place` is
///   unknown, or its `kind` is not `Ignore`, i.e. the buffer was built for a different wrapper.
/// - `jj.invalid_input` — `path`, `rule` and `place` as for `zanshin_ignore_matches`, an entry of
///   `untrack` is the empty string or escapes the workspace, the ignore file is not checked out
///   because of the sparse patterns, it could not be read or written, or `untrack` is empty and the
///   file is a `.gitignore` that is a symbolic link, which jj does not read (the file and the cause
///   in `context`).
/// - `jj.config_error` — as for `zanshin_file_untrack`.
/// - `jj.no_working_copy` — the workspace has no `@` in the head view; no `context`.
/// - `jj.stale_working_copy` — the pre-verb snapshot found the working copy stale.
/// - `jj.concurrent_working_copy` — as for `zanshin_file_untrack`; no `context`.
/// - `jj.path_not_ignored` — the rule does not ignore every path in `untrack` (another rule takes
///   it back, or jj does not read the file because it is a link); every offending path in
///   `context`, joined by `\n`.
/// - `jj.jj_lib_error` — an underlying jj-lib failure; detail in `context`.
///
/// # Safety
/// Same handle contract as `zanshin_file_track`.
/// `data` must be null or point to `len` bytes of a caller-owned buffer built and owned/freed by
/// Dart (`fbs.IgnoreRequestObjectBuilder(...).toBytes()`); Rust only borrows it for the duration of
/// the call.
/// The returned token must be freed exactly once via `zanshin_buffer_free_token`.
#[no_mangle]
pub unsafe extern "C" fn zanshin_ignore(handle: u64, data: *const u8, len: usize) -> *mut ZanshinBuf {
    debug!(fn_name = "zanshin_ignore", handle);
    let buf = catch(|| {
        let req = read_ignore_request(data, len)?;
        // SAFETY: see `session_from_handle`.
        let session = unsafe { session_from_handle(handle) }?;
        let result = session.repo.ignore(&req.path, req.place, &req.rule, &req.untrack);
        precondition_envelope(&mut session.repo, result, map_ignore_err, untrack_result_to_envelope)
    });
    vec_into_token(buf)
}

#[cfg(test)]
mod tests {
    use zanshin_jj::{IgnoreError, MutateError};

    use super::map_ignore_err;

    /// Through the wrapper only another process could change the file between the write and the
    /// refusal.
    #[test]
    fn a_rule_that_stays_is_the_last_hint() {
        let error = map_ignore_err(IgnoreError {
            error: MutateError::InvalidInput {
                reason: "no".to_owned(),
                hints: vec!["first".to_owned()],
            },
            rule_kept: Some("The rule stays.".to_owned()),
        });
        assert_eq!(error.hints, ["first", "The rule stays."]);
        assert_eq!(error.context.as_deref(), Some("no"));
    }
}
