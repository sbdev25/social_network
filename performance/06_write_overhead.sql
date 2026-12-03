-- 06_write_overhead.sql  (Member 2)  -- Index trade-off: write cost of the tuning indexes.
-- Run AFTER 04_indexes.sql and 05_queries_after.sql (the official before/after files are already saved).
-- Everything runs inside transactions that are ROLLED BACK, so no data changes.
-- DROP INDEX is transactional in PostgreSQL, so the indexes come back after each ROLLBACK.
-- Each scenario inserts 100,000 copies of existing rows (posts and comments).
-- Order: WITH, WITHOUT, WITH, WITHOUT (alternating, to reduce cache/order effects).
-- Side effects: identity sequences advance (ids are never reused), and rolled-back rows leave dead tuples;
-- the VACUUM at the end cleans them. Run with timing on, e.g.:
--   docker exec advdb-postgres psql -U student -d socialnet -f /tmp/perf/06_write_overhead.sql
\set ON_ERROR_STOP on
\timing on

\echo === Indexes present before the experiment ===
SELECT indexname FROM pg_indexes
WHERE indexname IN ('idx_posts_author_created','idx_comments_post_created','idx_profiles_interests_gin')
ORDER BY 1;

\echo === Round 1: WITH indexes (posts) ===
BEGIN;
INSERT INTO posts(author_id, content, visibility, created_at)
SELECT author_id, content, visibility, created_at FROM posts LIMIT 100000;
ROLLBACK;

\echo === Round 1: WITH indexes (comments) ===
BEGIN;
INSERT INTO comments(post_id, user_id, content, created_at)
SELECT post_id, user_id, content, created_at FROM comments LIMIT 100000;
ROLLBACK;

\echo === Round 1: WITHOUT indexes (posts) ===
BEGIN;
DROP INDEX idx_posts_author_created;
INSERT INTO posts(author_id, content, visibility, created_at)
SELECT author_id, content, visibility, created_at FROM posts LIMIT 100000;
ROLLBACK;

\echo === Round 1: WITHOUT indexes (comments) ===
BEGIN;
DROP INDEX idx_comments_post_created;
INSERT INTO comments(post_id, user_id, content, created_at)
SELECT post_id, user_id, content, created_at FROM comments LIMIT 100000;
ROLLBACK;

\echo === Round 2: WITH indexes (posts) ===
BEGIN;
INSERT INTO posts(author_id, content, visibility, created_at)
SELECT author_id, content, visibility, created_at FROM posts LIMIT 100000;
ROLLBACK;

\echo === Round 2: WITH indexes (comments) ===
BEGIN;
INSERT INTO comments(post_id, user_id, content, created_at)
SELECT post_id, user_id, content, created_at FROM comments LIMIT 100000;
ROLLBACK;

\echo === Round 2: WITHOUT indexes (posts) ===
BEGIN;
DROP INDEX idx_posts_author_created;
INSERT INTO posts(author_id, content, visibility, created_at)
SELECT author_id, content, visibility, created_at FROM posts LIMIT 100000;
ROLLBACK;

\echo === Round 2: WITHOUT indexes (comments) ===
BEGIN;
DROP INDEX idx_comments_post_created;
INSERT INTO comments(post_id, user_id, content, created_at)
SELECT post_id, user_id, content, created_at FROM comments LIMIT 100000;
ROLLBACK;

\echo === Indexes still present after the experiment (must list all three) ===
SELECT indexname FROM pg_indexes
WHERE indexname IN ('idx_posts_author_created','idx_comments_post_created','idx_profiles_interests_gin')
ORDER BY 1;

\echo === Sizes: tables and indexes ===
SELECT c.relname, pg_size_pretty(pg_relation_size(c.oid)) AS size
FROM pg_class c
WHERE c.relname IN ('posts','comments','profiles',
                    'idx_posts_author_created','idx_comments_post_created','idx_profiles_interests_gin')
ORDER BY c.relkind, c.relname;

-- Clean up dead tuples left by the rolled-back inserts
VACUUM (ANALYZE) posts;
VACUUM (ANALYZE) comments;
