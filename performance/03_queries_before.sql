-- 03_queries_before.sql : BASELINE. Run ONLY after "DB FINAL" and BEFORE 04_indexes.sql.
-- Set the values below from 02_row_counts.sql output (keep IDENTICAL in 05).
-- Benchmark parameters are passed on the command line (identical for 03 and 05):
--   psql ... -v author_id=<id> -v post_id=<id> -f <this file>
\if :{?author_id}
\else
  \echo 'ERROR: pass -v author_id=<id> -v post_id=<id>'
  \quit
\endif
\if :{?post_id}
\else
  \echo 'ERROR: pass -v author_id=<id> -v post_id=<id>'
  \quit
\endif
ANALYZE;
-- must return 0 rows (tuning indexes absent):
SELECT indexrelname FROM pg_stat_user_indexes WHERE indexrelname IN
  ('idx_posts_author_created','idx_comments_post_created','idx_profiles_interests_gin');

\qecho === B1 run 1 ===
EXPLAIN (ANALYZE, BUFFERS)
SELECT post_id, author_id, created_at, content FROM posts WHERE author_id = :author_id
ORDER BY created_at DESC LIMIT 30;

\qecho === B1 run 2 ===
EXPLAIN (ANALYZE, BUFFERS)
SELECT post_id, author_id, created_at, content FROM posts WHERE author_id = :author_id
ORDER BY created_at DESC LIMIT 30;

\qecho === B1 run 3 ===
EXPLAIN (ANALYZE, BUFFERS)
SELECT post_id, author_id, created_at, content FROM posts WHERE author_id = :author_id
ORDER BY created_at DESC LIMIT 30;

\qecho === B2 run 1 ===
EXPLAIN (ANALYZE, BUFFERS)
SELECT comment_id, user_id, created_at, content FROM comments WHERE post_id = :post_id
ORDER BY created_at DESC LIMIT 50;

\qecho === B2 run 2 ===
EXPLAIN (ANALYZE, BUFFERS)
SELECT comment_id, user_id, created_at, content FROM comments WHERE post_id = :post_id
ORDER BY created_at DESC LIMIT 50;

\qecho === B2 run 3 ===
EXPLAIN (ANALYZE, BUFFERS)
SELECT comment_id, user_id, created_at, content FROM comments WHERE post_id = :post_id
ORDER BY created_at DESC LIMIT 50;

\qecho === B3 run 1 ===
EXPLAIN (ANALYZE, BUFFERS)
SELECT user_id, full_name FROM profiles WHERE interests @> ARRAY['photography']::text[];

\qecho === B3 run 2 ===
EXPLAIN (ANALYZE, BUFFERS)
SELECT user_id, full_name FROM profiles WHERE interests @> ARRAY['photography']::text[];

\qecho === B3 run 3 ===
EXPLAIN (ANALYZE, BUFFERS)
SELECT user_id, full_name FROM profiles WHERE interests @> ARRAY['photography']::text[];

SELECT relname, pg_size_pretty(pg_total_relation_size(oid)) AS total_size
FROM pg_class WHERE relname IN ('posts','comments','profiles');
