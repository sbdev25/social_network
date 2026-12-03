-- 02_row_counts.sql : row counts + integrity checks + benchmark parameter picker
SELECT version();
SELECT 'users' t, count(*) FROM users UNION ALL SELECT 'profiles', count(*) FROM profiles
UNION ALL SELECT 'posts', count(*) FROM posts UNION ALL SELECT 'comments', count(*) FROM comments
UNION ALL SELECT 'likes', count(*) FROM likes UNION ALL SELECT 'follows', count(*) FROM follows
UNION ALL SELECT 'hashtags', count(*) FROM hashtags UNION ALL SELECT 'post_hashtags', count(*) FROM post_hashtags;

-- like_count must equal COUNT(*) per post  (expect 0)
SELECT count(*) AS like_count_mismatches
FROM posts p LEFT JOIN (SELECT post_id, count(*) n FROM likes GROUP BY post_id) c USING (post_id)
WHERE p.like_count <> COALESCE(c.n,0);

SELECT count(*) AS self_follows FROM follows WHERE follower_id = followed_id;   -- expect 0
SELECT round(100.0*count(*) FILTER (WHERE interests @> ARRAY['photography']::text[])/count(*),1)
       AS pct_profiles_photography FROM profiles;

-- Pick REAL benchmark parameters (IDs may not equal 4242 / 12345). Record them in results.md.
SELECT author_id, count(*) AS posts FROM posts GROUP BY 1 ORDER BY 2 DESC LIMIT 5;
SELECT post_id, count(*) AS comments FROM comments GROUP BY 1 ORDER BY 2 DESC LIMIT 5;
