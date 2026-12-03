-- 01_generate_data.sql  (Member 2)  -- run as OWNER (student) on a FRESH socialnet DB
-- Load order: users -> profiles -> follows -> posts -> hashtags -> post_hashtags -> comments -> likes
-- Scale: 10,000 users, ~100k follows, 1,000,000 posts, 1,500,000 comments, ~300k post_hashtags, ~500k likes.
-- Only GENERATED users (username gen_user_%) act as authors, commenters, likers and followers,
-- so the hand-written seed rows of Member 1 are never touched.
\set ON_ERROR_STOP on
\timing on
SELECT setseed(0.42);   -- reproducible: seed recorded here

BEGIN;

DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM users WHERE username LIKE 'gen\_user\_%') THEN
    RAISE EXCEPTION 'Generated data already present. Rebuild the database first (scripts\rebuild.ps1).';
  END IF;
END $$;

-- 1) USERS (10,000 generated; hand-written seed rows are untouched)
INSERT INTO users(username, email, password_hash, status, created_at)
SELECT 'gen_user_'||g, 'gen_user_'||g||'@example.test', 'generated$'||md5(g::text),
       CASE WHEN r < 0.93 THEN 'active' WHEN r < 0.98 THEN 'suspended' ELSE 'deleted' END,
       ts
FROM (SELECT g, random() AS r,
             TIMESTAMPTZ '2024-01-01 00:00:00+00' + random()*INTERVAL '365 days' AS ts
      FROM generate_series(1,10000) g) s;

-- Real IDs of ACTIVE GENERATED users only (never assume IDs start at 1).
-- rn = dense 1..N for random picks.
CREATE TEMP TABLE gen_users AS
  SELECT row_number() OVER (ORDER BY user_id)::int AS rn, user_id
  FROM users
  WHERE status = 'active' AND username LIKE 'gen\_user\_%';
ALTER TABLE gen_users ADD PRIMARY KEY (rn);

-- 2) PROFILES (one per user lacking one). 'photography' in ~12% (vocab excludes it)
INSERT INTO profiles(user_id, full_name, bio, interests)
SELECT user_id, 'User '||user_id, 'Generated bio for user '||user_id,
       (SELECT array_agg(DISTINCT x) FROM unnest(arr) AS x)
FROM (
  SELECT u.user_id,
    ARRAY_REMOVE(ARRAY[
      v[1+floor(random()*19)::int],
      v[1+floor(random()*19)::int],
      CASE WHEN random() < 0.5 THEN v[1+floor(random()*19)::int] END,
      CASE WHEN random() < 0.12 THEN 'photography' END
    ], NULL) AS arr
  FROM users u
  CROSS JOIN (SELECT ARRAY['music','travel','cooking','gaming','fitness','books','movies','art',
        'hiking','football','coding','fashion','cars','pets','gardening','science','history','cycling','coffee'] AS v) vv
  WHERE NOT EXISTS (SELECT 1 FROM profiles p WHERE p.user_id = u.user_id)
) t;

-- 3) FOLLOWS (~100,000 distinct pairs, popularity-skewed on the followed side, no self-follows)
INSERT INTO follows(follower_id, followed_id, created_at)
SELECT a.user_id, b.user_id,
       TIMESTAMPTZ '2025-01-01 00:00:00+00' + random()*INTERVAL '600 days'
FROM (
  SELECT DISTINCT fr, fd FROM (
    SELECT 1+floor(random()*n)::int AS fr,
           1+floor(power(random(),2)*n)::int AS fd
    FROM generate_series(1,115000), (SELECT count(*) AS n FROM gen_users) c
  ) x WHERE fr <> fd
  LIMIT 100000
) p
JOIN gen_users a ON a.rn = p.fr
JOIN gen_users b ON b.rn = p.fd
ON CONFLICT DO NOTHING;

-- 4) POSTS (1,000,000; skewed authors so some authors have many posts)
INSERT INTO posts(author_id, content, visibility, created_at)
SELECT u.user_id, 'Generated post '||g||' '||md5(g::text),
       CASE WHEN r < 0.70 THEN 'public' WHEN r < 0.90 THEN 'followers' ELSE 'private' END,
       ts
FROM (
  SELECT g, 1+floor(power(random(),1.5)*n)::int AS rn, random() AS r,
         TIMESTAMPTZ '2025-01-01 00:00:00+00' + random()*INTERVAL '600 days' AS ts
  FROM generate_series(1,1000000) g, (SELECT count(*) AS n FROM gen_users) c
) s JOIN gen_users u ON u.rn = s.rn;

-- Only posts written by generated users (seed posts are excluded)
CREATE TEMP TABLE gen_posts AS
  SELECT row_number() OVER (ORDER BY p.post_id)::int AS rn, p.post_id
  FROM posts p JOIN users u ON u.user_id = p.author_id
  WHERE u.username LIKE 'gen\_user\_%';
ALTER TABLE gen_posts ADD PRIMARY KEY (rn);

-- 5) HASHTAGS (500) and POST_HASHTAGS (~300,000)
INSERT INTO hashtags(name)
SELECT 'tag'||lpad(g::text,3,'0') FROM generate_series(1,499) g
ON CONFLICT DO NOTHING;
INSERT INTO hashtags(name) VALUES ('photography') ON CONFLICT DO NOTHING;

CREATE TEMP TABLE gen_tags AS
  SELECT row_number() OVER (ORDER BY hashtag_id)::int AS rn, hashtag_id FROM hashtags;
ALTER TABLE gen_tags ADD PRIMARY KEY (rn);

INSERT INTO post_hashtags(post_id, hashtag_id)
SELECT p.post_id, t.hashtag_id
FROM (
  SELECT DISTINCT pr, tr FROM (
    SELECT 1+floor(random()*np)::int AS pr, 1+floor(power(random(),1.5)*nt)::int AS tr
    FROM generate_series(1,310000),
         (SELECT count(*) AS np FROM gen_posts) a, (SELECT count(*) AS nt FROM gen_tags) b
  ) x LIMIT 300000
) s JOIN gen_posts p ON p.rn = s.pr JOIN gen_tags t ON t.rn = s.tr
ON CONFLICT DO NOTHING;

-- 6) COMMENTS (1,500,000; skewed toward low-rn posts so some posts are 'hot')
INSERT INTO comments(post_id, user_id, content, created_at)
SELECT p.post_id, u.user_id, 'Generated comment '||g||' '||md5(g::text), ts
FROM (
  SELECT g, 1+floor(power(random(),2)*np)::int AS pr, 1+floor(random()*nu)::int AS ur,
         TIMESTAMPTZ '2025-01-01 00:00:00+00' + random()*INTERVAL '600 days' AS ts
  FROM generate_series(1,1500000) g,
       (SELECT count(*) AS np FROM gen_posts) a, (SELECT count(*) AS nu FROM gen_users) b
) s JOIN gen_posts p ON p.rn = s.pr JOIN gen_users u ON u.rn = s.ur;

-- 7) LIKES (~500,000 attempts; duplicates dropped by ON CONFLICT)
-- Trigger on likes is disabled for speed; like_count is recomputed below.
ALTER TABLE likes DISABLE TRIGGER USER;

INSERT INTO likes(user_id, post_id, created_at)
SELECT u.user_id, p.post_id, ts
FROM (
  SELECT 1+floor(random()*nu)::int AS ur, 1+floor(power(random(),1.5)*np)::int AS pr,
         TIMESTAMPTZ '2025-01-01 00:00:00+00' + random()*INTERVAL '600 days' AS ts
  FROM generate_series(1,500000),
       (SELECT count(*) AS np FROM gen_posts) a, (SELECT count(*) AS nu FROM gen_users) b
) s JOIN gen_posts p ON p.rn = s.pr JOIN gen_users u ON u.rn = s.ur
ON CONFLICT DO NOTHING;

-- Recompute like_count from likes (grouped join: likes has no post_id index, so no per-row subquery)
UPDATE posts p SET like_count = 0
WHERE p.like_count <> 0
  AND NOT EXISTS (SELECT 1 FROM likes l WHERE l.post_id = p.post_id);
UPDATE posts p SET like_count = c.n
FROM (SELECT post_id, count(*)::int AS n FROM likes GROUP BY post_id) c
WHERE c.post_id = p.post_id AND p.like_count <> c.n;

ALTER TABLE likes ENABLE TRIGGER USER;

COMMIT;

-- The materialized view must be refreshed after the bulk load
REFRESH MATERIALIZED VIEW user_engagement_summary;

-- Fresh statistics so the planner has accurate estimates before the baseline plans
VACUUM (ANALYZE) users; VACUUM (ANALYZE) profiles; VACUUM (ANALYZE) posts;
VACUUM (ANALYZE) comments; VACUUM (ANALYZE) likes; VACUUM (ANALYZE) follows;
VACUUM (ANALYZE) hashtags; VACUUM (ANALYZE) post_hashtags;
