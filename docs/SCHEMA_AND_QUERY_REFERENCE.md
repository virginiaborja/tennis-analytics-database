# Schema and Query Reference
**Professional Tennis Analytics Database · CSC 5023 · Virginia Borja**

Every table and every saved query in `access/TennisAnalytics.accdb`, what it holds,
why it exists, and what you can say about it. This is the raw material for Part 1
Section 2 of the User Guide and for the live demonstration.

---

# PART A — THE 13 TABLES

The schema falls into four groups. Explaining it in this order is much easier to
follow than going alphabetically.

```
  LOOKUPS (5)          ENTITIES (3)           ASSOCIATIVE (2)        FACTS (3)
  TOURS                PLAYERS                TOURNAMENT_ENTRIES     MATCHES
  COUNTRIES            TOURNAMENTS            MATCH_STATS            MATCH_SETS
  SURFACES             TOURNAMENT_EDITIONS                           RANKINGS
  ROUNDS
  TOURNAMENT_CATEGORIES
```

---

## Group 1 — Lookup tables

Small, stable tables that give a code one authoritative meaning. They exist so a
value like "Hard" is stored once and referenced by number everywhere else. This is
the most basic normalization move in the database and the easiest to demonstrate:
misspell a surface in one place and it stops being the same surface.

### 1. TOURS — 2 rows
`TourID` (PK) · `TourCode` · `TourName`

ATP and WTA. Only ATP is populated.

**Why it exists:** it is the table that makes the WTA extension a data-loading job
instead of a schema rewrite. `PLAYERS` and `TOURNAMENTS` both carry `TourID`;
everything else inherits the tour by joining upward. Player 104745 means a different
person on each tour, which is why `PLAYERS` is constrained `UNIQUE (TourID,
SourcePlayerID)` rather than trusting the source's ID alone.

**Say this:** "I designed for two tours and populated one. The second tour costs a
load script, not a redesign."

### 2. COUNTRIES — 74 rows
`CountryID` (PK) · `IOCCode` (UNIQUE) · `CountryName`

Maps the three-letter IOC code in the source (`SRB`, `ESP`) to a readable name.

**Why it exists:** without it, every player row would repeat "Serbia" as text. The
source only gives you `SRB`, so the readable name has to live somewhere — and it
should live in exactly one place.

### 3. SURFACES — 3 rows
`SurfaceID` (PK) · `SurfaceName` (UNIQUE)

Hard, Clay, Grass. (Carpet exists in older ATP seasons but not in 2015–2024.)

### 4. ROUNDS — 8 rows
`RoundID` (PK) · `RoundCode` (UNIQUE) · `RoundName` · `RoundSequence` (UNIQUE)

R128 → R64 → R32 → R16 → RR → QF → SF → F, numbered 1 to 8.

**Why `RoundSequence` matters:** it is the whole reason the table is not just a list
of names. "Reached at least the semifinals" is `RoundSequence >= 7`. Without a
numeric ordering you cannot compare rounds, sort them, or take a MAX of them — and
taking the MAX is exactly how a player's finishing position gets derived.

**Naming note worth mentioning:** it is not called `RoundOrder`. `ORDER` is a
reserved word in both Access and Oracle.

### 5. TOURNAMENT_CATEGORIES — 5 rows
`CategoryID` (PK) · `CategoryCode` (UNIQUE) · `CategoryName` · `IsGrandSlam`

Grand Slam, Masters 1000, ATP 500, ATP 250, ATP Tour Finals.

`IsGrandSlam` is a convenience flag for the single most common filter in the whole
database. It is technically derivable from `CategoryCode = 'G'`, so it is a small,
deliberate denormalization — worth admitting if asked, because knowing *why* you
broke a rule is stronger than pretending you didn't.

---

## Group 2 — Entity tables

### 6. PLAYERS — 732 rows
`PlayerID` (PK) · `TourID` (FK) · `SourcePlayerID` · `FullName` · `FirstName` ·
`LastName` · `CountryID` (FK) · `BirthDate` · `HeightCm` · `PlaysHand` ·
`BackhandStyle` · `TurnedProYear`

One row per player who appears in at least one in-scope match.

**The key decision:** `PlayerID` is a surrogate integer assigned by the load script.
The source's own identifier (`D875` for Dimitrov) is kept in `SourcePlayerID` for
traceability, under `UNIQUE (TourID, SourcePlayerID)`.

**Why not use the source ID as the primary key?** Because ATP and WTA number players
independently, so the same value means two different people. Using it directly would
make the WTA extension unsafe. This is also why there is no `AutoNumber` — assigning
keys in the ETL means the Access and Oracle databases hold identical key values, so
comparing results between the two platforms actually proves something.

**Name caveat to disclose:** the source gives one combined name field. `FullName` is
authoritative; `FirstName`/`LastName` are a best-effort split on the first space and
get names like "Juan Martin del Potro" wrong. Forms and reports should use
`FullName`.

**Not stored:** age. It is `StartDate − BirthDate`, computed when needed. Storing it
would be wrong within a day.

### 7. TOURNAMENTS — 108 rows
`TournamentID` (PK) · `TourID` (FK) · `TournamentName`
`UNIQUE (TourID, TournamentName)`

The *recurring* event — "Wimbledon", "Rome Masters" — independent of year.

**What is deliberately NOT here: surface and category.** Both live on the edition
instead. Madrid moved from indoor hard to outdoor clay; events get promoted between
250 and 500. If surface sat on this table, changing it would silently rewrite every
past year's history. **This is the clearest update-anomaly example in the project and
deserves a slide.**

**Data-cleaning note:** seven name variants were merged during the ETL. The
season-ending championship appeared as *ATP Finals*, *Tour Finals* and *ATP Tour
Finals* — one event under three names, which would have split its title count three
ways. Nur-Sultan became Astana when the city was renamed. Genuinely distinct events
that merely share a city — Cologne 1 and Cologne 2 in 2020 — were left alone.

### 8. TOURNAMENT_EDITIONS — 621 rows
`EditionID` (PK) · `TournamentID` (FK) · `EditionYear` · `SourceTourneyID` (UNIQUE) ·
`StartDate` · `SurfaceID` (FK) · `CategoryID` (FK) · `DrawSize` · `IsIndoor` ·
`PrizePoolAmount` · `PrizePoolCurrency`
`UNIQUE (TournamentID, EditionYear)`

One row per running of a tournament — Wimbledon 2019 is one row, Wimbledon 2021 is
another.

**Why the split from TOURNAMENTS matters:** this is a textbook one-to-many
decomposition. Everything constant about the event lives in the parent; everything
that varies year to year lives here.

**A subtlety worth telling your professor about:** `EditionYear` is taken from the
source tournament ID (`2019-339`), *not* from `StartDate`. The 2019 ATP season opened
on 2018-12-31, so deriving the year from the date filed Brisbane, Doha and Pune under
2018 twice and violated `UNIQUE (TournamentID, EditionYear)`. The season year is not
the calendar year of the first match. The validation script caught this before the
data was ever loaded.

**`EndDate` is absent** because the source has no end date and individual matches
carry no dates at all. It was in the original proposal; it cannot be honestly
populated, so it was dropped.

**Prize pool columns are currently empty** — awaiting the 40 hand-entered Grand Slam
values. Nullable by design; see the notes on partial data.

---

## Group 3 — Associative tables

These resolve many-to-many relationships. Each one exists because it carries
attributes that belong to the *pairing*, not to either side alone.

### 9. TOURNAMENT_ENTRIES — 25,422 rows
`EditionID` + `PlayerID` (composite PK, both FKs) · `Seed` · `EntryType`

One row per player per tournament they entered. `EntryType` is WC (wild card), Q
(qualifier), LL (lucky loser), PR, SE, ALT.

**This is the table that replaced `PLAYER_TOURNAMENT_RESULTS` from the proposal.**
That original table was going to hold finishing round (derivable), prize money
(unavailable) and ranking points (derivable) — nothing legitimately storable. This
one holds seed and entry type, which genuinely depend on both the player and the
edition and cannot be derived from anything.

**Why it is a normalization win:** in the raw source, a player's seed is repeated on
every single match row they appear in at that event. Correcting one seed would mean
editing dozens of rows. Here it is stored once. That is a partial-dependency fix and
a clean example of what 3NF is for.

### 10. MATCH_STATS — 49,472 rows
`MatchID` + `PlayerID` (composite PK, both FKs) · `Aces` · `DoubleFaults` ·
`ServePoints` · `FirstServesIn` · `FirstServePointsWon` · `SecondServePointsWon` ·
`ServeGames` · `BreakPointsSaved` · `BreakPointsFaced`

One row per player per match — two rows per match, so roughly 2 × 24,880.

**Why a composite primary key and no surrogate:** `(MatchID, PlayerID)` structurally
guarantees one statistics row per player per match. A surrogate `MatchStatsID` would
need a separate UNIQUE constraint to achieve the identical thing, for an extra column
and an extra index.

**Why this table exists at all:** the source packs both players' statistics into one
wide row — `w_ace`, `w_df`, … and `l_ace`, `l_df`, … That is a repeating group, and
splitting it into one row per player is a First Normal Form fix.

**What is NOT here, and why:**

| Column | Status |
|---|---|
| `Winners`, `UnforcedErrors` | Not collected in public data — dropped from the proposal |
| `FirstServePercentage` | Derived: `FirstServesIn / ServePoints` |
| `BreakPointsWon` | Derived from the *opponent's* row: `BreakPointsFaced − BreakPointsSaved` |
| `TotalPointsWon` | Derived from both rows together |

All values are nullable — about 2% of matches have no statistics recorded, and every
query has to tolerate that.

---

## Group 4 — Fact tables

### 11. MATCHES — 24,880 rows
`MatchID` (PK) · `EditionID` (FK) · `RoundID` (FK) · `MatchNum` · `WinnerID` (FK) ·
`LoserID` (FK) · `ScoreText` · `BestOf` · `MinutesDuration` · `MatchStatus`
`UNIQUE (EditionID, MatchNum)` · `CHECK (WinnerID <> LoserID)`

The centre of the database. One row per match.

**The most interesting structural feature:** `WinnerID` and `LoserID` are two foreign
keys into the *same* table. This is why almost every career query needs `PLAYERS`
joined twice under different aliases, or a UNION of the win side and the loss side —
which is exactly what `qryMatchParticipants` does. **This is the single best query
pattern to demonstrate.**

**`MatchStatus`** (Completed 24,039 · Retired 678 · Walkover 157 · Defaulted 6) is
derived at load time from the score string. Storing "RET" buried inside text means
nobody can query it; a status column makes retirements countable.

**Removed from the source row:** winner/loser rank, rank points, age, height, hand,
country and name. Every one of those is repeated on every match row and belongs
elsewhere — rank in `RANKINGS`, the rest in `PLAYERS`, age computed. Stripping them
out is the bulk of the normalization story.

### 12. MATCH_SETS — 64,792 rows
`MatchID` + `SetNumber` (composite PK) · `WinnerGames` · `LoserGames` ·
`TiebreakLoserPoints` · `IsMatchTiebreak`

One row per set. `7-6(4) 3-6 6-2` becomes three rows.

Games are recorded from the match winner's perspective: `WinnerGames` is always the
games won by whoever won the match, so set 2 of that example is 3–6.

**Why it exists:** a score in a text column can be displayed but not calculated on.
Set-level rows are what make "wins after losing the first set", tiebreak records and
straight-sets percentages answerable at all. It is a repeating group hidden inside a
single field — the same 1NF problem as `MATCH_STATS`, in a different disguise.

**Parsing reality:** 96% of scores parse cleanly set by set; the rest are retirements,
walkovers, defaults and bracketed match tiebreaks, all handled explicitly.

### 13. RANKINGS — 25,386 rows
`PlayerID` + `RankingDate` (composite PK) · `RankPosition` · `RankPoints`

A player's ranking on a given date — 357 distinct dates across the ten seasons.

**The honest limitation to state in the User Guide:** these are *observed rankings on
tournament start dates*, not the official weekly ranking table. The source embeds
each player's rank into every match row; the ETL extracts the distinct
(player, date) pairs. It fully supports ranking history and progression over time. It
cannot answer "who was ranked #1 on an arbitrary Monday", because that Monday may not
be an observation date.

Disclosing this is better than letting someone discover it. It also demonstrates
understanding of what your data actually is.

---

# PART B — THE 15 SAVED QUERIES

Access calls them queries; they are the equivalent of Oracle views. They are built in
layers — later queries read earlier ones, which is the Access substitute for the
common table expressions it does not support.

```
  qryMatchParticipants  ──┬─► qryPlayerCareerRecord
   (the foundation)       ├─► qryPlayerSurfaceRecord
                          ├─► qryPlayerRecordByCountry ──► qryCountrySuccess
                          └─► qryPlayerEditionBestRound ──► qryPlayerTournamentResult

  MATCHES + ROUNDS ───────┬─► qryTournamentChampions
                          ├─► qryTitleCount
                          └─► qryTitlesByPlayerSurface ──► qryMultiSurfaceChampions
```

---

## Layer 1 — The foundation

### 1. qryMatchParticipants
```sql
SELECT MatchID, EditionID, RoundID, WinnerID AS PlayerID, LoserID AS OpponentID, 1 AS IsWin
FROM MATCHES
UNION ALL
SELECT MatchID, EditionID, RoundID, LoserID AS PlayerID, WinnerID AS OpponentID, 0 AS IsWin
FROM MATCHES;
```

Turns each match into **two rows** — one from each player's point of view — with an
`IsWin` flag of 1 or 0.

**Why this is the most important query in the database:** `MATCHES` stores winner and
loser in separate columns, so "all of Federer's matches" means looking in two places.
This query normalises that into one place, once. After it exists, a career record is
`SUM(IsWin)` and `COUNT(*)` — and six other queries become trivial.

**Demonstrate this early.** It explains the two-foreign-keys-to-one-table problem and
its solution in about thirty seconds, and everything else builds on it.

---

## Layer 2 — Intermediate building blocks

### 2. qryPlayerEditionBestRound
```sql
SELECT EditionID, PlayerID, MAX(RoundSequence) AS BestRoundSequence
FROM qryMatchParticipants INNER JOIN ROUNDS ...
GROUP BY EditionID, PlayerID;
```

For each player at each tournament, the furthest round they played.

**This is where `ROUNDS.RoundSequence` earns its place** — you cannot take MAX of a
text round name. Feeds the finishing-result query below.

### 3. qryPlayerRecordByCountry
One row per player with their country and win/loss totals.

Exists purely to make the next query possible without `COUNT(DISTINCT)`, which Access
does not support.

### 4. qryTitlesByPlayerSurface
One row per player per surface, with titles won on that surface. Same purpose — it
sets up `qryMultiSurfaceChampions`.

---

## Layer 3 — Analytical queries

### 5. qryPlayerCareerRecord
Matches played, wins, losses, win % per player, with country. `HAVING COUNT(*) >= 50`
excludes players with too few matches for a meaningful percentage.

**Concepts:** JOIN, LEFT JOIN, aggregate functions, GROUP BY, HAVING.
**Verified:** Djokovic 491–76, 86.6%.

### 6. qryPlayerSurfaceRecord
The same split by surface. Requires joining through `TOURNAMENT_EDITIONS` to reach
`SURFACES` — surface is a property of the edition, not the match.

**Verified:** Nadal on clay, 164–27, 85.9%.

### 7. qryTournamentChampions
Every tournament winner: year, tournament, category, surface, champion. The filter is
just `WHERE RoundCode = 'F'` and take the winner.

**The point to make:** nothing anywhere stores "champion". A champion is simply
whoever won the match whose round is the final. Seven tables joined.

**Verified:** Wimbledon 2015–2024 returns the correct nine champions, with 2020
correctly absent.

### 8. qryTitleCount
Titles and Grand Slam titles per player, using `SUM(IIF(IsGrandSlam = 1, 1, 0))` for
the conditional count.

**Concepts:** conditional aggregation. In Oracle this is `SUM(CASE WHEN … THEN 1 ELSE
0 END)` — a clean side-by-side dialect comparison.
**Verified:** Djokovic 50 titles / 17 majors; all players' majors sum to 39, which is
40 minus the cancelled 2020 Wimbledon.

### 9. qryPlayerTournamentResult
**Show this one.** For every player at every tournament: "Champion" or "Lost in
[round]", derived entirely from match records.

```sql
IIF(RoundCode = 'F' AND IsWin = 1, 'Champion', 'Lost in ' & RoundName)
```

**Verified:** Alcaraz 2024 — Australian Open lost in QF, Roland Garros Champion,
Wimbledon Champion, US Open lost in R64. All correct, none of it stored.

This is the query that replaced the proposal's `FinalRound` column. It is the
project's thesis in a single object: **derive, don't store.**

### 10. qryHeadToHead — *interactive*
```sql
PARAMETERS [Player A full name] TEXT(80), [Player B full name] TEXT(80);
```

Prompts for two names and returns every meeting between them — year, tournament,
surface, round, winner, score.

**Best live demo in the set.** Type "Novak Djokovic" and "Rafael Nadal" and 16
matches appear. Nothing stores a head-to-head record; it is computed from individual
matches on the spot. Uses `PLAYERS` joined twice (as `w` and `l`) — the self-join
pattern made visible.

### 11. qryServeSummary
Average aces, average double faults, first-serve percentage, break-point-saved
percentage per player.

**Concepts:** AVG, ratio-of-sums, HAVING. Note `SUM(FirstServesIn)/SUM(ServePoints)`
rather than `AVG(percentage)` — averaging percentages weights a 3-set match the same
as a 5-setter, which is wrong. Worth a sentence in the User Guide.
**Verified:** Karlovic 22.2 aces/match, Isner 21.5, Opelka 17.7.

### 12. qryRankingHistory
Ranking and points by date per player. The record source for a ranking-progression
chart or report.

### 13. qryCountrySuccess
Players, wins and losses per country, built on `qryPlayerRecordByCountry`.
**Verified:** USA most players, Spain highest win total.

### 14. qryMultiSurfaceChampions
Players who have won titles on two or more different surfaces, built on
`qryTitlesByPlayerSurface`.
**Verified:** Djokovic, Nadal, Federer, Medvedev, Sinner, Thiem all on 3 surfaces.

### 15. qryComebackWins
Wins after losing the first set — joins `MATCHES` to `MATCH_SETS` where
`SetNumber = 1` and the match winner lost that set.

**This query is the entire justification for `MATCH_SETS`.** It is unanswerable from
a score stored as text. Show the text column, then show this.

---

# PART C — TEXTBOOK MAPPING

Ramakrishnan & Gehrke, *Database Management Systems*, 3rd ed. **Confirm the chapter
numbers against your own copy before citing.**

| Concept in this database | Where it appears | Textbook topic |
|---|---|---|
| ER design, entities vs relationships | Whole schema; the 4 groups | Introduction to Database Design |
| Keys, foreign keys, referential integrity | 16 relationships, 14 CHECK constraints | The Relational Model |
| Composite primary keys | TOURNAMENT_ENTRIES, MATCH_STATS, MATCH_SETS, RANKINGS | The Relational Model |
| Joins, aggregation, GROUP BY, HAVING | Nearly every query | SQL: Queries, Constraints, Triggers |
| Nested and correlated subqueries | qryCountrySuccess workaround; edition counts | SQL: Queries, Constraints, Triggers |
| NULL semantics | 2% of matches lack statistics; empty prize pools | SQL: null values |
| Views / logical data independence | 15 saved queries layered over 13 tables | Views |
| Functional dependencies, 1NF/2NF/3NF | Repeating groups in MATCH_STATS and MATCH_SETS; partial dependencies in TOURNAMENT_ENTRIES | Schema Refinement and Normal Forms |
| Update/insert/delete anomalies | Surface moved from TOURNAMENTS to TOURNAMENT_EDITIONS | Schema Refinement |
| Physical design, data types | Access vs Oracle type mapping | Physical Database Design |

The strongest single paragraph you can write connects **decomposition** (Schema
Refinement) to a concrete before/after: the source is one 50-column table with two
players' statistics in each row and five sets crammed into one string; the database
is 13 tables in 3NF; and the queries in Part B put the pieces back together on
demand.
