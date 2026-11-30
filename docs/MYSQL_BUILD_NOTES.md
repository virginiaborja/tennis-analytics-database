# MySQL Build Notes and Cross-Platform Parity
**Professional Tennis Analytics Database · CSC 5023 · Virginia Borja**
Built 2026-09-30 · MySQL 8.0.44 Community Server · schema `tennis_analytics`

---

## 1. Why MySQL rather than Oracle

The approved proposal named Oracle. The project instructions permit an alternative:

> "…using MS Access AND Oracle Database 18c/21c (or higher) Express Edition
> **(or another popular database like MySQL)**"

Oracle was not installed on the development machine and Oracle XE is a ~10 GB install
with listener and service-name configuration that commonly fails on Windows. MySQL
8.0.44 was already installed, running, and had Workbench available for the GUI portion
of the demonstration. With nine days remaining, the risk trade favoured MySQL, and the
platform comparison is unaffected: every Access limitation documented in
`ACCESS_BUILD_NOTES.md` contrasts with MySQL exactly as it would with Oracle.

---

## 2. What was built

| Object | Count |
|---|---|
| Tables | 13 |
| Primary keys | 13 |
| UNIQUE constraints | 11 |
| Foreign keys | 16 |
| CHECK constraints (enforced) | 14 |
| Views | 16 |
| Rows loaded | **191,411** |
| Load time | **10.4 seconds** |

Row counts are identical to the Access database, table for table.

Build is reproducible from four scripts in `mysql/`:

| Script | Purpose |
|---|---|
| `00_setup_user.sql` | Creates the schema and the `tennis_app` application user |
| `01_schema.sql` | Tables, keys, constraints |
| `02_load.sql` | `LOAD DATA INFILE` per table |
| `03_views.sql` | The 16 views |
| `04_parity_check.ps1` | Runs the same questions against Access and MySQL and compares |

---

## 3. How the data was loaded

MySQL's `secure_file_priv` restricts server-side file reads to one folder. Rather than
weaken that setting, the generated CSVs were copied into it:

```
C:\ProgramData\MySQL\MySQL Server 8.0\Uploads
```

Then one `LOAD DATA INFILE` per table, parents first. Two decisions worth noting:

**Foreign key checks stayed enabled throughout the load.** Disabling them is the usual
advice for speed, but leaving them on means a successful load is itself a referential
integrity test — a child row pointing at a missing parent would have aborted the load
rather than being silently accepted.

**Empty CSV fields become NULL, not zero or empty string.** Every nullable column is
routed through a user variable:

```sql
(MatchID, PlayerID, @Aces, @DoubleFaults, ...)
SET Aces = NULLIF(@Aces, ''), DoubleFaults = NULLIF(@DoubleFaults, ''), ...
```

Without this, the ~2% of matches with no recorded serve statistics would load as zeros
and every average in `qryServeSummary` would be quietly wrong. This is the same class
of problem `schema.ini` solves on the Access side.

**Both databases load from the same generated files with the same surrogate keys.**
That is what makes the parity check in §5 meaningful rather than coincidental.

---

## 4. Dialect differences observed

Confirmed by building the same 16 queries on both platforms.

| Construct | Microsoft Access | MySQL 8.0 |
|---|---|---|
| `COUNT(DISTINCT x)` | **Not supported** — needs two stacked queries | Supported |
| Multi-table joins | Requires *n−2* nested parentheses for *n* tables | No parentheses |
| `OR` inside a join condition | **Rejected** | Supported |
| Conditional value | `IIF(cond, a, b)` | `CASE WHEN cond THEN a ELSE b END` |
| String concatenation | `&` | `CONCAT()` — `\|\|` means OR in MySQL by default |
| Row limiting | `TOP n` (returns ties) | `LIMIT n` |
| Parameterised query | `PARAMETERS` clause, prompts the user | Views cannot take parameters; filter with `WHERE` |
| Stored query object | Saved query | `CREATE VIEW` |
| Identifier case | Preserved as written | **Folded to lowercase** (`lower_case_table_names = 1` on Windows) |
| CHECK constraints | Supported via DDL, invisible in the designer | Supported and visible in `information_schema` |

Three of these were discovered the hard way — five of the fifteen Access queries failed
on first build because of `COUNT(DISTINCT)`, join parentheses, and `OR` in a join.

**The identifier-case difference is worth demonstrating.** The view created as
`qryMatchParticipants` is stored by MySQL as `qrymatchparticipants`. Access preserves
the original case. Any application moving between the two has to account for it.

**The parameter difference changes how the same question is asked.** In Access,
`qryHeadToHead` prompts for two player names. MySQL views cannot do that, so the view
returns all matches with both names and the filter moves to the query:

```sql
SELECT * FROM qryHeadToHead
WHERE (Winner = 'Novak Djokovic' AND Loser = 'Rafael Nadal')
   OR (Winner = 'Rafael Nadal'   AND Loser = 'Novak Djokovic');
```

This asymmetry surfaced during the parity check itself: querying Access's version
without supplying parameters returns *"No value given for one or more required
parameters."*

---

## 5. Parity results

`04_parity_check.ps1` runs the same question against both databases and compares the
result sets row by row.

```
[MATCH]    Table row counts                        (5 rows)
[MATCH]    Career record - Federer and Djokovic    (2 rows)
[MATCH]    Grand Slam titles, top 5                (5 rows)
[MATCH]    Nadal on clay                           (3 rows)
[MATCH]    Serve summary - Isner and Anderson      (2 rows)
[MATCH]    Alcaraz 2024 majors (derived result)    (4 rows)
[MATCH]    Wimbledon champions by year             (9 rows)
[MATCH]    Djokovic v Nadal head-to-head count     (1 rows)
[MATCH]    Comeback wins, top 5                    (5 rows)
[MATCH]    Country success, top 5                  (5 rows)
[MATCH]    Multi-surface champions, top 5          (5 rows)

  PARITY: 11 matched, 0 mismatched, out of 11
```

The Alcaraz row is the one to highlight: a finishing position derived from individual
match records, computed independently by two different database engines, arriving at
the same four answers.

---

## 6. Connection details

| | |
|---|---|
| Host | `localhost:3306` |
| Schema | `tennis_analytics` |
| Application user | `tennis_app` |
| Password | placeholder in `schema/mysql/00_setup_user.sql`; set your own before running |

The application user has full rights on `tennis_analytics` plus the `FILE` privilege
needed for `LOAD DATA INFILE`. Nothing outside that schema is accessible to it, which
is the reason for using it rather than root.

---

## 7. Still to do

- Update the User Guide: it currently says Oracle throughout
- Update slides 1, 12, 17, 18 and 21 to say MySQL
- One-line note to Dr. Burgee about the platform change
- Access forms and reports
- Grand Slam prize pool values (40 hand-entered figures)
