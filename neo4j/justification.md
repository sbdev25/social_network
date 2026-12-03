# Why Neo4j for the follow graph

**Access pattern.** The social network repeatedly asks questions about relationships between users: who a given user follows, who follows them, which users follow the same accounts, which accounts should be recommended from the follows of the people a user already follows, and whether (and through how many hops) one user can reach another by following. These are not questions about the content of a single row; they are questions about how rows connect, often across two or more hops.

**Why Neo4j fits.** In Neo4j each user is a node and each follow is a directed `FOLLOWS` relationship stored as a first-class link between two nodes. Traversal is the basic operation of the engine, and Cypher expresses it as a pattern that reads like the question itself, for example `(me)-[:FOLLOWS]->(friend)-[:FOLLOWS]->(candidate)` for recommendations, or `shortestPath((a)-[:FOLLOWS*..6]->(b))` for the shortest chain of follows. Adding a hop means extending the pattern, not adding another join.

**What PostgreSQL can still do.** PostgreSQL remains the source of truth and stores every follow as a row in `follows`. It can answer all of the queries above with joins and `WITH RECURSIVE`, so this project does not claim that PostgreSQL is incapable of graph-like queries, nor that Neo4j is faster in general.

**What we would lose by keeping this workload only in PostgreSQL.** Each extra hop becomes another self-join of `follows`, and path exploration with a depth limit needs a recursive query that is longer and harder to read and maintain. The intent of the query (who is reachable from whom) is buried in join conditions instead of being visible in the pattern, and graph-style questions such as shortest path are less direct to express.

**Trade-offs of a second database.** Adding Neo4j means one more service to run, a duplicated projection of the follow data, and the possibility that the graph lags behind PostgreSQL. To keep this under control, PostgreSQL is the only place where follows are written; Neo4j is rebuilt from it with a repeatable export and `LOAD CSV` import (`MERGE` makes re-runs safe) and is refreshed by re-running that import after the data changes. Follow changes are never written independently to both systems.

**Why not MongoDB or Cassandra.** The dominant NoSQL workload here is relationship traversal. It is not retrieval of nested documents, which is where MongoDB shines, nor high-volume writes to wide, partitioned rows, which is where Cassandra shines.

*Definitions used in the queries:* two users have a mutual connection (Q3) when they follow the same account; the recommendation in Q4 is a simple second-degree heuristic, not machine learning; the path in Q5 is directed and limited to six hops, and returns no row when no such path exists.
