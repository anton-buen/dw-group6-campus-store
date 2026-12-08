# Session 3 — Performance Tuner Evidence

| Rubric item | Evidence | What it demonstrates |
|---|---|---|
| 3.3 Recovery drill | [`backup_and_restore.md`](../sql/08_ops/backup_and_restore.md) | Backup and restore commands, elapsed times, archive size, injected table drop, cascade effects, post-restore maintenance, and matching before/after totals. |
| 3.3 Before state | [`session3_pre_drop_inventory.txt`](session3_pre_drop_inventory.txt) | Baseline fact count and governed net sales, mart views, RLS policy, and grants. |
| 3.3 Cascade effects | [`session3_after_drop_inventory.txt`](session3_after_drop_inventory.txt) | Shows the view and summary view were removed, with no remaining policy or grants on the dropped fact table. |
| 3.3 Recovery state | [`session3_post_restore_inventory.txt`](session3_post_restore_inventory.txt) | Shows the restored checksum, policy, and grants after `ANALYZE` and materialized-view refresh. |

The `.dump` recovery archive is local-only and excluded from Git.
