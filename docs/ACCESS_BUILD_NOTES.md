# Access Build Notes and SQL Dialect Findings
**Professional Tennis Analytics Database · CSC 5023 · Virginia Borja**
Built 2026-09-28 · `data/TennisAnalytics.accdb` (13.4 MB)

These are findings from actually building the database, not predictions. They feed
Part 1 Section 2 (User Guide) and the Access-vs-Oracle discussion.

---

## 1. What was built

| Object | Count |
|---|---|
| Tables | 13 |
| Relationships with referential integrity | 16 |
| CHECK constraints | 14 |
| Saved queries | 15 |
| Rows loaded | 191,411 |

| Table | Rows |
|---|---|
| TOURS | 2 |
| COUNTRIES | 74 |
| SURFACES | 3 |
| ROUNDS | 8 |
| TOURNAMENT_CATEGORIES | 5 |
| PLAYERS | 732 |
| TOURNAMENTS | 108 |
| TOURNAMENT_EDITIONS | 621 |
| TOURNAMENT_ENTRIES | 25,422 |
| MATCHES | 24,880 |
| MATCH_SETS | 64,792 |
| MATCH_STATS | 49,472 |
| RANKINGS | 25,386 |

Build is fully reproducible: `schema/access/build_access_db.ps1` drops and rebuilds the
database from `data/processed/*.csv` in about 25 seconds.

---

## 2. Finding: Access *does* support real CHECK constraints — but only through DDL

The common claim is that Access offers only "Validation Rules" in the table designer.
That is true of the GUI. All **14 of 14** CHECK constraints were accepted when the DDL
was executed through the ACE OLEDB provider:

```sql
ALTER TABLE MATCHES ADD CONSTRAINT CK_MATCHES_DIFFERENT_PLAYERS
  CHECK (WinnerID <> LoserID);
```

Including multi-column and NULL-aware predicates:

```sql
ALTER TABLE MATCH_STATS ADD CONSTRAINT CK_STATS_FIRSTSERVE
  CHECK (FirstServesIn IS NULL OR ServePoints IS NULL OR FirstServesIn <= ServePoints);
```

**Consequence for the report:** the Access and Oracle schemas are closer than expected.
The difference is not capability but *discoverability* — these constraints are invisible
in the Access UI and can only be inspected by querying the system catalog. Relevant to
Ramakrishnan Ch. 3 (integrity constraints over relations).

---

## 3. Finding: three genuine Access SQL limitations

Each of these broke a query that is valid ANSI SQL and valid Oracle. Five of fifteen
queries failed on the first build; all three causes are worth citing.

### 3.1 `COUNT(DISTINCT x)` is not supported

```sql
-- Oracle: fine.  Access: "Syntax error (missing operator)"
SELECT c.CountryName, COUNT(DISTINCT p.PlayerID) AS Players ...
```

The Access engine supports `SELECT DISTINCT` but not `COUNT(DISTINCT column)`.

**Workaround used:** decompose into two stacked queries. `qryPlayerRecordByCountry`
aggregates to one row per player, then `qryCountrySuccess` aggregates that to one row
per country, where a plain `COUNT(*)` now means "number of players."

Same pattern for `qryMultiSurfaceChampions` via `qryTitlesByPlayerSurface`.

This is a good demonstration point: the workaround is not a hack, it is query
decomposition, and it makes the intermediate result reusable.

### 3.2 Multi-table joins require explicit nesting parentheses

Access will not parse a flat chain of joins. For *n* tables it needs *n − 2* opening
parentheses before the first table:

```sql
-- Access
FROM (((((MATCHES AS m
      INNER JOIN ROUNDS AS r ON m.RoundID = r.RoundID)
      INNER JOIN TOURNAMENT_EDITIONS AS e ON m.EditionID = e.EditionID)
      INNER JOIN TOURNAMENTS AS t ON e.TournamentID = t.TournamentID)
      INNER JOIN TOURNAMENT_CATEGORIES AS cat ON e.CategoryID = cat.CategoryID)
      INNER JOIN SURFACES AS s ON e.SurfaceID = s.SurfaceID)
      INNER JOIN PLAYERS AS p ON m.WinnerID = p.PlayerID
```

Oracle accepts the same joins with no parentheses at all. With a 13-table schema this
is the single most frequent porting edit.

### 3.3 `OR` is not allowed inside a join condition

```sql
-- Access: "JOIN expression not supported"
INNER JOIN MATCHES AS m
  ON m.EditionID = b.EditionID
 AND (m.WinnerID = b.PlayerID OR m.LoserID = b.PlayerID)
```

**Workaround used:** the `qryMatchParticipants` union query already normalises each
match into two participant rows, so the join becomes a plain equality. The limitation
pushed the design toward a cleaner abstraction than the original query.

### 3.4 Other differences confirmed in passing

| Feature | Oracle | Access |
|---|---|---|
| Conditional expression | `CASE WHEN` | `IIF()` / `Switch()` |
| String concatenation | `\|\|` | `&` |
| Row limiting | `FETCH FIRST n ROWS` / `ROWNUM` | `TOP n` (returns ties) |
| NULL substitution | `NVL` / `COALESCE` | `Nz` |
| Common table expressions | Yes | **No** — use stacked saved queries |
| Window functions | Yes | **No** — use correlated subqueries |
| `FULL OUTER JOIN` | Yes | **No** |
| Parameters | Bind variables | `PARAMETERS` clause, prompts the user |

The `PARAMETERS` clause is worth demonstrating live — `qryHeadToHead` prompts for two
player names and returns every meeting between them.

---

## 4. Loading approach and why it matters for portability

Data is loaded with one `INSERT INTO ... SELECT ... FROM [Text;HDR=YES;DATABASE=...]`
per table against the Access text driver, governed by a generated `schema.ini` that
declares column types explicitly (the driver otherwise guesses them from the first rows
and gets nullable numeric columns wrong).

Two deliberate decisions:

1. **Surrogate keys are assigned in the ETL, not by the database.** No `AutoNumber`, no
   Oracle identity column or sequence. Both databases therefore contain byte-identical
   key values, which is what makes cross-platform result comparison meaningful. This is
   the single most important portability decision in the project.
2. **Dates are imported as text and converted with `DateSerial`**, so the load does not
   depend on the machine's regional date format:
   ```sql
   DateSerial(CLNG(LEFT(StartDate,4)), CLNG(MID(StartDate,6,2)), CLNG(RIGHT(StartDate,2)))
   ```

---

## 5. Verification

Queries whose answers are independently checkable were run against the loaded database.

| Check | Result | Correct? |
|---|---|---|
| Wimbledon champions 2015–2024 | Djokovic ×5, Murray, Federer, Alcaraz ×2; 2020 absent | Yes — 2020 was cancelled |
| Grand Slam titles in window | Djokovic 17, Nadal 8, Alcaraz 4, Federer 3 | Yes |
| Total Grand Slam finals | 39 | Yes — 40 minus cancelled 2020 Wimbledon |
| Best clay win % (≥100 matches) | Nadal 85.9% | Yes |
| Highest average aces | Karlovic 22.2, Isner 21.5, Opelka 17.7 | Yes |
| Career win % (≥200 matches) | Djokovic 86.6% | Yes |
| Alcaraz 2024 majors (derived) | AO QF, RG Champion, Wimbledon Champion, US Open R64 | Yes |
| Editions per season | 66, 66, 67, 67, 66, **32**, 61, 68, 65, 63 | Yes — 2020 COVID |

The Alcaraz row is the one to show in the presentation: none of those results are
stored anywhere. `qryPlayerTournamentResult` derives each finishing round from the
individual match records, which is the thesis of the whole project.

---

## 6. Data decisions made during the build

| Decision | Reason |
|---|---|
| Excluded Davis Cup, Olympics, legacy `A` events | Team formats and no ranking points; complicate round derivation |
| Excluded Next Gen ATP Finals | Exhibition with first-to-four-games sets and a 3rd/4th playoff |
| Merged 7 tournament name variants | `ATP Finals` / `Tour Finals` / `ATP Tour Finals` were one event under three names; also Rio, Winston-Salem, Nur-Sultan→Astana, New York, Adelaide |
| `EditionYear` taken from the source tournament id, not the start date | The 2019 season opened 2018-12-31; deriving the year from the date filed Brisbane, Doha and Pune under 2018 twice and broke `UNIQUE(TournamentID, EditionYear)` |
| Two impossible stat values set to NULL | Source errors: 51 first serves in from 47 points; 13 break points saved from 1 faced |

All are reproducible in `etl/build_dataset.py` and reported by `etl/validate_dataset.py`.

---

## 7. Still to do in Access

- Forms: player search / profile, tournament information, match data entry
- Reports: career summary, tournament results, ranking points leaders, surface performance
- Grand Slam prize pools (40 hand-entered values, with currency)
- Relationships window layout (relationships exist and are enforced; the diagram needs
  arranging for the screenshot)
