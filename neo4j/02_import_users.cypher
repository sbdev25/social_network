// Requires users.csv in Neo4j's import directory
LOAD CSV WITH HEADERS FROM 'file:///users.csv' AS row
MERGE (u:User {user_id: toInteger(row.user_id)})
SET u.username = row.username, u.status = row.status;
