// Hand-check against Member 1's seed data (alice, bob, ...). Generated users never touch seed users.
// Expected: bob, carol
MATCH (:User {username:'alice'})-[:FOLLOWS]->(t:User) RETURN t.username AS alice_follows ORDER BY alice_follows;

// Expected: dave, frank, grace
MATCH (f:User)-[:FOLLOWS]->(:User {username:'alice'}) RETURN f.username AS followers_of_alice ORDER BY followers_of_alice;

// Expected: dave (2 paths), eve (1 path)
MATCH (me:User {username:'alice'})-[:FOLLOWS]->(friend:User)-[:FOLLOWS]->(c:User)
WHERE c <> me AND NOT (me)-[:FOLLOWS]->(c)
RETURN c.username AS suggested, count(DISTINCT friend) AS mutual_following_paths
ORDER BY mutual_following_paths DESC, suggested LIMIT 10;

// Expected: [alice, carol, eve, frank], 3 hops
MATCH (a:User {username:'alice'}), (b:User {username:'frank'})
MATCH p = shortestPath((a)-[:FOLLOWS*..6]->(b))
RETURN [n IN nodes(p) | n.username] AS path, length(p) AS hops;
