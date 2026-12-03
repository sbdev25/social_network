# Component C: Performance Study Results

All numbers below come from real `EXPLAIN (ANALYZE, BUFFERS)` output saved in `before_full.txt` and `after_full.txt`, and from the timed experiments saved in `indexes_out.txt` and `write_overhead_out.txt`. Nothing is estimated or rounded in our favour. Ratios are computed from the measured times and are approximate.

## 1. Environment and data

- PostgreSQL 18.6 (standard course Docker lab), database `socialnet`.
- Generated with `01_generate_data.sql` (`setseed(0.42)`, deterministic). Counts include a few hand-written seed rows from Component A.

| Table | Rows |
| --- | --- |
| users / profiles | 10,008 / 10,008 |
| follows | 100,011 |
| posts | 1,000,009 |
| comments | 1,500,006 |
| likes | 499,997 |
| hashtags / post_hashtags | 503 / 300,007 |

Integrity checks passed: like_count mismatches = 0, self-follows = 0, 'photography' in 12.2% of profiles.

Benchmark parameters (chosen from `02_row_counts.sql`, never changed between before and after):

- `author_id = 37` (generated user, 2,310 posts)
- `post_id = 31` (1,512 comments)
- label `photography` (1,216 of 10,008 profiles)

Methodological note: a first baseline at 200,000 posts / 300,000 comments gave Seq Scans of only about 10 to 16 ms (B1 10.2 to 13.5 ms, B2 14.8 to 15.9 ms), too fast to show an index effect convincingly, so the data was scaled to 1,000,000 posts and 1,500,000 comments before the official baseline.

## 2. The three benchmark queries

- **B1:** `SELECT post_id, author_id, created_at, content FROM posts WHERE author_id = :author_id ORDER BY created_at DESC LIMIT 30;`
- **B2:** `SELECT comment_id, user_id, created_at, content FROM comments WHERE post_id = :post_id ORDER BY created_at DESC LIMIT 50;`
- **B3:** `SELECT user_id, full_name FROM profiles WHERE interests @> ARRAY['photography']::text[];`

Each query was run three times (run 1 may be cold, runs 2 and 3 are cached).

## 3. Indexes added (`04_indexes.sql`)

| Index | Definition | Size | Build time |
| --- | --- | --- | --- |
| idx_posts_author_created | posts (author_id, created_at DESC), B-tree | 30 MB | 1238.9 ms |
| idx_comments_post_created | comments (post_id, created_at DESC), B-tree | 45 MB | 1398.7 ms |
| idx_profiles_interests_gin | profiles USING GIN (interests) | 56 kB | 22.6 ms |

## 4. Before and after

### Execution time (ms)

| Query | Before (run 1 / 2 / 3) | After (run 1 / 2 / 3) | Plan before | Plan after |
| --- | --- | --- | --- | --- |
| B1 | 49.903 / 45.670 / 41.943 | 1.014 / 0.049 / 0.034 | Parallel Seq Scan on posts + top-N heapsort | Index Scan using idx_posts_author_created (no Sort) |
| B2 | 55.986 / 49.078 / 48.641 | 1.601 / 0.063 / 0.054 | Parallel Seq Scan on comments + top-N heapsort | Index Scan using idx_comments_post_created (no Sort) |
| B3 | 1.808 / 1.802 / 1.909 | 0.400 / 0.385 / 0.288 | Seq Scan on profiles | Bitmap Heap Scan + Bitmap Index Scan on GIN |

Approximate speed-up, comparing the same run number (computed from the table above): B1 about 49x (run 1) and about 1,200x (run 3); B2 about 35x (run 1) and about 900x (run 3); B3 about 4.5x (run 1) and about 6.6x (run 3). Times below 0.1 ms are sensitive to noise, so the buffer counts below are the stronger evidence.

### Rows (estimated vs actual) and buffers

| Query | Before: est. vs actual rows | Before: shared buffers (run 1) | After: est. vs actual rows | After: shared buffers (run 1 / runs 2 and 3) |
| --- | --- | --- | --- | --- |
| B1 | 805 vs 770 per worker (3 loops, 2,310 rows in total) | hit=1837 read=19562 | 2033 vs 30 (LIMIT stops the scan) | hit=9 read=27 / hit=33 |
| B2 | 625 vs 504 per worker (3 loops, 1,512 rows in total) | hit=8999 read=14144 | 1850 vs 50 (LIMIT stops the scan) | read=53 / hit=53 |
| B3 | 1216 vs 1216 | hit=168 | 1216 vs 1216 | hit=171 (index 3, heap 168) |

Before, B1 removed 332,566 rows by filter in each of 3 processes (about 1 million rows read to keep 2,310), and B2 removed 499,498 per process. After, each reads tens of pages. Before, buffer reads in runs 2 and 3 changed slightly (for example B1 read=19280 then 18998) because part of the table stays in shared buffers between runs.

## 5. Interpretation

- **Composite B-tree (B1, B2).** Equality on the first column locates the author or post, and `created_at DESC` as the second column returns rows already in the requested order, so the `Sort` node disappears and `LIMIT` stops after 30 or 50 index entries.
- **Cold vs cached.** Run 1 reads index and heap pages from outside shared buffers (B1 read=27, B2 read=53), which is why it is about 1 ms. Runs 2 and 3 are fully cached (hit only).
- **GIN (B3).** A B-tree cannot serve the array containment operator `@>`, so GIN is used. The planner chose a Bitmap Heap Scan even though 12.2% of rows match. The index scan reads only 3 buffers, but the heap scan still visits 168 pages (about the whole 168-page table) because matching rows are spread across all pages. The absolute gain is small (about 1.5 ms) because the table is small; the main benefit here is that the filter is not evaluated on every row. A rarer label would show a larger relative gain, but it was not tested, so no such claim is made.
- **Parallelism.** The baseline plans for B1 and B2 use 2 parallel workers, so the wall-clock time (about 42 to 56 ms) is lower than the total work.

## 6. Trade-offs

### Storage (total relation size including indexes, from the end of `before_full.txt` and `after_full.txt`)

| Table | Before | After | Difference |
| --- | --- | --- | --- |
| posts | 210 MB | 240 MB | +30 MB |
| comments | 212 MB | 258 MB | +46 MB |
| profiles | 1864 kB | 1920 kB | +56 kB |

Roughly +14% for posts and +22% for comments (approximate, from rounded sizes). The GIN index is only 56 kB here because the table is small and the 20 distinct labels are each stored once with a compressed list of row pointers. This size must not be generalised: GIN indexes are often larger and slower to update than B-trees on other data.

### Write cost (`06_write_overhead.sql`)

Each scenario inserted 100,000 copies of existing rows inside a transaction that was rolled back; the "without" scenarios dropped the index inside the same transaction (DROP INDEX is transactional, so the index came back after ROLLBACK, and all three indexes were verified present afterwards). The script was run twice; each run has two rounds per scenario. Times in ms:

| Table | With index | Without index |
| --- | --- | --- |
| posts, execution A | 2378.9, 2124.5 | 1071.9, 1238.1 |
| posts, execution B | 1914.4, 1805.7 | 1230.8, 1176.3 |
| comments, execution A | 7975.1, 3314.7 | 2474.9, 2799.4 |
| comments, execution B | 6258.8, 3108.1 | 2385.5, 2287.1 |

- posts: mean about 2,056 ms with the index and about 1,179 ms without, so inserts were about 1.7x slower (per-round ratio between about 1.5x and 2.2x).
- comments: mean about 5,164 ms with the index and about 2,487 ms without, so about 2.1x slower on average, but the first round of each execution was much slower than the second (7,975 and 6,259 ms vs about 3,100 to 3,300 ms), so the per-round ratio ranges from about 1.2x to 3.2x. The cause was not investigated (a cold index cache is plausible but unverified); all rounds are shown rather than selecting the best ones.
- Only the output of execution B was saved in `write_overhead_out.txt`; execution A was copied from the console.
- Not measured: UPDATE and DELETE cost, and the maintenance cost of the GIN index on writes. These are discussed theoretically only.
- Side effects: the rolled-back inserts left dead tuples, so table and index sizes measured after this experiment are inflated (for example the posts index grew from 30 MB to 48 to 57 MB). Storage figures above therefore come from the build and from before/after the index creation, not from after this experiment.

### Selectivity

An index is not always chosen: when a predicate matches a large part of the table, the planner correctly prefers a sequential scan. B3 at 12.2% still uses the GIN index in a bitmap plan, and the plan reads nearly the whole heap, which shows the limit of the benefit at this selectivity.
