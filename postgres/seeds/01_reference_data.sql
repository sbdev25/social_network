-- postgres/seeds/01_reference_data.sql
-- Small DETERMINISTIC dataset (fixed IDs, fixed timestamps) so that PostgreSQL
-- queries and Neo4j Cypher results can be hand-checked against each other.
-- Run AFTER 01..07. Fixed IDs need OVERRIDING SYSTEM VALUE (identity columns are
-- GENERATED ALWAYS); the sequences are moved past the seed IDs at the end, so
-- later inserts (and the bulk generator) continue from 9 / 10 / ... safely.
-- like_count is NOT inserted: the likes trigger computes it.
--
-- USERS      1 alice  2 bob  3 carol  4 dave  5 eve  6 frank
--            7 grace (suspended)   8 heidi (deleted)
-- FOLLOWS (follower -> followed), 11 edges:
--   alice -> bob, carol          bob   -> carol, dave
--   carol -> dave, eve           dave  -> eve, alice
--   eve   -> frank               frank -> alice          grace -> alice
-- EXPECTED CYPHER / SQL RESULTS
--   followers of alice ........ dave, frank, grace      (user_id 4, 6, 7)
--   alice follows ............. bob, carol              (user_id 2, 3)
--   recommendations for alice . dave (2 mutual paths), eve (1)
--   shortest path alice->frank  alice -> carol -> eve -> frank  (3 hops)
--   mutual follow pairs ....... none
-- POSTS      1 alice public | 2 alice followers | 3 alice private
--            4 bob public | 5 bob followers | 6 carol public | 7 dave public
--            8 eve private | 9 frank public
-- LIKES 13, COMMENTS 6, HASHTAGS 4, POST_HASHTAGS 7, PROFILES 6
-- like_count by post_id 1..9 : 3,1,0,2,0,4,1,0,2
-- Passwords below are placeholders, not real hashes.

BEGIN;

INSERT INTO users (user_id, username, email, password_hash, status, created_at) OVERRIDING SYSTEM VALUE VALUES
  (1, 'alice', 'alice@example.dz', '!placeholder-alice', 'active',    '2026-01-01 09:00:00+00'),
  (2, 'bob',   'bob@example.dz',   '!placeholder-bob',   'active',    '2026-01-01 09:05:00+00'),
  (3, 'carol', 'carol@example.dz', '!placeholder-carol', 'active',    '2026-01-01 09:10:00+00'),
  (4, 'dave',  'dave@example.dz',  '!placeholder-dave',  'active',    '2026-01-01 09:15:00+00'),
  (5, 'eve',   'eve@example.dz',   '!placeholder-eve',   'active',    '2026-01-01 09:20:00+00'),
  (6, 'frank', 'frank@example.dz', '!placeholder-frank', 'active',    '2026-01-01 09:25:00+00'),
  (7, 'grace', 'grace@example.dz', '!placeholder-grace', 'suspended', '2026-01-01 09:30:00+00'),
  (8, 'heidi', 'heidi@example.dz', '!placeholder-heidi', 'deleted',   '2026-01-01 09:35:00+00');

INSERT INTO profiles (profile_id, user_id, full_name, bio, location, interests) OVERRIDING SYSTEM VALUE VALUES
  (1, 1, 'Alice Benali',  'Photographer and database student',
      ROW('Constantine','Algeria',36.365000, 6.614700)::geo_location, ARRAY['photography','databases']),
  (2, 2, 'Bob Haddad',    'Music lover',
      ROW('Algiers','Algeria',36.753800, 3.058800)::geo_location,     ARRAY['music']),
  (3, 3, 'Carol Mansouri','Travel and photography',
      ROW('Oran','Algeria',35.697100,-0.630800)::geo_location,        ARRAY['photography','travel']),
  (4, 4, 'Dave Kaci',     'PostgreSQL enthusiast',
      ROW('Annaba','Algeria',36.900000, 7.766700)::geo_location,      ARRAY['databases']),
  (5, 5, 'Eve Saadi',     'Travels a lot',
      NULL,                                                            ARRAY['travel','music']),
  (6, 6, 'Frank Meziane', 'Street photographer',
      ROW('Constantine','Algeria',36.365000, 6.614700)::geo_location, ARRAY['photography']);

INSERT INTO follows (follower_id, followed_id, created_at) VALUES
  (1, 2, '2026-01-05 10:00:00+00'), (1, 3, '2026-01-05 10:05:00+00'),
  (2, 3, '2026-01-06 10:00:00+00'), (2, 4, '2026-01-06 10:05:00+00'),
  (3, 4, '2026-01-07 10:00:00+00'), (3, 5, '2026-01-07 10:05:00+00'),
  (4, 5, '2026-01-08 10:00:00+00'), (4, 1, '2026-01-08 10:05:00+00'),
  (5, 6, '2026-01-09 10:00:00+00'),
  (6, 1, '2026-01-09 10:05:00+00'),
  (7, 1, '2026-01-09 10:10:00+00');

INSERT INTO posts (post_id, author_id, content, visibility, created_at) OVERRIDING SYSTEM VALUE VALUES
  (1, 1, 'Hello from Alice: my first public post', 'public',    '2026-01-10 10:00:00+00'),
  (2, 1, 'Followers-only update from Alice',       'followers', '2026-01-11 10:00:00+00'),
  (3, 1, 'Private note from Alice',                'private',   '2026-01-12 10:00:00+00'),
  (4, 2, 'Bob shares a public playlist',           'public',    '2026-01-13 10:00:00+00'),
  (5, 2, 'Bob followers-only thought',             'followers', '2026-01-14 10:00:00+00'),
  (6, 3, 'Carol photographs Oran at dawn',         'public',    '2026-01-15 10:00:00+00'),
  (7, 4, 'Dave on PostgreSQL triggers',            'public',    '2026-01-16 10:00:00+00'),
  (8, 5, 'Eve private travel plans',               'private',   '2026-01-17 10:00:00+00'),
  (9, 6, 'Frank street photography',               'public',    '2026-01-18 10:00:00+00');

INSERT INTO hashtags (hashtag_id, name) OVERRIDING SYSTEM VALUE VALUES
  (1, 'databases'), (2, 'photography'), (3, 'travel'), (4, 'music');

INSERT INTO post_hashtags (post_id, hashtag_id) VALUES
  (1, 1), (1, 2), (4, 4), (6, 2), (6, 3), (7, 1), (9, 2);

INSERT INTO comments (comment_id, post_id, user_id, content, created_at) OVERRIDING SYSTEM VALUE VALUES
  (1, 1, 2, 'Welcome, Alice!',         '2026-01-10 11:00:00+00'),
  (2, 1, 3, 'Nice first post',         '2026-01-10 12:00:00+00'),
  (3, 4, 1, 'Great playlist',          '2026-01-13 11:00:00+00'),
  (4, 6, 1, 'Beautiful light',         '2026-01-15 11:00:00+00'),
  (5, 6, 4, 'Which lens?',             '2026-01-15 12:00:00+00'),
  (6, 7, 3, 'Triggers are powerful',   '2026-01-16 11:00:00+00');

-- Likes go through the normal INSERT path so the trigger maintains like_count.
INSERT INTO likes (user_id, post_id, created_at) VALUES
  (2, 1, '2026-01-10 13:00:00+00'), (3, 1, '2026-01-10 13:05:00+00'), (4, 1, '2026-01-10 13:10:00+00'),
  (4, 2, '2026-01-11 13:00:00+00'),
  (1, 4, '2026-01-13 13:00:00+00'), (3, 4, '2026-01-13 13:05:00+00'),
  (1, 6, '2026-01-15 13:00:00+00'), (2, 6, '2026-01-15 13:05:00+00'),
  (4, 6, '2026-01-15 13:10:00+00'), (5, 6, '2026-01-15 13:15:00+00'),
  (1, 7, '2026-01-16 13:00:00+00'),
  (1, 9, '2026-01-18 13:00:00+00'), (4, 9, '2026-01-18 13:05:00+00');

-- Move identity sequences past the seed IDs.
DO $$
BEGIN
    PERFORM setval(pg_get_serial_sequence('users',    'user_id'),    (SELECT max(user_id)    FROM users));
    PERFORM setval(pg_get_serial_sequence('profiles', 'profile_id'), (SELECT max(profile_id) FROM profiles));
    PERFORM setval(pg_get_serial_sequence('posts',    'post_id'),    (SELECT max(post_id)    FROM posts));
    PERFORM setval(pg_get_serial_sequence('comments', 'comment_id'), (SELECT max(comment_id) FROM comments));
    PERFORM setval(pg_get_serial_sequence('hashtags', 'hashtag_id'), (SELECT max(hashtag_id) FROM hashtags));
END $$;

-- The materialized view was created empty in 06_views.sql: fill it now.
REFRESH MATERIALIZED VIEW user_engagement_summary;

COMMIT;
