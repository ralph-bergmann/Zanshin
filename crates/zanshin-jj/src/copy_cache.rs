//! The copy records of the last few commit pairs, kept by the repo handle.
//!
//! jj's git backend finds renames and copies by comparing every modified file of the pair as a
//! copy source, and filters by path only afterwards (`GitBackend::get_copy_records`, jj-git-backend
//! 0.47.0 `src/git_backend.rs:1475-1554`). So every `show` or `diff` of a large commit paid the
//! whole detection again: about 3.4 s for a commit with 1460 modified files, even for the diff of
//! one file, and the inspector reads a commit three times (`show`, the summary, the focused file).
//!
//! Commit ids are content hashes, so the records of a pair can never change: keeping them cannot
//! go stale, whatever operation the next call resolves to (ADR-0002 still holds; the records are
//! commit-intrinsic, like `Repo::commit_contents`).

use std::collections::VecDeque;

use futures::TryStreamExt as _;
use jj_lib::backend::{BackendResult, CommitId, CopyRecord};
use jj_lib::store::Store;

/// The copy records of the most recently read commit pairs, all paths, least recently used first.
#[derive(Debug, Default)]
pub(crate) struct CopyRecordCache {
    entries: VecDeque<((CommitId, CommitId), Vec<CopyRecord>)>,
}

impl CopyRecordCache {
    /// How many pairs are kept: a few inspector selections and the diffs of their files.
    const CAPACITY: usize = 16;

    /// The copy records from `root` to `head` for every path, read from `store` only when the pair
    /// is not kept yet. A failed read keeps nothing.
    ///
    /// # Errors
    ///
    /// What [`Store::get_copy_records`] and its stream report.
    pub(crate) async fn records(
        &mut self,
        store: &Store,
        root: &CommitId,
        head: &CommitId,
    ) -> BackendResult<&[CopyRecord]> {
        self.records_or(root, head, async || {
            store.get_copy_records(None, root, head)?.try_collect().await
        })
        .await
    }

    /// The records kept for `root` → `head`, else what `read` returns, kept unless it failed.
    async fn records_or(
        &mut self,
        root: &CommitId,
        head: &CommitId,
        read: impl AsyncFnOnce() -> BackendResult<Vec<CopyRecord>>,
    ) -> BackendResult<&[CopyRecord]> {
        let entry = match self.entries.iter().position(|((r, h), _)| r == root && h == head) {
            Some(index) => self.entries.remove(index).expect("the index was just found"),
            None => ((root.clone(), head.clone()), read().await?),
        };
        if self.entries.len() == Self::CAPACITY {
            self.entries.pop_front();
        }
        self.entries.push_back(entry);
        Ok(&self.entries.back().expect("an entry was just pushed").1)
    }
}

#[cfg(test)]
mod tests {
    use jj_lib::backend::{BackendError, FileId};
    use jj_lib::repo_path::RepoPathBuf;

    use super::*;

    fn id(byte: u8) -> CommitId {
        CommitId::new(vec![byte; 20])
    }

    fn record(target: &str) -> CopyRecord {
        CopyRecord {
            target: RepoPathBuf::from_internal_string(target).unwrap(),
            target_commit: id(0xff),
            source: RepoPathBuf::from_internal_string("old").unwrap(),
            source_file: FileId::new(vec![1; 20]),
            source_commit: id(0xfe),
        }
    }

    /// Reads `root` → `head` through `cache`, counting reads in `reads`; the read answers one
    /// record named after `root`.
    fn read(cache: &mut CopyRecordCache, reads: &mut usize, root: u8, head: u8) -> Vec<CopyRecord> {
        pollster::block_on(cache.records_or(&id(root), &id(head), async || {
            *reads += 1;
            Ok(vec![record(&format!("new{root}"))])
        }))
        .unwrap()
        .to_vec()
    }

    #[test]
    fn a_pair_is_read_once_and_answered_the_same_after() {
        let mut cache = CopyRecordCache::default();
        let mut reads = 0;
        let first = read(&mut cache, &mut reads, 1, 2);
        assert_eq!(read(&mut cache, &mut reads, 1, 2), first);
        assert_eq!(reads, 1);
        // The pair is ordered: head → root is another pair.
        read(&mut cache, &mut reads, 2, 1);
        assert_eq!(reads, 2);
    }

    #[test]
    fn a_failed_read_keeps_nothing() {
        let mut cache = CopyRecordCache::default();
        let failed = pollster::block_on(
            cache.records_or(&id(1), &id(2), async || Err(BackendError::Other("unreadable".into()))),
        );
        assert!(failed.is_err());
        let mut reads = 0;
        read(&mut cache, &mut reads, 1, 2);
        assert_eq!(reads, 1, "the next call reads again");
    }

    #[test]
    fn at_capacity_the_least_recently_used_pair_goes() {
        let mut cache = CopyRecordCache::default();
        let mut reads = 0;
        let capacity = u8::try_from(CopyRecordCache::CAPACITY).unwrap();
        for pair in 0..capacity {
            read(&mut cache, &mut reads, pair, pair);
        }
        // Using pair 0 again makes pair 1 the least recently used one.
        read(&mut cache, &mut reads, 0, 0);
        read(&mut cache, &mut reads, capacity, capacity);
        assert_eq!(reads, usize::from(capacity) + 1);
        read(&mut cache, &mut reads, 0, 0);
        assert_eq!(reads, usize::from(capacity) + 1, "pair 0 is still kept");
        read(&mut cache, &mut reads, 1, 1);
        assert_eq!(reads, usize::from(capacity) + 2, "pair 1 went");
    }
}
