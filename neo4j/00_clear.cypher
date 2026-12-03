// Rebuild from scratch (PostgreSQL stays the source of truth)
MATCH (n) DETACH DELETE n;
