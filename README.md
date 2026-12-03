# Polyglot Social Network: Component A (PostgreSQL core)

Advanced Databases (UEF11), Université Constantine 2, 2026/2027.
PostgreSQL is the transactional source of truth; Neo4j (Component B) receives a
projection of `users` and `follows`; Component C benchmarks this same database.

## Requirements
- Docker Desktop running, and the course lab (`advdb-lab`) with the `postgres` service
  (PostgreSQL 18, container `advdb-postgres`, user `student`, compose profile `sql`).
- No service is added to the lab; we only create one extra database, `socialnet`.

## Clean rebuild (one command)
Windows PowerShell, from the project root:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\rebuild.ps1
```

Linux / macOS / Git Bash (lab container already running):

```bash
bash scripts/rebuild.sh
```

What it does: starts the lab PostgreSQL, drops and recreates `socialnet` (the lab
volume and other databases are untouched), runs the scripts below in order, loads the
reference data, refreshes the materialized view and runs the full test suite.

| Order | File | Content |
| :-- | :-- | :-- |
| 1 | `postgres/01_types.sql` | `geo_location` composite type + validator |
| 2 | `postgres/02_schema.sql` | 8 tables, PK/FK/CHECK/UNIQUE (no performance indexes) |
| 3 | `postgres/03_functions.sql` | `can_view_post`, `get_post_engagement`, trigger function |
| 4 | `postgres/04_triggers.sql` | `like_count` triggers on `likes` |
| 5 | `postgres/05_procedures.sql` | `like_post` procedure |
| 6 | `postgres/06_views.sql` | `public_post_feed`, `user_engagement_summary` |
| 7 | `postgres/07_security.sql` | roles, GRANT/REVOKE, RLS on `posts` |
| 8 | `postgres/seeds/01_reference_data.sql` | deterministic reference data |

## Tests
```powershell
powershell -ExecutionPolicy Bypass -File scripts\run_tests.ps1
```
Runs `tests/step1..7_check.sql`, `tests/verify.sql` and `tests/concurrency_test.sh`
(two overlapping sessions plus a pgbench stress run). Expected result: `ALL TESTS PASSED`.

## Manual connection
```powershell
docker exec -it advdb-postgres psql -U student -d socialnet
```
Act as an application user (the owner and superusers bypass RLS):
```sql
SET ROLE social_write;          -- or social_read / social_admin
SET app.user_id = '2';          -- who is acting (bob)
SELECT post_id, visibility FROM posts;
CALL like_post(2, 1);
RESET ROLE;
```

## Notes for Components B and C
- `follows.follower_id -> follows.followed_id` means "follower FOLLOWS followed";
  Neo4j mapping: `(follower:User)-[:FOLLOWS]->(followed:User)`.
- Bulk load as the owner (`student`). `posts.like_count` is maintained by a trigger on
  `likes`; if you disable it for speed, recompute the counters afterwards:
  `UPDATE posts p SET like_count = COALESCE(l.c,0) FROM (SELECT post_id, count(*) c FROM likes GROUP BY post_id) l WHERE l.post_id = p.post_id;`
  (and set 0 for posts without likes).
- After a bulk load run `ANALYZE;` and `REFRESH MATERIALIZED VIEW user_engagement_summary;`.
- Capture baseline `EXPLAIN` plans before adding indexes (Component C owns them).
- `tests/verify.sql` section C skips itself once the database holds more than the
  reference data; the invariant checks (section B) stay valid at any volume.

## Deviations from the course lab, stated openly
- Dedicated database `socialnet` instead of the shared `advdb`; rebuild = drop/recreate
  that database, not `docker compose down -v` (which would erase other chapters' data).
- `NOT NULL` added on `status`, `visibility`, `author_id`, `content` (a CHECK on a
  nullable column lets NULL through); defaults `status='active'`, `visibility='public'`.

## Entity-relationship diagram

```mermaid
erDiagram
    users ||--o| profiles : "has (1:1)"
    users ||--o{ posts : writes
    users ||--o{ comments : writes
    users ||--o{ likes : gives
    users ||--o{ follows : "follower_id"
    users ||--o{ follows : "followed_id"
    posts ||--o{ comments : has
    posts ||--o{ likes : receives
    posts ||--o{ post_hashtags : tagged
    hashtags ||--o{ post_hashtags : used_in

    users {
        bigint user_id PK
        varchar username UK
        varchar email UK
        text password_hash
        varchar status
        timestamptz created_at
    }
    profiles {
        bigint profile_id PK
        bigint user_id FK
        text full_name
        text bio
        geo_location location
        text_array interests
    }
    posts {
        bigint post_id PK
        bigint author_id FK
        text content
        varchar visibility
        timestamptz created_at
        int like_count
    }
    comments {
        bigint comment_id PK
        bigint post_id FK
        bigint user_id FK
        text content
        timestamptz created_at
    }
    likes {
        bigint user_id PK, FK
        bigint post_id PK, FK
        timestamptz created_at
    }
    follows {
        bigint follower_id PK, FK
        bigint followed_id PK, FK
        timestamptz created_at
    }
    hashtags {
        bigint hashtag_id PK
        varchar name UK
    }
    post_hashtags {
        bigint post_id PK, FK
        bigint hashtag_id PK, FK
    }
```

`follows.follower_id -> follows.followed_id` means "follower FOLLOWS followed".
