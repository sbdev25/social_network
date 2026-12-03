# Performance results (fill ONLY from real EXPLAIN output)
Environment: PostgreSQL 18, container advdb-postgres, hardware: ____ ; seed: setseed(0.42)
Row counts: (paste 02_row_counts.sql output)
Parameters: author_id=____ post_id=____ (identical before/after)

| Query | Before (plan / ms, runs 1-3) | After (plan / ms, runs 1-3) | Buffers (hit/read) | Interpretation |
|---|---|---|---|---|
| B1 posts by author/date | | | | |
| B2 comments by post/date | | | | |
| B3 profiles by interest | | | | |

Index sizes: ____   Trade-offs: storage, write overhead, GIN update cost.
