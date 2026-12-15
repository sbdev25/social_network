// Parameters in cypher-shell, e.g.:  :param userId => 101   :param sourceId => 101   :param targetId => 205

// Q1 (Soheib): Who does this user follow? -> followed users (outgoing edges)
MATCH (me:User {user_id: $userId})-[:FOLLOWS]->(target:User)
RETURN target.user_id AS user_id, target.username AS username
ORDER BY username;

// Q2: Who follows this user? -> followers (incoming edges)
MATCH (follower:User)-[:FOLLOWS]->(target:User {user_id: $userId})
RETURN follower.user_id AS user_id, follower.username AS username
ORDER BY username;

// Q3: Mutual connections = users who follow at least one account I also follow; ranked by shared followees
MATCH (me:User {user_id: $userId})-[:FOLLOWS]->(common:User)<-[:FOLLOWS]-(other:User)
WHERE other.user_id <> me.user_id
RETURN other.user_id AS other_user_id, other.username AS other_username,
       collect(common.username) AS common_followees, count(common) AS shared_count
ORDER BY shared_count DESC, other_username
LIMIT 20;

// Q4 (Soheib): Who should I follow? -> accounts followed by people I follow, excluding me and already-followed
MATCH (me:User {user_id: $userId})-[:FOLLOWS]->(friend:User)-[:FOLLOWS]->(candidate:User)
WHERE candidate.user_id <> me.user_id AND NOT (me)-[:FOLLOWS]->(candidate)
RETURN candidate.user_id AS suggested_user_id, candidate.username AS suggested_username,
       count(DISTINCT friend) AS mutual_following_paths
ORDER BY mutual_following_paths DESC, suggested_username
LIMIT 10;

// Q5: Shortest directed follow path (max 6 hops); no row if unreachable
MATCH (source:User {user_id: $sourceId}), (target:User {user_id: $targetId})
MATCH p = shortestPath((source)-[:FOLLOWS*..6]->(target))
RETURN [n IN nodes(p) | n.username] AS path, length(p) AS hops;

// Q6 (optional, demo): most-followed users
MATCH (:User)-[:FOLLOWS]->(u:User)
RETURN u.user_id, u.username, count(*) AS follower_count
ORDER BY follower_count DESC LIMIT 10;
