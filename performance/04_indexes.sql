-- 04_indexes.sql : tuning indexes only. Run AFTER baseline plans are saved.
CREATE INDEX idx_posts_author_created   ON posts (author_id, created_at DESC);
CREATE INDEX idx_comments_post_created  ON comments (post_id, created_at DESC);
CREATE INDEX idx_profiles_interests_gin ON profiles USING GIN (interests);
ANALYZE posts; ANALYZE comments; ANALYZE profiles;

-- Storage trade-off evidence
SELECT indexrelname, pg_size_pretty(pg_relation_size(indexrelid)) AS index_size
FROM pg_stat_user_indexes
WHERE indexrelname IN ('idx_posts_author_created','idx_comments_post_created','idx_profiles_interests_gin');
