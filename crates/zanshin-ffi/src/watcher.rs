// SPDX-License-Identifier: MIT

//! Filesystem-watch subsystem for Zanshin.
//!
//! Watches two jj-internal paths that signal repository mutations:
//! - `.jj/repo/op_heads/heads/` — every committed jj operation writes here.
//! - `.jj/working_copy/checkout` — updated on every working-copy change.
//!
//! Call [`Watcher::new`] to arm; take [`WatcherEvent`]s from the returned
//! [`PendingEvents`]. Drop the [`Watcher`] or call [`Watcher::stop`] to disarm.

use std::ffi::OsStr;
use std::os::unix::ffi::OsStrExt;
use std::path::{Path, PathBuf};
use std::sync::mpsc::RecvTimeoutError;
use std::sync::{Arc, Condvar, Mutex, MutexGuard, PoisonError};
use std::time::Duration;

use notify_debouncer_full::notify::{RecommendedWatcher, RecursiveMode};
use notify_debouncer_full::{new_debouncer, DebounceEventResult, Debouncer, RecommendedCache};
use thiserror::Error;

/// Events delivered to the consumer of a [`Watcher`].
#[allow(clippy::module_name_repetitions)]
// WHY: `WatcherEvent` lives in module `watcher`; the prefix aids clarity at
// call sites outside this module where the module name is not in scope.
#[derive(Debug)]
pub enum WatcherEvent {
    /// One or more op heads were written under `.jj/repo/op_heads/heads/`; a removed head alone
    /// reports none, because jj writes the new head before it removes the old one.
    OpHeadsChanged {
        /// The op-head paths written or otherwise changed; never a removed one.
        paths: Vec<PathBuf>,
    },
    /// The working-copy checkout file changed.
    WorkingCopyHeartbeat {
        /// Paths that changed.
        paths: Vec<PathBuf>,
    },
    /// The filesystem-watch subsystem encountered an error.
    WatchError {
        /// Human-readable error description.
        message: String,
    },
}

/// Errors returned by [`Watcher::new`].
#[allow(clippy::module_name_repetitions)]
// WHY: `WatcherError` lives in module `watcher`; the prefix aids clarity at
// call sites outside this module where the module name is not in scope.
#[derive(Debug, Error)]
pub enum WatcherError {
    /// An I/O error (e.g. path canonicalization or a missing watched directory).
    #[error("I/O error: {0}")]
    Io(#[from] std::io::Error),
    /// The underlying notify watcher failed to initialize or arm.
    #[error("notify error: {0}")]
    Notify(#[from] notify_debouncer_full::notify::Error),
}

// Distinguishes which watch triggered an event.
enum WatchKind {
    OpHeads,
    Heartbeat,
}

/// Active filesystem watcher for a jj repository.
///
/// Created via [`Watcher::new`]. Call [`Watcher::stop`] or drop to disarm.
pub struct Watcher {
    // WHY: the Debouncer owns the background thread and the handler closure
    // (which holds the `Publisher`). Dropping it stops both OS watches and
    // closes the `PendingEvents`.
    debouncer: Debouncer<RecommendedWatcher, RecommendedCache>,
}

/// The events a [`Watcher`] has seen and its consumer has not taken yet: at most one per kind.
///
/// A kind that fires again before the consumer takes it replaces its pending event — the
/// op-heads change and the heartbeat keep the latest batch's paths, the error its latest
/// message — so a busy consumer loses no kind and the watcher thread never blocks.
#[derive(Debug, Default)]
pub struct PendingEvents {
    slots: Mutex<Slots>,
    ready: Condvar,
}

#[derive(Debug, Default)]
struct Slots {
    op_heads: Option<Vec<PathBuf>>,
    heartbeat: Option<Vec<PathBuf>>,
    error: Option<String>,
    /// An op-heads change or heartbeat arrived after the pending error: the batch then hands the
    /// error out first, so its last event is the newest kind, as the consumer expects.
    error_first: bool,
    /// The watcher stopped: nothing new arrives.
    closed: bool,
}

impl Slots {
    fn is_empty(&self) -> bool {
        self.op_heads.is_none() && self.heartbeat.is_none() && self.error.is_none()
    }

    fn take(&mut self) -> Vec<WatcherEvent> {
        let op_heads = self.op_heads.take().map(|paths| WatcherEvent::OpHeadsChanged { paths });
        let heartbeat = self
            .heartbeat
            .take()
            .map(|paths| WatcherEvent::WorkingCopyHeartbeat { paths });
        let error = self.error.take().map(|message| WatcherEvent::WatchError { message });
        let events = if self.error_first {
            [error, op_heads, heartbeat]
        } else {
            [op_heads, heartbeat, error]
        };
        events.into_iter().flatten().collect()
    }
}

impl PendingEvents {
    fn slots(&self) -> MutexGuard<'_, Slots> {
        // WHY into_inner: the slots hold plain values, so a panic elsewhere cannot leave them
        // half-written, and the watcher thread must never panic.
        self.slots.lock().unwrap_or_else(PoisonError::into_inner)
    }

    fn update(&self, write: impl FnOnce(&mut Slots)) {
        write(&mut self.slots());
        self.ready.notify_all();
    }

    fn close(&self) {
        self.update(|slots| slots.closed = true);
    }

    /// Blocks until an event is pending, then takes every pending one (one per kind, op-heads
    /// before the heartbeat; the error first when one of them arrived after it, else last). `None`
    /// once the watcher stopped and nothing is left.
    pub fn recv(&self) -> Option<Vec<WatcherEvent>> {
        let mut slots = self
            .ready
            .wait_while(self.slots(), |slots| slots.is_empty() && !slots.closed)
            .unwrap_or_else(PoisonError::into_inner);
        (!slots.is_empty()).then(|| slots.take())
    }

    /// [`Self::recv`] that waits at most `timeout`.
    ///
    /// # Errors
    ///
    /// [`RecvTimeoutError::Timeout`] when nothing arrived in time,
    /// [`RecvTimeoutError::Disconnected`] once the watcher stopped and nothing is left.
    pub fn recv_timeout(&self, timeout: Duration) -> Result<Vec<WatcherEvent>, RecvTimeoutError> {
        let (mut slots, _) = self
            .ready
            .wait_timeout_while(self.slots(), timeout, |slots| slots.is_empty() && !slots.closed)
            .unwrap_or_else(PoisonError::into_inner);
        match (slots.is_empty(), slots.closed) {
            (false, _) => Ok(slots.take()),
            (true, true) => Err(RecvTimeoutError::Disconnected),
            (true, false) => Err(RecvTimeoutError::Timeout),
        }
    }
}

/// The watcher thread's side of [`PendingEvents`]; dropping it (the debouncer drops its handler)
/// closes them.
struct Publisher(Arc<PendingEvents>);

impl Drop for Publisher {
    fn drop(&mut self) {
        self.0.close();
    }
}

fn classify(path: &Path, op_heads_dir: &Path, checkout_path: &Path) -> Option<WatchKind> {
    if path.starts_with(op_heads_dir) {
        Some(WatchKind::OpHeads)
    } else if path == checkout_path {
        Some(WatchKind::Heartbeat)
    } else {
        None
    }
}

/// Resolve the jj repo directory, following the `.jj/repo` indirection.
///
/// In the default workspace `.jj/repo` is a directory. In a *secondary* workspace
/// it is a FILE whose bytes are the primary repo dir's path, relative to `.jj/`
/// (jj-lib 0.42.0 `workspace.rs` `DefaultWorkspaceLoader`); the authoritative
/// `op_heads` live under the resolved primary repo dir, not under the secondary
/// workspace's own `.jj/`. Mirrors jj-lib: read the file, `jj_dir.join(..)`,
/// canonicalize.
fn resolve_repo_dir(jj_dir: &Path) -> Result<PathBuf, WatcherError> {
    let repo_link = jj_dir.join("repo");
    if repo_link.is_file() {
        let buf = std::fs::read(&repo_link)?;
        let rel = Path::new(OsStr::from_bytes(&buf));
        Ok(jj_dir.join(rel).canonicalize()?)
    } else {
        Ok(repo_link)
    }
}

// Route a debounced result to the pending events. Extracted from the handler closure so
// the Err-arm (WatchError emission) is unit-testable without driving the OS
// watcher. Runs on the debouncer's background thread → must never panic or block.
//
// A removed op head is no op-heads change: jj's `update_op_heads` writes the new head before it
// removes the old one, so the write already reported the operation. Under load the removal lands
// in a later debounce batch and would report the same operation twice. A heartbeat's removal still
// counts, because jj rewrites `checkout` by rename.
fn handle(result: DebounceEventResult, op_heads_dir: &Path, checkout_path: &Path, pending: &PendingEvents) {
    match result {
        Ok(events) => {
            let mut op_paths: Vec<PathBuf> = Vec::new();
            let mut heartbeat_paths: Vec<PathBuf> = Vec::new();
            for event in events {
                let removal = event.kind.is_remove();
                for path in &event.paths {
                    match classify(path, op_heads_dir, checkout_path) {
                        Some(WatchKind::OpHeads) if removal => {}
                        Some(WatchKind::OpHeads) => op_paths.push(path.clone()),
                        Some(WatchKind::Heartbeat) => heartbeat_paths.push(path.clone()),
                        None => {}
                    }
                }
            }
            if op_paths.is_empty() && heartbeat_paths.is_empty() {
                return;
            }
            pending.update(|slots| {
                slots.error_first = slots.error.is_some();
                if !op_paths.is_empty() {
                    slots.op_heads = Some(op_paths);
                }
                if !heartbeat_paths.is_empty() {
                    slots.heartbeat = Some(heartbeat_paths);
                }
            });
        }
        Err(errors) => {
            let message = errors.iter().map(ToString::to_string).collect::<Vec<_>>().join("; ");
            pending.update(|slots| {
                slots.error = Some(message);
                slots.error_first = false;
            });
        }
    }
}

impl Watcher {
    /// Start watching the jj repository at `repo_path`.
    ///
    /// Returns `(watcher, pending)`. Keep `watcher` alive while you need
    /// events, then drop it or call [`Self::stop`].
    ///
    /// # Errors
    ///
    /// Returns [`WatcherError::Io`] if `repo_path` — or a required `.jj`
    /// sub-path (the resolved repo dir, `op_heads/heads`, or `working_copy`) —
    /// cannot be canonicalized, e.g. it does not exist. Returns
    /// [`WatcherError::Notify`] if the OS watch cannot be armed (e.g. the
    /// `checkout` file is absent, or an OS watch limit is reached).
    pub fn new(repo_path: &Path) -> Result<(Self, Arc<PendingEvents>), WatcherError> {
        // WHY: on macOS, callers may hold a /var/… path (tempfile, Finder) while
        // FSEvents delivers /private/var/… (the resolved canonical path). Canonicalize
        // repo_root — and, below, the actual watch targets — so the paths we classify
        // against match what the OS hands back in events, including any symlinked
        // component below repo_root inside `.jj`.
        let repo_root = repo_path.canonicalize()?;
        let jj_dir = repo_root.join(".jj");
        // WHY: follow the `.jj/repo` indirection so the op_heads watch points at the
        // real store in both default and secondary workspaces (see `resolve_repo_dir`).
        let repo_dir = resolve_repo_dir(&jj_dir)?;
        // The op_heads dir is a structural invariant of any initialized repo; a missing
        // one (corrupt/uninitialized) surfaces here as WatcherError::Io via canonicalize.
        let op_heads_dir = repo_dir.join("op_heads/heads").canonicalize()?;
        // WHY: jj-lib workspace.rs sets working_copy_state_path = <workspace_root>/.jj/working_copy
        // (per-workspace). The heartbeat file is therefore .jj/working_copy/checkout, NOT
        // .jj/repo/working_copy/checkout as written in the story spec / epics.md. Canonicalize
        // the dir (stable) rather than the file (atomically rewritten by jj).
        let checkout_path = jj_dir.join("working_copy").canonicalize()?.join("checkout");

        let pending = Arc::new(PendingEvents::default());

        let handler = {
            let op_heads_dir = op_heads_dir.clone();
            let checkout_path = checkout_path.clone();
            let publisher = Publisher(Arc::clone(&pending));
            move |result: DebounceEventResult| handle(result, &op_heads_dir, &checkout_path, &publisher.0)
        };

        let mut debouncer = new_debouncer(Duration::from_millis(50), None, handler)?;
        debouncer.watch(&op_heads_dir, RecursiveMode::NonRecursive)?;
        debouncer.watch(&checkout_path, RecursiveMode::NonRecursive)?;

        Ok((Self { debouncer }, pending))
    }

    /// Stop watching and close the [`PendingEvents`].
    ///
    /// Blocks until the debouncer background thread exits (at most one tick,
    /// ~12 ms). After this returns, the paired [`PendingEvents`] answer `None`
    /// once the events still pending are taken.
    pub fn stop(self) {
        // WHY: Debouncer::stop() joins the background thread (unlike plain drop,
        // which only signals it). Joining guarantees the handler's Publisher is
        // dropped before this function returns, so callers get a synchronous close.
        self.debouncer.stop();
    }
}

#[cfg(test)]
mod tests {
    use std::path::PathBuf;
    use std::sync::mpsc::RecvTimeoutError;
    use std::sync::Arc;
    use std::time::{Duration, Instant};

    use notify_debouncer_full::{notify, DebouncedEvent};

    use super::{classify, handle, PendingEvents, Publisher, WatchKind, WatcherEvent};

    #[test]
    fn classify_op_heads() {
        let op = PathBuf::from("/r/.jj/repo/op_heads/heads");
        let ck = PathBuf::from("/r/.jj/working_copy/checkout");
        let p = PathBuf::from("/r/.jj/repo/op_heads/heads/abc123");
        assert!(matches!(classify(&p, &op, &ck), Some(WatchKind::OpHeads)));
    }

    #[test]
    fn classify_heartbeat() {
        let op = PathBuf::from("/r/.jj/repo/op_heads/heads");
        let ck = PathBuf::from("/r/.jj/working_copy/checkout");
        assert!(matches!(classify(&ck, &op, &ck), Some(WatchKind::Heartbeat)));
    }

    #[test]
    fn classify_unrelated() {
        let op = PathBuf::from("/r/.jj/repo/op_heads/heads");
        let ck = PathBuf::from("/r/.jj/working_copy/checkout");
        let p = PathBuf::from("/r/.jj/repo/store/something");
        assert!(classify(&p, &op, &ck).is_none());
    }

    /// One debounced batch of events on `paths`.
    fn batch(paths: &[&PathBuf]) -> Vec<DebouncedEvent> {
        batch_of(notify::EventKind::Any, paths)
    }

    /// One debounced batch of one event of `kind` on `paths`.
    fn batch_of(kind: notify::EventKind, paths: &[&PathBuf]) -> Vec<DebouncedEvent> {
        let event = paths
            .iter()
            .fold(notify::Event::new(kind), |event, path| event.add_path((*path).clone()));
        vec![DebouncedEvent::new(event, Instant::now())]
    }

    #[test]
    fn a_removed_op_head_is_no_op_heads_change_but_a_created_one_is() {
        use notify::event::{CreateKind, RemoveKind};
        let pending = PendingEvents::default();
        let op = PathBuf::from("/r/.jj/repo/op_heads/heads");
        let ck = PathBuf::from("/r/.jj/working_copy/checkout");
        let removed = notify::EventKind::Remove(RemoveKind::File);
        handle(Ok(batch_of(removed, &[&op.join("old")])), &op, &ck, &pending);
        assert!(
            matches!(pending.recv_timeout(Duration::ZERO), Err(RecvTimeoutError::Timeout)),
            "a removed head alone is no new operation"
        );

        // jj rewrites `checkout` by rename, so its removal still beats.
        handle(Ok(batch_of(removed, &[&op.join("old"), &ck])), &op, &ck, &pending);
        let events = pending.recv().expect("pending events");
        assert_eq!(kinds(&events), ["heartbeat"]);

        let created = notify::EventKind::Create(CreateKind::File);
        handle(Ok(batch_of(created, &[&op.join("new")])), &op, &ck, &pending);
        let events = pending.recv().expect("pending events");
        assert!(
            matches!(&events[..], [WatcherEvent::OpHeadsChanged { paths }] if *paths == [op.join("new")]),
            "{events:?}"
        );

        // The usual operation: one batch with the new head written and the old one removed.
        let mut both = batch_of(created, &[&op.join("new")]);
        both.extend(batch_of(removed, &[&op.join("old")]));
        handle(Ok(both), &op, &ck, &pending);
        let events = pending.recv().expect("pending events");
        assert!(
            matches!(&events[..], [WatcherEvent::OpHeadsChanged { paths }] if *paths == [op.join("new")]),
            "{events:?}"
        );
    }

    #[test]
    fn a_busy_consumer_gets_one_event_per_kind_with_the_latest_values() {
        let pending = PendingEvents::default();
        let op = PathBuf::from("/r/.jj/repo/op_heads/heads");
        let ck = PathBuf::from("/r/.jj/working_copy/checkout");
        for _ in 0..300 {
            handle(Ok(batch(&[&ck])), &op, &ck, &pending);
        }
        handle(Ok(batch(&[&op.join("abc")])), &op, &ck, &pending);
        handle(Err(vec![notify::Error::generic("first")]), &op, &ck, &pending);
        handle(Err(vec![notify::Error::generic("second")]), &op, &ck, &pending);
        let events = pending.recv_timeout(Duration::ZERO).expect("pending events");
        let op_heads = events
            .iter()
            .filter(|e| matches!(e, WatcherEvent::OpHeadsChanged { .. }))
            .count();
        let heartbeats = events
            .iter()
            .filter(|e| matches!(e, WatcherEvent::WorkingCopyHeartbeat { .. }))
            .count();
        let errors: Vec<&str> = events
            .iter()
            .filter_map(|e| match e {
                WatcherEvent::WatchError { message } => Some(message.as_str()),
                _ => None,
            })
            .collect();
        assert_eq!(op_heads, 1, "the op-heads change is kept");
        assert_eq!(heartbeats, 1, "heartbeats collapse into one");
        assert_eq!(errors.len(), 1, "errors collapse into one");
        assert!(errors[0].contains("second"), "the latest message wins: {errors:?}");
    }

    #[test]
    fn a_kind_keeps_the_paths_of_its_latest_batch() {
        let pending = PendingEvents::default();
        let op = PathBuf::from("/r/.jj/repo/op_heads/heads");
        let ck = PathBuf::from("/r/.jj/working_copy/checkout");
        handle(Ok(batch(&[&op.join("old")])), &op, &ck, &pending);
        handle(Ok(batch(&[&op.join("new"), &ck])), &op, &ck, &pending);
        // A batch with no watched path leaves the pending events as they are.
        handle(Ok(batch(&[&PathBuf::from("/r/elsewhere")])), &op, &ck, &pending);
        let events = pending.recv().expect("pending events");
        assert!(
            matches!(&events[..], [
                WatcherEvent::OpHeadsChanged { paths: op_paths },
                WatcherEvent::WorkingCopyHeartbeat { paths: heartbeat_paths },
            ] if *op_paths == [op.join("new")] && *heartbeat_paths == [ck.clone()]),
            "{events:?}"
        );
        assert!(matches!(
            pending.recv_timeout(Duration::ZERO),
            Err(RecvTimeoutError::Timeout)
        ));
    }

    /// The kind of each event, in the order the batch hands them out.
    fn kinds(events: &[WatcherEvent]) -> Vec<&'static str> {
        events
            .iter()
            .map(|e| match e {
                WatcherEvent::OpHeadsChanged { .. } => "op-heads",
                WatcherEvent::WorkingCopyHeartbeat { .. } => "heartbeat",
                WatcherEvent::WatchError { .. } => "error",
            })
            .collect()
    }

    #[test]
    fn an_error_is_handed_out_before_deliveries_that_arrived_after_it() {
        let pending = PendingEvents::default();
        let op = PathBuf::from("/r/.jj/repo/op_heads/heads");
        let ck = PathBuf::from("/r/.jj/working_copy/checkout");
        // The consumer acts on the last event: an error before a delivery must not come last.
        handle(Err(vec![notify::Error::generic("boom")]), &op, &ck, &pending);
        handle(Ok(batch(&[&op.join("abc"), &ck])), &op, &ck, &pending);
        let events = pending.recv().expect("pending events");
        assert_eq!(kinds(&events), ["error", "op-heads", "heartbeat"]);

        handle(Err(vec![notify::Error::generic("boom")]), &op, &ck, &pending);
        handle(Ok(batch(&[&ck])), &op, &ck, &pending);
        let events = pending.recv().expect("pending events");
        assert_eq!(
            kinds(&events),
            ["error", "heartbeat"],
            "a heartbeat alone ends the error too"
        );

        // An error between two deliveries goes first: the newest event is a delivery.
        handle(Ok(batch(&[&op.join("abc")])), &op, &ck, &pending);
        handle(Err(vec![notify::Error::generic("boom")]), &op, &ck, &pending);
        handle(Ok(batch(&[&ck])), &op, &ck, &pending);
        let events = pending.recv().expect("pending events");
        assert_eq!(kinds(&events), ["error", "op-heads", "heartbeat"]);

        handle(Ok(batch(&[&ck])), &op, &ck, &pending);
        handle(Err(vec![notify::Error::generic("boom")]), &op, &ck, &pending);
        let events = pending.recv().expect("pending events");
        assert_eq!(
            kinds(&events),
            ["heartbeat", "error"],
            "an error after the delivery stays last"
        );

        // A newer error goes last again.
        handle(Err(vec![notify::Error::generic("first")]), &op, &ck, &pending);
        handle(Ok(batch(&[&ck])), &op, &ck, &pending);
        handle(Err(vec![notify::Error::generic("second")]), &op, &ck, &pending);
        let events = pending.recv().expect("pending events");
        assert_eq!(kinds(&events), ["heartbeat", "error"]);
    }

    #[test]
    fn closed_events_still_hand_out_what_is_pending_then_disconnect() {
        let pending = Arc::new(PendingEvents::default());
        let op = PathBuf::from("/r/.jj/repo/op_heads/heads");
        let ck = PathBuf::from("/r/.jj/working_copy/checkout");
        let publisher = Publisher(Arc::clone(&pending));
        handle(Err(vec![notify::Error::generic("boom")]), &op, &ck, &publisher.0);
        drop(publisher);
        let events = pending.recv().expect("the pending error");
        assert!(
            matches!(&events[..], [WatcherEvent::WatchError { message }] if message.contains("boom")),
            "{events:?}"
        );
        assert!(pending.recv().is_none(), "nothing pending after the close");
        assert!(matches!(
            pending.recv_timeout(Duration::ZERO),
            Err(RecvTimeoutError::Disconnected)
        ));
    }
}
