-- tests/verify.sql : Component A verification suite (spec Section 9).
-- Run on a freshly rebuilt database (reference seed only). Everything happens
-- inside a transaction that is rolled back, so nothing is changed.
-- Sections: A structure | B invariants (valid at any data volume) | C reference data.
-- Section C skips itself automatically when the database holds more than the seed
-- (for example after Member 2 loads the benchmark data).
BEGIN;

CREATE FUNCTION pg_temp.expect_text(label TEXT, got TEXT, want TEXT)
RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
    IF got IS NOT DISTINCT FROM want THEN
        RAISE NOTICE 'PASS: % (got %)', label, got;
    ELSE
        RAISE NOTICE 'FAIL: % (got %, wanted %)', label, got, want;
    END IF;
END $$;

-- ===== A. STRUCTURE ========================================================
DO $$
DECLARE n BIGINT;
BEGIN
    PERFORM pg_temp.expect_text('A1 eight base tables',
        (SELECT count(*) FROM information_schema.tables
          WHERE table_schema = 'public' AND table_type = 'BASE TABLE')::TEXT, '8');

    PERFORM pg_temp.expect_text('A2 primary keys = 8',
        (SELECT count(*) FROM pg_constraint c JOIN pg_namespace s ON s.oid = c.connamespace
          WHERE s.nspname = 'public' AND c.contype = 'p')::TEXT, '8');
    PERFORM pg_temp.expect_text('A3 foreign keys = 10',
        (SELECT count(*) FROM pg_constraint c JOIN pg_namespace s ON s.oid = c.connamespace
          WHERE s.nspname = 'public' AND c.contype = 'f')::TEXT, '10');
    PERFORM pg_temp.expect_text('A4 unique constraints = 4',
        (SELECT count(*) FROM pg_constraint c JOIN pg_namespace s ON s.oid = c.connamespace
          WHERE s.nspname = 'public' AND c.contype = 'u')::TEXT, '4');
    PERFORM pg_temp.expect_text('A5 check constraints = 5',
        (SELECT count(*) FROM pg_constraint c JOIN pg_namespace s ON s.oid = c.connamespace
          WHERE s.nspname = 'public' AND c.contype = 'c')::TEXT, '5');

    PERFORM pg_temp.expect_text('A6 composite type geo_location exists',
        (SELECT count(*) FROM pg_type WHERE typname = 'geo_location' AND typtype = 'c')::TEXT, '1');
    PERFORM pg_temp.expect_text('A7 profiles.interests is an array column',
        (SELECT data_type FROM information_schema.columns
          WHERE table_name = 'profiles' AND column_name = 'interests'), 'ARRAY');
    PERFORM pg_temp.expect_text('A8 one ordinary view + one materialized view',
        (SELECT count(*) FROM pg_class
          WHERE (relname = 'public_post_feed' AND relkind = 'v')
             OR (relname = 'user_engagement_summary' AND relkind = 'm'))::TEXT, '2');
    PERFORM pg_temp.expect_text('A9 two triggers on likes',
        (SELECT count(*) FROM pg_trigger
          WHERE tgrelid = 'likes'::regclass AND NOT tgisinternal)::TEXT, '2');
    PERFORM pg_temp.expect_text('A10 RLS enabled on posts',
        (SELECT relrowsecurity FROM pg_class WHERE oid = 'posts'::regclass)::TEXT, 'true');

    -- Component C adds indexes later: report, never fail.
    SELECT count(*) INTO n FROM pg_indexes
     WHERE schemaname = 'public'
       AND tablename IN ('users','profiles','posts','comments','likes','follows','hashtags','post_hashtags');
    IF n = 12 THEN
        RAISE NOTICE 'PASS: A11 no performance indexes yet (12 constraint indexes only)';
    ELSE
        RAISE NOTICE 'INFO: A11 % indexes on base tables (12 = constraint indexes only; extra ones belong to Component C)', n;
    END IF;
END $$;

-- ===== B. INVARIANTS (any data volume) =====================================
DO $$
BEGIN
    PERFORM pg_temp.expect_text('B1 like_count = COUNT(likes) for every post (mismatches)',
        (SELECT count(*)
           FROM posts p
           LEFT JOIN (SELECT post_id, count(*) AS c FROM likes GROUP BY post_id) l USING (post_id)
          WHERE p.like_count <> COALESCE(l.c, 0))::TEXT, '0');
    PERFORM pg_temp.expect_text('B2 no self-follows',
        (SELECT count(*) FROM follows WHERE follower_id = followed_id)::TEXT, '0');
    PERFORM pg_temp.expect_text('B3 every stored location is valid',
        (SELECT count(*) FROM profiles WHERE NOT is_valid_geo_location(location))::TEXT, '0');
    PERFORM pg_temp.expect_text('B4 no orphan likes (user or post missing)',
        (SELECT count(*) FROM likes l
          WHERE NOT EXISTS (SELECT 1 FROM users u WHERE u.user_id = l.user_id)
             OR NOT EXISTS (SELECT 1 FROM posts p WHERE p.post_id = l.post_id))::TEXT, '0');
END $$;

-- ===== C. REFERENCE DATA ===================================================
DO $$
BEGIN
    IF (SELECT count(*) FROM users) <> 8 OR (SELECT count(*) FROM posts) <> 9 THEN
        RAISE NOTICE 'SKIP: reference-data checks (database holds more than the 8-user reference set)';
        RETURN;
    END IF;

    PERFORM pg_temp.expect_text('C1 row counts users/profiles/posts/comments/likes/follows/hashtags/post_hashtags',
        concat_ws('/',
            (SELECT count(*) FROM users),    (SELECT count(*) FROM profiles),
            (SELECT count(*) FROM posts),    (SELECT count(*) FROM comments),
            (SELECT count(*) FROM likes),    (SELECT count(*) FROM follows),
            (SELECT count(*) FROM hashtags), (SELECT count(*) FROM post_hashtags)),
        '8/6/9/6/13/11/4/7');

    PERFORM pg_temp.expect_text('C2 like_count per post 1..9 (trigger maintained it)',
        (SELECT string_agg(like_count::TEXT, ',' ORDER BY post_id) FROM posts), '3,1,0,2,0,4,1,0,2');

    -- follows direction, the contract with Neo4j
    PERFORM pg_temp.expect_text('C3 followers of alice (follower_id -> followed_id = 1)',
        (SELECT string_agg(follower_id::TEXT, ',' ORDER BY follower_id) FROM follows WHERE followed_id = 1), '4,6,7');
    PERFORM pg_temp.expect_text('C4 alice follows',
        (SELECT string_agg(followed_id::TEXT, ',' ORDER BY followed_id) FROM follows WHERE follower_id = 1), '2,3');
    PERFORM pg_temp.expect_text('C5 recommendations for alice (candidate:mutual paths) = dave:2, eve:1',
        (SELECT string_agg(cand::TEXT || ':' || cnt::TEXT, ',' ORDER BY cnt DESC, cand)
           FROM (SELECT f2.followed_id AS cand, count(*) AS cnt
                   FROM follows f1
                   JOIN follows f2 ON f2.follower_id = f1.followed_id
                  WHERE f1.follower_id = 1
                    AND f2.followed_id <> 1
                    AND NOT EXISTS (SELECT 1 FROM follows x
                                     WHERE x.follower_id = 1 AND x.followed_id = f2.followed_id)
                  GROUP BY f2.followed_id) r),
        '4:2,5:1');

    -- can_view_post: the 6 required cases
    PERFORM pg_temp.expect_text('C6 public post, stranger',            can_view_post(3, 1)::TEXT,   'true');
    PERFORM pg_temp.expect_text('C7 own private post',                 can_view_post(1, 3)::TEXT,   'true');
    PERFORM pg_temp.expect_text('C8 other''s private post',            can_view_post(2, 3)::TEXT,   'false');
    PERFORM pg_temp.expect_text('C9 follower on followers-only (dave follows alice)',
                                                                       can_view_post(4, 2)::TEXT,   'true');
    PERFORM pg_temp.expect_text('C10 non-follower on followers-only (carol)',
                                                                       can_view_post(3, 2)::TEXT,   'false');
    PERFORM pg_temp.expect_text('C11 nonexistent post',                can_view_post(1, 999)::TEXT, 'false');
    PERFORM pg_temp.expect_text('C12 direction: alice follows bob, so she sees his followers-only post',
                                                                       can_view_post(1, 5)::TEXT,   'true');
    PERFORM pg_temp.expect_text('C13 direction: eve follows only frank, cannot see alice followers-only',
                                                                       can_view_post(5, 2)::TEXT,   'false');

    -- get_post_engagement against the seed
    PERFORM pg_temp.expect_text('C14 engagement of post 1 (likes/comments)',
        (SELECT likes::TEXT || '/' || comments::TEXT FROM get_post_engagement(1)), '3/2');
    PERFORM pg_temp.expect_text('C15 engagement of post 6 (likes/comments)',
        (SELECT likes::TEXT || '/' || comments::TEXT FROM get_post_engagement(6)), '4/2');

    -- composite type and array
    PERFORM pg_temp.expect_text('C16 users located in Constantine (composite field access)',
        (SELECT count(*) FROM profiles WHERE (location).city = 'Constantine')::TEXT, '2');
    PERFORM pg_temp.expect_text('C17 interests @> photography (GIN-ready containment)',
        (SELECT count(*) FROM profiles WHERE interests @> ARRAY['photography']::TEXT[])::TEXT, '3');

    -- views
    PERFORM pg_temp.expect_text('C18 public_post_feed shows the 5 public posts of active authors',
        (SELECT count(*) FROM public_post_feed)::TEXT, '5');

    REFRESH MATERIALIZED VIEW user_engagement_summary;
    PERFORM pg_temp.expect_text('C19 materialized view content (posts/likes/comments per user)',
        (SELECT string_agg(username || ':' || post_count || '/' || likes_received || '/' || comment_count,
                           ',' ORDER BY user_id)
           FROM user_engagement_summary WHERE user_id <= 8),
        'alice:3/4/2,bob:2/2/1,carol:1/4/2,dave:1/1/1,eve:1/0/0,frank:1/2/0,grace:0/0/0,heidi:0/0/0');

    -- stale versus refreshed
    CALL like_post(5, 4);   -- eve likes bob's public post
    PERFORM pg_temp.expect_text('C20 STALE: bob likes_received still 2 in the materialized view',
        (SELECT likes_received::TEXT FROM user_engagement_summary WHERE user_id = 2), '2');
    PERFORM pg_temp.expect_text('C21 live data already says 3 likes on bob''s posts',
        (SELECT count(*) FROM likes l JOIN posts p USING (post_id) WHERE p.author_id = 2)::TEXT, '3');
    REFRESH MATERIALIZED VIEW user_engagement_summary;
    PERFORM pg_temp.expect_text('C22 REFRESHED: bob likes_received is 3',
        (SELECT likes_received::TEXT FROM user_engagement_summary WHERE user_id = 2), '3');
END $$;

ROLLBACK;
