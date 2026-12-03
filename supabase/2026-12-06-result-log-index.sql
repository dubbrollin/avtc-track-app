-- 2026-12-06: A whole-meet results upload deletes and re-adds every result. The change log matches each re-added result to its
-- "Result deleted" line to leave unchanged ones out; without this index that search grows with the square of the upload.
-- Additive: one index. Needs 2026-12-04-staging-volunteers.sql first.
create index if not exists stage_log_undo on public.stage_log (meet_id, event_code, subject, at) where action = 'Result deleted';
analyze public.stage_log;
