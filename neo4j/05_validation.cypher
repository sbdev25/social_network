// Compare with PostgreSQL: SELECT count(*) FROM users;  SELECT count(*) FROM follows;
MATCH (u:User) RETURN count(u) AS user_nodes;
MATCH ()-[r:FOLLOWS]->() RETURN count(r) AS follows_rels;
// duplicate logical edges (expect 0)
MATCH (a:User)-[r:FOLLOWS]->(b:User) WITH a, b, count(r) AS c WHERE c > 1 RETURN count(*) AS duplicate_edges;
// self loops (expect 0)
MATCH (a:User)-[:FOLLOWS]->(a) RETURN count(*) AS self_loops;
// duplicate user_ids (expect 0)
MATCH (u:User) WITH u.user_id AS id, count(*) AS c WHERE c > 1 RETURN count(*) AS duplicate_users;
