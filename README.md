# Professional Tennis Analytics Database

A relational database for professional tennis analytics — players, tournaments, matches and statistics — built for ATP data first, with a schema designed so WTA data can be added later.

The same logical model is implemented twice, in **MySQL 8.0** and **Microsoft Access**, and loaded from the same generated CSVs with the same surrogate keys. That makes "same query, same answer on both platforms" a real portability test rather than a coincidence — and the places where the two dialects *diverge* are the project's main finding.

---

## Tech

| | |
|---|---|
| **Databases** | MySQL 8.0.44 Community Server · Microsoft Access (`.accdb`) |
| **Languages** | SQL (DDL, DML, views), Python 3 (ETL), PowerShell (Access build + parity harness) |
| **Schema** | 13 tables · 16 foreign keys · 14 `CHECK` constraints · 16 analytical views |
| **Data** | ATP singles, 2015–2024 — 24,880 matches, 732 players, 621 tournament editions, 74 countries |

---

## Schema overview

Thirteen tables in three layers. Every primary key is a **surrogate integer assigned by the ETL**, never the source's own identifier; source IDs are kept alongside in a traceability column with a uniqueness constraint. That one decision is what makes adding WTA data safe later — `TOURS` already carries both `ATP` and `WTA` rows, and `UNIQUE (TourID, SourcePlayerID)` means the two tours' player IDs can never collide.

**Lookup tables** — `TOURS`, `COUNTRIES`, `SURFACES`, `ROUNDS`, `TOURNAMENT_CATEGORIES`

**Entities**

- `PLAYERS` — → `TOURS`, → `COUNTRIES`. Unique on `(TourID, SourcePlayerID)`.
- `TOURNAMENTS` — → `TOURS`. Unique on `(TourID, TournamentName)`.
- `TOURNAMENT_EDITIONS` — one row per tournament per year. → `TOURNAMENTS`, → `SURFACES`, → `TOURNAMENT_CATEGORIES`.

**Associative**

- `TOURNAMENT_ENTRIES` — composite PK `(EditionID, PlayerID)`; resolves the many-to-many between players and tournament editions, carrying seed and entry type.

**Facts**

- `MATCHES` — → `TOURNAMENT_EDITIONS`, → `ROUNDS`, and **twice** → `PLAYERS` as `WinnerID` and `LoserID`, with `CHECK (WinnerID <> LoserID)`.
- `MATCH_SETS` — composite PK `(MatchID, SetNumber)`; set-by-set scoreline.
- `MATCH_STATS` — composite PK `(MatchID, PlayerID)`; serve and break-point statistics, two rows per match.
- `RANKINGS` — composite PK `(PlayerID, RankingDate)`; ranking position and points over time.

```
TOURS ──┬─< PLAYERS >──── COUNTRIES
        │      │  │
        │      │  └──────────────────────┐
        └─< TOURNAMENTS                  │
               │                         │
               └─< TOURNAMENT_EDITIONS   │
                      │   │   │          │
          SURFACES ───┘   │   └── TOURNAMENT_CATEGORIES
                          │                │
                          ├─< TOURNAMENT_ENTRIES >──┤
                          │                         │
                          └─< MATCHES >─────────────┘
                                 │   └──< ROUNDS
                                 ├─< MATCH_SETS
                                 └─< MATCH_STATS >── PLAYERS
                                     RANKINGS >───── PLAYERS
```

Child rows cascade on delete where they are meaningless without their parent (`MATCH_SETS`, `MATCH_STATS`, `TOURNAMENT_ENTRIES`, `RANKINGS`); lookups restrict.

### The `qryMatchParticipants` pattern

`MATCHES` stores a winner and a loser, which makes "every match this player appeared in" awkward. One view fixes it for everything downstream:

```sql
SELECT MatchID, EditionID, RoundID, WinnerID AS PlayerID, LoserID AS OpponentID, 1 AS IsWin FROM MATCHES
UNION ALL
SELECT MatchID, EditionID, RoundID, LoserID AS PlayerID, WinnerID AS OpponentID, 0 AS IsWin FROM MATCHES;
```

Two rows per match, one per participant. `SUM(IsWin)` then gives wins and `COUNT(*) - SUM(IsWin)` gives losses anywhere a player is grouped.

---

## Example queries

Full definitions in [`queries/03_views.sql`](queries/03_views.sql); the demo script is [`queries/DEMO_MySQL.sql`](queries/DEMO_MySQL.sql).

**1. Career win–loss record** — pivots each match into two participant rows, so wins and losses fall out of one `GROUP BY`; filtered to players with a real sample.

```sql
SELECT FullName, MatchesPlayed, Wins, Losses, WinPct
FROM qryPlayerCareerRecord
ORDER BY WinPct DESC
LIMIT 10;
```

**2. Champions by tournament and year** — a seven-table join that finds the winner of the final (`RoundCode = 'F'`) for every edition.

```sql
SELECT EditionYear, Champion
FROM qryTournamentChampions
WHERE TournamentName = 'Wimbledon'
ORDER BY EditionYear;
```

**3. Players who have won titles on more than one surface** — `COUNT(DISTINCT …)` with a `HAVING` filter; a versatility measure rather than a volume one.

```sql
SELECT FullName, SurfacesWonOn, Titles
FROM qryMultiSurfaceChampions
ORDER BY SurfacesWonOn DESC, Titles DESC;
```

**4. Head-to-head between two players** — reads both directions of the rivalry out of `MATCHES`, which stores only winner and loser.

```sql
SELECT EditionYear, TournamentName, SurfaceName, RoundName, Winner, ScoreText
FROM qryHeadToHead
WHERE (Winner = 'Novak Djokovic' AND Loser = 'Rafael Nadal')
   OR (Winner = 'Rafael Nadal'   AND Loser = 'Novak Djokovic')
ORDER BY EditionYear;
```

**5. Serve effectiveness** — aggregates `MATCH_STATS` into first-serve and break-point-saved percentages, computing the rates from summed totals rather than averaging per-match percentages.

```sql
SELECT FullName, AvgAces, AvgDoubleFaults, FirstServePct, BreakPointsSavedPct
FROM qryServeSummary
ORDER BY FirstServePct DESC
LIMIT 10;
```

**6. Comeback wins** — joins `MATCH_SETS` back to `MATCHES` to count completed matches won after dropping the first set.

```sql
SELECT FullName, WinsAfterLosingFirstSet
FROM qryComebackWins
ORDER BY WinsAfterLosingFirstSet DESC
LIMIT 10;
```

---

## Portability findings

Building the same model on both platforms surfaced concrete dialect differences, each noted inline in `queries/03_views.sql`:

| Construct | Microsoft Access | MySQL 8.0 |
|---|---|---|
| Conditional | `IIF(cond, a, b)` | `CASE WHEN cond THEN a ELSE b END` |
| String concatenation | `&` | `CONCAT()` — `\|\|` means `OR` in MySQL unless `PIPES_AS_CONCAT` is set |
| `COUNT(DISTINCT x)` | **not supported** — needs two stacked queries | supported |
| Multi-table joins | requires explicit nested parentheses | none needed |
| Parameterised queries | `PARAMETERS` clause, prompts the user | views cannot take parameters; filter moves to the calling query |
| Identifier case | preserved (`qryMatchParticipants`) | folded to lowercase — **breaks applications on migration** |

---

## Data source & license

Raw match and player data comes from **TML-Database (TennisMyLife)** — <https://github.com/Tennismylife/TML-Database> · <https://stats.tennismylife.org/tennis-match-database>

The 50-column season format follows Jeff Sackmann's `tennis_atp` layout plus an `indoor` flag and finer category codes. Sackmann's `tennis_atp` and `tennis_wta` repositories were removed from GitHub (verified via the GitHub API, 2026-09-09), so TML-Database — which its own README describes as "Based on Jeff Sackmann's work" — was selected as a live, maintained replacement. Kaggle ATP datasets were rejected as re-uploads with less clear provenance. The full source evaluation is in [`docs/PHASE1_DESIGN.md`](docs/PHASE1_DESIGN.md) §G.

### Terms of use

**Read this before reusing the data.** As of 2026-11-30 the TML-Database repository carries **no license file** — the GitHub API reports `license: null`. Its terms exist only as prose in the README:

- "The datasets are provided for personal, educational and non-commercial research use."
- "Redistribution or resale of the raw database is not authorized by these public terms."
- "No commercial use is authorized by these public terms." Commercial use "requires prior express written permission from TennisMyLife".
- Users are asked to "acknowledge the sources of the data".

Current terms are published at <https://stats.tennismylife.org/tennis-match-database#usage-terms>.

Accordingly, **no source-derived data is published in this repository** — neither the raw season files nor any table built from them. `etl/build_dataset.py` expects you to download the season files yourself from the link above.

The only data committed here is the set of generic lookup tables the schema depends on — `TOURS`, `COUNTRIES`, `SURFACES`, `ROUNDS` and `TOURNAMENT_CATEGORIES` — which are coded vocabularies (surface names, round ordering, IOC country codes) rather than match data. Everything else, including `PLAYERS`, `TOURNAMENTS`, `TOURNAMENT_EDITIONS` and all the fact tables, is regenerated locally by the ETL. See [`data/README.md`](data/README.md) for the full rebuild procedure.

### Attribution

> Match and player data: **TML-Database** by TennisMyLife (in partnership with CanalTenis), collected per its README from "the ATP official website, newspapers, blogs, and other tennis stats sites". Column format derived from **Jeff Sackmann's `tennis_atp`** (Creative Commons Attribution-NonCommercial-ShareAlike). TML's README notes that "separate third-party rights may apply."

The code, schema, queries and documentation in this repository are the author's own coursework. The data is not, and is redistributed only in the derived form described above.

---

## ER Diagram

![ER Diagram](docs/er-diagram.png)

All thirteen tables with their columns, primary keys, foreign keys and delete rules. Dashed connectors are `ON DELETE CASCADE`; the crow's foot marks the many side. Also available as [`docs/er-diagram.svg`](docs/er-diagram.svg) for a scalable version.

The diagram is **generated from the DDL**, not drawn by hand — [`tools/generate_er_diagram.py`](tools/generate_er_diagram.py) parses `schema/mysql/01_schema.sql` and renders it, so it cannot drift out of sync with the schema. Regenerate after any schema change:

```powershell
python tools/generate_er_diagram.py
```

---

## Repository layout

```
schema/
  mysql/    00_setup_user.sql   database + local app user
            01_schema.sql       13 tables, keys, CHECK constraints
  access/   build_access_db.ps1 builds the .accdb: tables → PKs → FKs → constraints → load → saved queries
            verify_access_db.ps1
data/
  reference/  generic lookup tables only (TOURS, COUNTRIES, SURFACES, ROUNDS,
              TOURNAMENT_CATEGORIES) — match data is not redistributed; see data/README.md
  load/       02_load.sql        LOAD DATA INFILE, parent-first so a clean load proves referential integrity
  schema.ini  column types for the Access text import driver
queries/      03_views.sql  16 analytical views · DEMO_MySQL.sql  presentation walkthrough
etl/          build_dataset.py  raw → normalised CSVs · validate_dataset.py
docs/         design, build notes, schema reference, ER diagram, write-ups
tools/        ER diagram generator, parity harness, setup helpers
```

### Rebuilding

```sql
-- MySQL
SOURCE schema/mysql/00_setup_user.sql;   -- set your own password first
SOURCE schema/mysql/01_schema.sql;
SOURCE data/load/02_load.sql;            -- needs the full CSVs; see data/README.md
SOURCE queries/03_views.sql;
```

```powershell
# Microsoft Access
powershell -ExecutionPolicy Bypass -File schema\access\build_access_db.ps1
```

Step 3 needs the full CSVs, which are **not committed** — the match data is licensed for non-commercial use and may not be redistributed, and the built `.accdb` and MySQL dump are large and regenerable besides. Download the season files from [TML-Database](https://github.com/Tennismylife/TML-Database) into `data/raw/`, then:

```powershell
python etl/build_dataset.py      # writes all 13 tables to data/processed/
python etl/validate_dataset.py   # row counts and referential integrity checks
```

Full procedure in [`data/README.md`](data/README.md).

---

Final project for CSC 5023 Advanced Database Systems, Palm Beach Atlantic University (Fall 2026).
