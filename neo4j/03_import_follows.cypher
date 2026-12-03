// Direction: follower -[:FOLLOWS]-> followed (never reversed)
LOAD CSV WITH HEADERS FROM 'file:///follows.csv' AS row
MATCH (a:User {user_id: toInteger(row.follower_id)})
MATCH (b:User {user_id: toInteger(row.followed_id)})
MERGE (a)-[r:FOLLOWS]->(b)
SET r.created_at = datetime(row.created_at);
