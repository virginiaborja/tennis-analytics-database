# Phase 1 — Logical Data Model and Data-Source Feasibility
**Professional Tennis Analytics Database · CSC 5023 · Virginia Borja**
Prepared 2026-09-09 · Project due 2026-10-08

---

## 0. Headline findings

Three things changed the design. Read these first.

**1. The dataset almost every tennis project uses is gone.** Jeff Sackmann's `JeffSackmann/tennis_atp` and `tennis_wta` GitHub repositories no longer exist. Verified via the GitHub API on 2026-09-09: his account resolves normally but now lists only one public repository (`tennis_MatchChartingProject`). A control request for an unrelated repository succeeded, so this is not a network or access artifact. Stale third-party mirrors survive but stop in 2017–2018. **A live, maintained alternative exists and is better suited to this project** — see §G.

**2. Prize money is not available in any candidate source.** Neither the surviving Sackmann mirrors nor the recommended source carries prize pools or per-player earnings. Three of the analyses in the approved proposal and one planned report depend on it. §F5 sets out what to do instead; the short version is that ranking points replace prize money as the primary reward metric, and prize pool survives as a small optional hand-entered attribute.

**3. Three columns in the proposed `MATCH_STATS` do not exist in any source.** `Winners`, `UnforcedErrors`, and `TotalPointsWon` are not collected in public match data. Two of them cannot be derived; the third can. See §F4.

None of these are project-threatening. All three are better discovered now than in week three.

---

## A. Recommended logical schema

Fourteen tables. Two are new relative to the proposal, one proposed table is eliminated, and one is renamed.

| # | Table | Purpose | Change from proposal |
|---|---|---|---|
| 1 | `TOURS` | ATP / WTA | New (planned in approval email) |
| 2 | `COUNTRIES` | IOC code → country name | — |
| 3 | `PLAYERS` | Player biography | — |
| 4 | `SURFACES` | Hard / Clay / Grass / Carpet | — |
| 5 | `TOURNAMENT_CATEGORIES` | Grand Slam, Masters 1000, 500, 250, Finals | — |
| 6 | `ROUNDS` | R128 … F, with sort order | — |
| 7 | `TOURNAMENTS` | The recurring event | Surface/category moved out |
| 8 | `TOURNAMENT_EDITIONS` | One year's running | Gains surface, category, draw size, indoor |
| 9 | `TOURNAMENT_ENTRIES` | Player ↔ edition, with seed and entry type | **Replaces `PLAYER_TOURNAMENT_RESULTS`** |
| 10 | `MATCHES` | One row per match | Gains match status; loses stored ranks |
| 11 | `MATCH_SETS` | One row per set | **New** |
| 12 | `MATCH_STATS` | One row per player per match | Composite PK; three columns dropped |
| 13 | `RANKINGS` | Ranking observations | — |
| 14 | `POINTS_SCHEDULE` | Points by category × round | **New** (optional, see §F5) |

### Design rules applied throughout

- **Surrogate integer primary keys**, assigned by the load script — never the source's own identifiers. Source IDs are kept as a separate traceability column with a uniqueness constraint. This is what makes WTA data safe to add later (§F1).
- **Nothing derivable is stored.** Career records, head-to-head, win percentages, finishing rounds, first-serve percentages, and total points won are all views over base tables.
- **No auto-generated keys.** Access `AutoNumber` and Oracle identity columns behave differently; assigning keys in the ETL sidesteps the whole problem and keeps both databases byte-identical in their key values (§6).

---

## B. Data dictionary

Types are logical. Oracle and Access physical types come in Phase 2.

### 1. TOURS
| Column | Type | Null | Notes |
|---|---|---|---|
| `TourID` | int | PK | 1 = ATP, 2 = WTA |
| `TourCode` | char(3) | NN, UQ | `ATP`, `WTA` |
| `TourName` | varchar(50) | NN | |

Two rows. Only ATP is populated in Phase 2.

### 2. COUNTRIES
| Column | Type | Null | Notes |
|---|---|---|---|
| `CountryID` | int | PK | |
| `IOCCode` | char(3) | NN, UQ | `SRB`, `ESP` — matches source `ioc` field |
| `CountryName` | varchar(60) | NN | |

Requires an external IOC-code reference list; see §G4. Roughly 70–90 rows for the recommended scope.

### 3. PLAYERS
| Column | Type | Null | Notes |
|---|---|---|---|
| `PlayerID` | int | PK | Surrogate |
| `TourID` | int | NN, FK → TOURS | |
| `SourcePlayerID` | varchar(12) | NN | ATP's own id, e.g. `D875` |
| `FullName` | varchar(80) | NN | Authoritative name |
| `FirstName` | varchar(40) | NULL | Best-effort split — see caveat |
| `LastName` | varchar(60) | NULL | Best-effort split |
| `CountryID` | int | NULL, FK → COUNTRIES | |
| `BirthDate` | date | NULL | 99.8% populated |
| `HeightCm` | int | NULL | 91.6% populated · CHECK 140–230 |
| `PlaysHand` | char(1) | NULL | `R`/`L` · CHECK |
| `BackhandStyle` | char(1) | NULL | 91.9% populated |
| `TurnedProYear` | int | NULL | 55.9% populated · CHECK 1960–2026 |

- `UNIQUE (TourID, SourcePlayerID)` — the constraint that makes WTA data collision-proof.
- `UNIQUE (TourID, FullName)` is **not** safe; different players can share a name. Do not add it.
- **Name caveat:** the source supplies one combined name field. Splitting on the first space mishandles `Juan Martin del Potro` and similar. `FullName` is authoritative; treat the split columns as convenience only, and drive forms and reports off `FullName`.

### 4. SURFACES
| Column | Type | Null | Notes |
|---|---|---|---|
| `SurfaceID` | int | PK | |
| `SurfaceName` | varchar(20) | NN, UQ | Hard, Clay, Grass, Carpet |

Verified values in the 2024 sample: Hard 1769, Clay 980, Grass 327. Carpet appears only in older seasons.

### 5. TOURNAMENT_CATEGORIES
| Column | Type | Null | Notes |
|---|---|---|---|
| `CategoryID` | int | PK | |
| `CategoryCode` | varchar(5) | NN, UQ | Source `tourney_level` |
| `CategoryName` | varchar(40) | NN | |
| `IsGrandSlam` | flag | NN | Convenience for a very common filter |

Verified codes in 2024: `G` Grand Slam (508 matches), `M` Masters 1000 (695), `500` (435), `250` (996), `F` Tour Finals (15), `D` Davis Cup (260), `O` Olympics (64), `A` mixed legacy (103). See §F6 for the mapping decision on `A`, `D`, and `O`.

### 6. ROUNDS
| Column | Type | Null | Notes |
|---|---|---|---|
| `RoundID` | int | PK | |
| `RoundCode` | varchar(5) | NN, UQ | `R128`…`F`, `RR`, `BR` |
| `RoundName` | varchar(30) | NN | |
| `RoundSequence` | int | NN, UQ | 1 = R128 … 8 = Final |

`RoundSequence` is what makes "reached at least the semifinals" expressible. **Not** named `RoundOrder` — `ORDER` is reserved in both platforms (§6).

### 7. TOURNAMENTS
| Column | Type | Null | Notes |
|---|---|---|---|
| `TournamentID` | int | PK | |
| `TourID` | int | NN, FK → TOURS | |
| `TournamentName` | varchar(60) | NN | |
| `CityID` / `CountryID` | int | NULL, FK | Optional enrichment — see note |

- `UNIQUE (TourID, TournamentName)`.
- **Surface and category are deliberately absent.** They belong to the edition, not the tournament — see §E3.
- **Location is not in the source.** `tourney_name` is often a city (`Brisbane`) but sometimes not (`Roland Garros`, `ATP Tour Finals`). Populating `CountryID` means hand-entering roughly 60–70 rows. Worth doing — it enables "tournaments by country" — but it is optional and should be scheduled last.

### 8. TOURNAMENT_EDITIONS
| Column | Type | Null | Notes |
|---|---|---|---|
| `EditionID` | int | PK | |
| `TournamentID` | int | NN, FK → TOURNAMENTS | |
| `EditionYear` | int | NN | CHECK 1968–2026 · **not** `Year` (reserved) |
| `SourceTourneyID` | varchar(20) | NN | e.g. `2024-339` |
| `StartDate` | date | NN | From `tourney_date` |
| `SurfaceID` | int | NN, FK → SURFACES | |
| `CategoryID` | int | NN, FK → TOURNAMENT_CATEGORIES | |
| `DrawSize` | int | NULL | CHECK in (4,8,16,32,48,64,96,128) |
| `IsIndoor` | flag | NULL | Source `indoor` = O/I |
| `PrizePoolUSD` | decimal(12,2) | NULL | Hand-entered subset only — §F5 |

- `UNIQUE (TournamentID, EditionYear)`, `UNIQUE (SourceTourneyID)`.
- **`EndDate` is dropped.** The source carries only a start date, and individual matches carry no date at all, so an end date cannot be derived. The proposal listed it; it cannot be honestly populated.

### 9. TOURNAMENT_ENTRIES
| Column | Type | Null | Notes |
|---|---|---|---|
| `EditionID` | int | PK, FK → TOURNAMENT_EDITIONS | |
| `PlayerID` | int | PK, FK → PLAYERS | |
| `Seed` | int | NULL | CHECK 1–35 |
| `EntryType` | varchar(4) | NULL | `WC`, `Q`, `LL`, `PR`, `SE`, `ALT` |

Composite PK `(EditionID, PlayerID)`. **This is the associative table that resolves the player ↔ edition many-to-many relationship**, and it exists because seed and entry type are genuine attributes of that pairing — they depend on the player *and* the edition, not on either alone and not on the match. In the source they are repeated on every match row, which is exactly the redundancy 3NF exists to remove (§E1).

### 10. MATCHES
| Column | Type | Null | Notes |
|---|---|---|---|
| `MatchID` | int | PK | |
| `EditionID` | int | NN, FK → TOURNAMENT_EDITIONS | |
| `RoundID` | int | NN, FK → ROUNDS | |
| `MatchNum` | int | NN | Source ordering within edition |
| `WinnerID` | int | NN, FK → PLAYERS | |
| `LoserID` | int | NN, FK → PLAYERS | |
| `ScoreText` | varchar(40) | NULL | Verbatim, e.g. `6-4 6-7(4) RET` |
| `BestOf` | int | NN | CHECK in (3,5) |
| `MinutesDuration` | int | NULL | 92% populated · CHECK 1–400 |
| `MatchStatus` | varchar(10) | NN | `Completed`, `Retired`, `Walkover`, `Defaulted` |

- `UNIQUE (EditionID, MatchNum)`.
- `CHECK (WinnerID <> LoserID)` — the constraint the proposal promised.
- **Winner/loser rank, rank points, age, height, hand, country, and name are all removed.** Every one is repeated on the source row and belongs elsewhere: rank in `RANKINGS`, everything else in `PLAYERS`, age derivable from `BirthDate` and `StartDate`.
- `MatchStatus` is derived at load from the score string (`RET`, `W/O`, `DEF`), which makes those cases queryable instead of buried in text.

### 11. MATCH_SETS
| Column | Type | Null | Notes |
|---|---|---|---|
| `MatchID` | int | PK, FK → MATCHES | |
| `SetNumber` | int | PK | CHECK 1–5 |
| `WinnerGames` | int | NN | Games won by the match winner |
| `LoserGames` | int | NN | |
| `TiebreakLoserPoints` | int | NULL | The `(4)` in `7-6(4)` |
| `IsMatchTiebreak` | flag | NN | The `[10-8]` super-tiebreak form |

Parsed from `ScoreText` at load. Feasibility verified: **96.0% of 2024 matches parse cleanly set-by-set**, and the exceptions are a small closed set — `RET` (94), `W/O` (20), `DEF` (1), and bracketed match tiebreaks (7). Set-count distribution: 2 sets 1651, 3 sets 1084, 4 sets 181, 5 sets 124. 1,216 of 3,076 matches contain at least one tiebreak.

### 12. MATCH_STATS
| Column | Type | Null | Notes |
|---|---|---|---|
| `MatchID` | int | PK, FK → MATCHES | |
| `PlayerID` | int | PK, FK → PLAYERS | |
| `Aces` | int | NULL | CHECK ≥ 0 |
| `DoubleFaults` | int | NULL | CHECK ≥ 0 |
| `ServePoints` | int | NULL | source `svpt` |
| `FirstServesIn` | int | NULL | CHECK ≤ `ServePoints` |
| `FirstServePointsWon` | int | NULL | CHECK ≤ `FirstServesIn` |
| `SecondServePointsWon` | int | NULL | |
| `ServeGames` | int | NULL | |
| `BreakPointsSaved` | int | NULL | CHECK ≤ `BreakPointsFaced` |
| `BreakPointsFaced` | int | NULL | CHECK ≥ 0 |

Composite PK `(MatchID, PlayerID)` — see §F4. Statistics are present for roughly 98% of matches; all columns are nullable and every derived query must tolerate NULL.

### 13. RANKINGS
| Column | Type | Null | Notes |
|---|---|---|---|
| `PlayerID` | int | PK, FK → PLAYERS | |
| `RankingDate` | date | PK | |
| `RankPosition` | int | NN | CHECK ≥ 1 |
| `RankPoints` | int | NULL | CHECK ≥ 0 |

Composite PK `(PlayerID, RankingDate)`. **Populated from ranking snapshots embedded in match rows**, deduplicated by player and tournament start date — roughly 40 observation dates per season rather than 52 weekly ones. This is an honest limitation to state in the User Guide: these are *observed rankings on tournament start dates*, not the official weekly ranking table. It fully supports ranking history and progression queries; it does not support "who was ranked #1 on an arbitrary Monday."

### 14. POINTS_SCHEDULE *(optional — see §F5)*
| Column | Type | Null | Notes |
|---|---|---|---|
| `CategoryID` | int | PK, FK | |
| `RoundID` | int | PK, FK | |
| `ValidFromYear` | int | PK | |
| `ValidToYear` | int | NULL | |
| `PointsAwarded` | int | NN | |

Roughly 60 hand-entered rows from the published ATP points table. Lets ranking points earned at an event be **derived** from finishing round × category rather than stored.

---

## C. Relationships and cardinality

| Parent | Child | Card. | FK | On delete |
|---|---|---|---|---|
| TOURS | PLAYERS | 1:M | `TourID` | RESTRICT |
| TOURS | TOURNAMENTS | 1:M | `TourID` | RESTRICT |
| COUNTRIES | PLAYERS | 1:M | `CountryID` | RESTRICT |
| TOURNAMENTS | TOURNAMENT_EDITIONS | 1:M | `TournamentID` | RESTRICT |
| SURFACES | TOURNAMENT_EDITIONS | 1:M | `SurfaceID` | RESTRICT |
| TOURNAMENT_CATEGORIES | TOURNAMENT_EDITIONS | 1:M | `CategoryID` | RESTRICT |
| TOURNAMENT_EDITIONS | TOURNAMENT_ENTRIES | 1:M | `EditionID` | CASCADE |
| PLAYERS | TOURNAMENT_ENTRIES | 1:M | `PlayerID` | RESTRICT |
| TOURNAMENT_EDITIONS | MATCHES | 1:M | `EditionID` | CASCADE |
| ROUNDS | MATCHES | 1:M | `RoundID` | RESTRICT |
| PLAYERS | MATCHES (winner) | 1:M | `WinnerID` | RESTRICT |
| PLAYERS | MATCHES (loser) | 1:M | `LoserID` | RESTRICT |
| MATCHES | MATCH_SETS | 1:M | `MatchID` | CASCADE |
| MATCHES | MATCH_STATS | 1:2 | `MatchID` | CASCADE |
| PLAYERS | MATCH_STATS | 1:M | `PlayerID` | RESTRICT |
| PLAYERS | RANKINGS | 1:M | `PlayerID` | CASCADE |

**Many-to-many relationships and how they resolve**

1. Players ↔ tournament editions → `TOURNAMENT_ENTRIES` (carries seed, entry type).
2. Players ↔ matches → `MATCH_STATS` (carries the nine serve statistics).
3. Players ↔ players (head-to-head) → resolved *through* `MATCHES`; never stored.

**The two-FK self-reference.** `MATCHES` references `PLAYERS` twice. Every career or head-to-head query therefore needs the table joined twice under different aliases, or a `UNION` of the win side and the loss side. This is the single most instructive query pattern in the project and belongs in the presentation.

---

## D. ERD (text)

```
                  ┌─────────┐
                  │  TOURS  │
                  └────┬────┘
             ┌─────────┴──────────┐
             │ 1:M            1:M │
      ┌──────▼──────┐      ┌──────▼───────┐      ┌──────────┐
      │  COUNTRIES  │─1:M─▶│   PLAYERS    │      │TOURNAMENTS│
      └─────────────┘      └──┬───┬───┬───┘      └─────┬─────┘
                              │   │   │                │ 1:M
                    ┌─────────┘   │   └──────┐   ┌─────▼──────────────┐
                    │ 1:M         │ 1:M      │   │ TOURNAMENT_EDITIONS│◀─1:M─ SURFACES
              ┌─────▼─────┐       │    ┌─────▼───┴──┐                 │◀─1:M─ TOURNAMENT_
              │ RANKINGS  │       │    │TOURNAMENT_ │                 │             CATEGORIES
              └───────────┘       │    │  ENTRIES   │◀────────M:1─────┘
                                  │    └────────────┘                 │
                                  │                                   │ 1:M
                                  │         ┌─────────┐         ┌─────▼─────┐
                                  │         │ ROUNDS  │──1:M───▶│  MATCHES  │
                                  │         └─────────┘         └──┬─────┬──┘
                                  │  winner/loser (2 FKs)          │     │
                                  └────────────────────────────────┘     │
                                                                    ┌────┴────┐
                                                             ┌──────▼───┐ ┌───▼────────┐
                                                             │MATCH_SETS│ │MATCH_STATS │
                                                             └──────────┘ └────────────┘
                                                                            ▲ (PlayerID)
                                                                            └── PLAYERS
```

---

## E. Normalization analysis

### E1. What the source actually looks like

One CSV row per match, 49 columns. It is a textbook denormalized table and decomposing it *is* the project:

- **Repeating groups.** Nine serve statistics appear twice per row (`w_*` and `l_*`). Two players' worth of data in one row violates 1NF in spirit — the fix is `MATCH_STATS`, one row per player per match.
- **Repeating groups, again.** The score packs up to five sets into one string. `MATCH_SETS` unpacks it.
- **Partial dependencies.** `winner_name`, `winner_hand`, `winner_ht`, `winner_ioc` depend on the player alone, not on the match. They repeat on every row that player appears in — hundreds of times. → `PLAYERS`.
- **Partial dependencies.** `winner_seed` and `winner_entry` depend on (player, edition), not on the match. → `TOURNAMENT_ENTRIES`.
- **Partial dependencies.** `winner_rank`, `winner_rank_points` depend on (player, date). → `RANKINGS`.
- **Transitive dependencies.** `surface`, `draw_size`, `tourney_level`, `indoor`, `tourney_date` depend on the tournament edition, which depends on the match's edition — not on the match. → `TOURNAMENT_EDITIONS`.
- **Derived values.** `winner_age` = `tourney_date` − `birth_date`. Storing it is redundant and would go stale. → dropped, computed.

Every table in §A/§B is in 3NF: every non-key attribute depends on the key, the whole key, and nothing but the key.

### E2. Derived values that must NOT be stored

| Value | Derivation |
|---|---|
| Career wins / losses / win % | COUNT over `MATCHES` on `WinnerID` / `LoserID` |
| Win % by surface | Join `MATCHES` → `TOURNAMENT_EDITIONS` → `SURFACES`, GROUP BY |
| Head-to-head | `MATCHES` filtered to two players |
| Titles / Grand Slam titles | `MATCHES` where round = `F` and player = winner |
| Finishing round at an event | Derived — see §F2 |
| Player age at a match | `StartDate` − `BirthDate` |
| First-serve % | `FirstServesIn` / `ServePoints` |
| Break points won | opponent's `BreakPointsFaced` − opponent's `BreakPointsSaved` |
| Total points won | own serve points won + (opponent's `ServePoints` − opponent's serve points won) |
| Ranking points earned at an event | Finishing round × category → `POINTS_SCHEDULE` |

These become the view layer, and they are the demonstration.

### E3. Anomalies the redesign prevents

- **Surface/category on `TOURNAMENTS` (as originally proposed) is an update anomaly waiting to happen.** Madrid moved from indoor hard to outdoor clay; events get promoted between 250 and 500. With surface on the parent, changing it silently rewrites history for every past edition. Moving both to `TOURNAMENT_EDITIONS` fixes it. **This is the single clearest normalization correction in the project and is worth a slide.**
- **Storing `FinalRound` invites contradiction** with the match records it should agree with (§F2).
- **Storing career totals** means every new match requires an update in two places.
- **`TOURNAMENT_ENTRIES` removes seed/entry repetition** — a seed correction currently means editing every match row for that player at that event.

### E4. Tables reconsidered

- **`PLAYER_TOURNAMENT_RESULTS` is eliminated.** Its three attributes were `FinalRound` (derivable, §F2), `PrizeMoney` (unavailable, §F5), and `RankingPoints` (derivable, §F5). A table with no legitimately storable attributes should not exist. It is replaced by `TOURNAMENT_ENTRIES`, which resolves the same many-to-many relationship but carries attributes that *are* genuinely stored, plus a view that reproduces the original intent.
- **`MATCH_SETS` and `POINTS_SCHEDULE` are added** for the reasons in §F3 and §F5.
- **No table should be combined.** `MATCH_STATS` might look mergeable into `MATCHES`, but that would restore the `w_*`/`l_*` repeating group.

---

## F. Decisions on the five open questions

### F1. TOURS — where `TourID` belongs

**Decision: `TourID` goes on `PLAYERS` and `TOURNAMENTS` only.** Everything else inherits it — editions from tournaments, matches from editions, entries and stats from matches, rankings from players. Putting `TourID` on those child tables would duplicate a fact already derivable by join, which is precisely the redundancy 3NF forbids.

**Key collision is handled by never using source IDs as primary keys.** ATP and WTA number their players independently, so `104745` means different people on each tour. Every table uses a surrogate integer PK assigned by the load script; the source identifier is preserved in `SourcePlayerID` under `UNIQUE (TourID, SourcePlayerID)`. Adding WTA later becomes a data load, not a migration.

**One limitation to disclose.** A declarative FK cannot enforce "an ATP edition's matches involve only ATP players." Two options:

1. *Simple (recommended):* leave the schema as above and enforce with a validation query run after load, documented in the User Guide.
2. *Declarative:* carry `TourID` on `MATCHES` and use composite FKs `(TourID, WinnerID)` → `PLAYERS(TourID, PlayerID)`. Enforced by the database, at the cost of a denormalized column.

Take option 1 and **present option 2 as a considered trade-off** — knowing why you rejected it is stronger than not having noticed.

### F2. `FinalRound` — derive it

**Decision: do not store it. Derive it as a view.**

A player's finish at an edition is fully determined by their matches there: find their match with the highest `RoundSequence`; if they won it and it was the final, they are the champion; otherwise they lost in that round.

| Approach | Verdict |
|---|---|
| FK to `ROUNDS` | Rejected — stored derived data; can contradict `MATCHES` |
| Free text | Rejected — unsortable, and the proposal already improved on it |
| **Derived view** | **Recommended** — always consistent, and demonstrates the project's thesis |

Two edge cases to handle in the view and document: round-robin events (`RR`, Tour Finals) have no single elimination round, and walkovers can leave a player advancing without a played match. Handle Tour Finals as a special case; exclude Davis Cup from scope (§F6).

This decision is the clearest instance of the principle the proposal is built on, so it belongs in the demonstration: show the view, then show the matches it came from.

### F3. Match scores — store the text *and* parse it

**Decision: keep `ScoreText` verbatim in `MATCHES` and additionally populate `MATCH_SETS`.**

Text alone cannot answer "how often does a player win after losing the first set" or "who wins the most tiebreaks" — those need set-level rows. But the raw string is still worth keeping for display, for audit against the source, and because reconstructing it from sets would lose retirement markers.

Feasibility is verified, not assumed: 96.0% of 2024 scores parse cleanly, and the residue is a closed set of four token types. The parser is perhaps thirty lines and yields `MatchStatus` as a by-product.

**This is also the first thing to cut** if the schedule slips. `ScoreText` alone still satisfies the proposal; `MATCH_SETS` is upside.

### F4. `MATCH_STATS` — composite primary key

**Decision: `PRIMARY KEY (MatchID, PlayerID)`. No surrogate key.**

The composite key enforces exactly one statistics row per player per match as a structural guarantee. A surrogate `MatchStatsID` would require a separate `UNIQUE (MatchID, PlayerID)` to achieve the same thing — an extra column and an extra index for no benefit. Both platforms support composite primary keys.

**Three proposed columns cannot be sourced and must be dropped:**

| Column | Status |
|---|---|
| `Winners` | Not collected in public match data — **drop** |
| `UnforcedErrors` | Not collected — **drop** |
| `TotalPointsWon` | Not stored, but **derivable** from both players' serve rows |
| `FirstServePercentage` | Derivable — `FirstServesIn` / `ServePoints` |
| `BreakPointsWon` | Derivable from the opponent's row |

Winners and unforced errors require point-by-point charting; they exist only in the Match Charting Project, a separate hand-charted dataset covering a small subset of matches. **Do not plan around them.**

One integrity rule cannot be expressed as a simple CHECK: a `MATCH_STATS.PlayerID` must be the winner or loser of that match. Enforce it in the load script and document it with a validation query — a good honest example of the limits of declarative constraints.

### F5. Prize money — not available; ranking points replace it

**No candidate source carries prize money**, at either tournament or player level. The proposal's `PrizePool` and `PrizeMoney` columns, three planned analyses, and the Prize Money Leaders report all depend on data that does not exist in the sources available.

| Requirement | Feasible? |
|---|---|
| Tournament prize pool | Only by hand entry from Wikipedia/ATP per edition |
| Player prize money per tournament | Not feasible — no public per-result source |
| Career prize money | Not feasible without the above |

**Decision:**

1. **Keep `TOURNAMENT_EDITIONS.PrizePoolUSD`, nullable**, hand-populated for a defined subset — the four Grand Slams across the ten seasons is 40 values, roughly an hour's work, each individually citable. This is honest, bounded, and demonstrates NULL semantics and partial-data handling, which are themselves course topics.
2. **Drop `PLAYER_TOURNAMENT_RESULTS.PrizeMoney` entirely.** Do not model data you cannot obtain.
3. **Promote ranking points to the primary reward metric.** `RankPoints` is present on essentially every match row, and points earned per event can be *derived* from finishing round × category via `POINTS_SCHEDULE` — turning what was going to be a stored column into another demonstration of the project's core principle.
4. **Rename the planned report** from "Prize Money Leaders" to "Ranking Points Leaders."

This is worth one honest sentence in the User Guide and one in the presentation. "I discovered during data sourcing that prize money is not publicly available at the granularity my design assumed, so I redesigned around ranking points" is a stronger story than a table full of nulls.

### F6. Scope decision on `A`, `D`, and `O` categories

Not one of your five questions, but it came out of the data and needs deciding. **Recommendation: restrict to `G`, `M`, `500`, `250`, and `F`; exclude `D` (Davis Cup), `O` (Olympics), and `A` (legacy/exhibition — Laver Cup, Next Gen Finals).**

Davis Cup is a team competition with tie-based structure and no ranking points; Olympics awards no points; `A` in 2024 mixes a genuine 250 (Doha) with exhibitions. Including them complicates finishing-round and points derivation for about 14% of rows and adds no analytical value. Document the exclusion as a deliberate scope boundary.

---

## G. Recommended data source

### G1. Recommendation

**Primary: TML-Database (TennisMyLife).**
GitHub archive: `https://github.com/Tennismylife/TML-Database` · Live site: `https://stats.tennismylife.org/tennis-match-database`

| | |
|---|---|
| **Contains** | ATP tour-level matches 1968–2026, one CSV per season; player master (`ATP_Database.csv`, 7,643 players); WTA 1990–2026 in identical format; Challengers and qualifying |
| **Columns** | 50 — the Sackmann layout plus an `indoor` flag and finer category codes |
| **Does not contain** | **Prize money.** No standalone rankings history file. No tournament city/country. No winners/unforced errors. No match dates (edition start date only). No end dates |
| **Format** | Plain CSV, UTF-8, header row present, one file per year (~650 KB) |
| **Access** | Direct HTTPS download; no API key, no scraping, no authentication |
| **Import** | Straightforward for both platforms — Access text import wizard, Oracle SQL\*Loader or external tables |
| **License** | Site states MIT / free to use; the GitHub README asks that raw data not be redistributed commercially and credits ATP as the ultimate source. **Fine for a course project.** Cite both TML and ATP; do not republish the raw files |
| **Cleaning** | Moderate — see §G3 |

**Verified, not assumed** (2026-09-09): downloaded the 2024 season (3,076 matches, 160 tournaments, 442 players) and the player master. **All 442 match player IDs join to the player master — zero orphans.** Field completeness on those players: name 100%, IOC 100%, birth date 99.8%, hand 94.3%, height 91.6%, backhand 91.9%, turned pro 55.9%. On match rows: score 100%, ranks 99%, height 99%, aces 98%, minutes 92%.

### G2. Sources considered and rejected

| Source | Why not |
|---|---|
| `JeffSackmann/tennis_atp` | **Gone.** Repository no longer exists |
| `stakah/tennis_atp` (mirror) | Complete through 2017 and includes true weekly rankings (757,695 rows, 2010–2017), but frozen in 2018; 2018 file is partial (7 grass matches). Player master lacks height. **Viable fallback if weekly rankings prove essential** |
| `beta2k/tennis_atp` | Older, smaller mirror of the same data |
| Kaggle ATP datasets | Almost all are re-uploads of Sackmann; provenance and licensing are murkier than citing a primary source |
| ATP official site | No public bulk download; scraping would raise terms-of-use questions inappropriate for coursework |
| Match Charting Project | Still available and the only source for winners/unforced errors, but point-by-point for a hand-charted subset — wrong grain, and too small for this schema |

### G3. Cleaning and transformation required

1. Concatenate ten season files; add a `SeasonYear` column.
2. Filter to the five in-scope category codes (§F6).
3. Build dimension tables from distinct values — surfaces, rounds, categories, tournaments, editions.
4. Convert `YYYYMMDD` integers to real dates.
5. Split each match row into one `MATCHES` row plus two `MATCH_STATS` rows (the un-pivot that fixes the repeating group).
6. Extract distinct `(player, tourney_date, rank, points)` into `RANKINGS`.
7. Extract distinct `(edition, player, seed, entry)` into `TOURNAMENT_ENTRIES`.
8. Parse `ScoreText` into `MATCH_SETS` and derive `MatchStatus`.
9. Assign surrogate keys and rewrite foreign keys.
10. Emit clean CSVs for loading into both platforms.

One Python script, run once, output committed to `data/processed/`. **Both databases load from the same generated CSVs** — this is what guarantees Access and Oracle hold identical data, and it is a point worth making in the presentation.

### G4. Still to source

- **IOC country codes → names** (~90 rows). Wikipedia's IOC country code list, or hand-build from codes actually present.
- **ATP points schedule** (~60 rows) if `POINTS_SCHEDULE` is built.
- **Grand Slam prize pools** (40 values) if §F5 item 1 is done.
- **Tournament city/country** (~65 rows) — optional enrichment.

Roughly 200 hand-entered reference rows total. All citable, all bounded.

---

## H. Recommended dataset scope

**ATP tour-level singles, 2015–2024, ten seasons, categories G/M/500/250/F.**

| Table | Estimated rows |
|---|---|
| MATCHES | ~25,000–27,000 |
| MATCH_STATS | ~50,000–54,000 |
| MATCH_SETS | ~65,000–70,000 |
| TOURNAMENT_ENTRIES | ~25,000 |
| RANKINGS | ~30,000–45,000 |
| PLAYERS | ~800–1,000 |
| TOURNAMENT_EDITIONS | ~650 |
| TOURNAMENTS | ~70 |
| Lookups combined | ~120 |
| **Total** | **~200,000** |

Northwind is roughly 3,300 rows across 8 core tables. This is fourteen tables and about sixty times the data, comfortably inside Access's 2 GB and Oracle XE's 12 GB limits, and small enough that a full reload takes seconds.

**Why ten seasons:** enough for ranking progression, career arcs, and a real generational transition (Djokovic/Nadal/Federer into Alcaraz/Sinner) — which makes the demonstration interesting rather than merely correct. Volume costs nothing extra because loading is scripted; the cost is edge cases, and those are the same for one season or ten.

**Fallback if the schedule slips:** 2020–2024, five seasons, ~13,000 matches. Same schema, one line changed in the ETL.

**Do not include:** Challengers, qualifying, futures, doubles, Davis Cup, Olympics. Each multiplies rows without adding a single new concept.

---

## I. Access + Oracle portability risks

Flagged now, solved in Phase 2.

**Reserved words — rename before writing any DDL**

| Avoid | Use | Reserved in |
|---|---|---|
| `ORDER` | `RoundSequence` | Both |
| `YEAR` | `EditionYear` | Access |
| `DATE` | `StartDate`, `RankingDate` | Both |
| `NAME` | `FullName`, `CountryName` | Access |
| `LEVEL` | `CategoryCode` | Oracle |
| `NUMBER` | `MatchNum` | Oracle |
| `PERCENT`, `VALUE`, `SIZE` | — | Both |

**Type mapping**

| Logical | Oracle | Access |
|---|---|---|
| int | `NUMBER(10)` | Long Integer |
| decimal(12,2) | `NUMBER(12,2)` | Currency or Double |
| varchar(n) | `VARCHAR2(n)` | Short Text |
| date | `DATE` | Date/Time |
| flag | `NUMBER(1)` + CHECK | Yes/No |

Access's Yes/No is −1/0, Oracle's flag is 1/0 — normalize in the ETL and document it.

**The bigger risks**

1. **Surrogate key generation.** Access AutoNumber and Oracle identity/sequences behave differently and would produce different key values. **Assigning keys in the ETL avoids this entirely** — both databases load identical integers. This is the single most important portability decision in the project.
2. **CHECK constraints.** Oracle supports them in DDL directly; Access exposes Validation Rules in the GUI and supports true CHECK constraints only through DDL executed in ANSI-92 mode. Needs research and a documented workaround — good User Guide material.
3. **SQL dialect.** `CASE` vs `IIF`/`Switch`; `||` vs `&`; `FETCH FIRST`/`ROWNUM` vs `TOP` (and `TOP` returns ties); `#2024-01-15#` date literals vs `TO_DATE`; `NVL` vs `Nz`. Access has no CTEs, no window functions, and no `FULL OUTER JOIN` — **keep every analytical query inside that intersection** so both platforms can run logically equivalent SQL. Anything requiring a window function should be rewritten as a correlated subquery.
4. **Nested joins.** Access requires explicit parentheses around multi-table joins. With fourteen tables this will bite; expect to rewrite joins that Oracle accepts unchanged.
5. **Views.** Oracle has real views; Access has saved queries, which behave similarly but cannot be granted permissions or nested as deeply.
6. **Division by zero.** Win percentages need `NULLIF` on the denominator in Oracle and `IIF` guards in Access.
7. **Composite primary keys** on three tables are supported in both, but Access form and subform wizards handle them less gracefully. If a form becomes painful, that specific table can get a surrogate key with a UNIQUE constraint — a local fix, not a schema-wide retreat.

---

## J. Proposed schedule to October 8

Four weeks. Dates assume you start the week of September 9.

| Window | Work | Done when |
|---|---|---|
| **Sep 9–12** | You review this document and decide the open questions in §K. Build reference data: countries, rounds, categories, surfaces, points schedule | Lookup CSVs exist |
| **Sep 13–17** | Write the ETL. Download ten seasons, transform, emit clean CSVs. Verify row counts, orphans, and constraint violations *before* loading anything | `data/processed/` populated and validated |
| **Sep 18–23** | **Oracle first.** DDL, constraints, load, then the core queries and views | Oracle DB answers every §E2 query |
| **Sep 24–29** | **Access second.** Tables, Relationships window, load the same CSVs, port queries, build forms and reports | Access matches Oracle's answers |
| **Sep 30–Oct 3** | Cross-platform verification: same query, both platforms, same numbers. Document every dialect difference as you hit it | Parity test sheet complete |
| **Oct 4–6** | Write the User Guide — Introduction/History, User Guide, Demonstration Walkthrough. Screenshots into appendices | Draft complete |
| **Oct 7** | Rehearse the demo end to end. Time it against 15–20 minutes | Runs clean twice |
| **Oct 8** | Final PDF, submit ≥4 hours before the presentation slot | Submitted |

**Oracle before Access is deliberate.** Access will silently accept things Oracle rejects — missing constraints, type coercions, orphaned rows. Building Oracle first surfaces those while the data is still in CSV form and cheap to fix.

**Slack:** if week two runs long, cut `MATCH_SETS` (§F3) and drop to five seasons (§H). Both are one-line changes.

---

## K. Open questions and risks

**Needs your decision before Phase 2**

1. **Ten seasons (2015–2024) or five (2020–2024)?** Recommend ten.
2. **Build `MATCH_SETS`?** Recommend yes — best analytical payoff for the effort, and first to cut if needed.
3. **Build `POINTS_SCHEDULE`?** Recommend yes — it is ~60 hand-entered rows and it replaces prize money as the reward metric.
4. **Hand-enter Grand Slam prize pools (40 values)?** Recommend yes — keeps a promise from the approved proposal at bounded cost.
5. **Hand-enter tournament locations (~65 rows)?** Optional. Do it only if week three runs ahead of schedule.
6. **Are you required to name the textbook concepts against a specific edition?** If you tell me the textbook and edition, I will map §E and §I to its chapters for the User Guide.

**Risks**

| Risk | Likelihood | Mitigation |
|---|---|---|
| TML source disappears as Sackmann's did | Low, but it just happened to the other one | **Download all ten seasons this week and commit them to the repo.** Do not stream at build time |
| Oracle XE install/connection trouble | Medium | Attempt the install this week, not in week three |
| Access CHECK constraint support is worse than expected | Medium | Fall back to Validation Rules and document the difference — that *is* a finding |
| Category code `A` needs case-by-case mapping | Low | Excluded from scope (§F6) |
| Tournament name drift across seasons splits one event into two | Medium | Verify distinct tournament names after ETL; add a manual alias map if needed |
| Access form complexity on composite-PK tables | Low | Surrogate key on that one table |

**Assumption you should confirm:** that a database whose analytics center on ranking points rather than prize money still satisfies your reading of the approved proposal. I believe it does, and §F5 explains why, but you know your professor's expectations better than I do — and if it matters to him, it is worth one line in your next email rather than a surprise in the User Guide.
