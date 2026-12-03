-- Writes CSVs INSIDE the postgres container (/tmp), then you docker cp them out (see README).
\copy (SELECT user_id, username, status FROM users ORDER BY user_id) TO '/tmp/users.csv' WITH CSV HEADER
\copy (SELECT follower_id, followed_id, to_char(created_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS"Z"') AS created_at FROM follows ORDER BY follower_id, followed_id) TO '/tmp/follows.csv' WITH CSV HEADER
