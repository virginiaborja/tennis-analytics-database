# Presentation Run Sheet
**Professional Tennis Analytics Database · CSC 5023 · Virginia Borja**

**22 slides.** No hidden slides, no appendix, no speaker notes in the file — the
Access walkthrough lives on the printed sheet (`Access Demo Speaker Notes`).

---

## ⚠ You are currently over time

The rubric allows **15–20 minutes**, with a one-minute grace period. Adding the
full thirteen-table walkthrough to the Access demo changed the arithmetic:

| Block | Time |
|---|---|
| Slides 1–15 | 9:40 |
| **Access demo** (13 tables 4:00 + 6 queries 3:20) | **7:20** |
| Oracle demo | 2:00 |
| Slides 18–21 | 2:50 |
| **Total** | **21:50** |

That is roughly **two minutes over**, even using the grace period. Something has to
go. Three options, best first.

### Option A — cut slides 8 and 9 *(recommended, saves 1:30)*

Slides 8 (Associative tables) and 9 (Fact tables) describe six tables that you now
show *live and in detail* in the demo. MATCHES, MATCH_SETS, MATCH_STATS,
TOURNAMENT_ENTRIES and RANKINGS all get their own moment in Access — explaining them
on a slide first makes the demo feel like a repeat.

Keep slide 5 (the four-group map) for orientation, and keep 6 and 7, which cover
tables you pass over quickly.

**New total: 20:20.** Inside the grace period with room to breathe.

### Option B — trim the demo instead *(saves ~1:00)*

Drop `qryComebackWins` (0:25) and move faster through the eight simple tables
(0:35). Keeps every slide, but the demo gets rushed — and the demo is where the
marks are.

**New total: 20:50.** Tight.

### Option C — do both *(saves 2:30)*

**New total: 19:20.** Comfortable, and the safest choice if you tend to run long
when nervous. This is what I would actually do.

---

## Run of show

| # | Slide | Time | Notes |
|---|---|---|---|
| 1 | Title | 0:20 | Name, course, one line |
| 2 | A simple question | 0:50 | **"How many matches has Roger Federer won?"** |
| 3 | Store facts. Derive statistics. | 0:20 | Say it, pause, move |
| 4 | The raw data | 0:50 | Three colour-coded problems |
| 5 | Thirteen tables | 0:40 | Orientation only |
| 6 | Lookup tables | 0:35 | Land RoundSequence |
| 7 | Entity tables | 0:45 | Surface deliberately absent |
| 8 | Associative tables | 0:45 | *candidate to cut* |
| 9 | Fact tables | 0:45 | *candidate to cut* |
| 10 | Normalization | 0:50 | Cite Ramakrishnan |
| 11 | Surface on the edition | 0:50 | Best anomaly example |
| 12 | Both databases hold the same keys | 0:40 | 41 vs 87 |
| 13 | Integrity | 0:40 | 16 relationships, 14 CHECKs |
| 14 | Query layers | 0:40 | No CTEs in Access |
| 15 | qryMatchParticipants | 0:50 | Explain once, reuse all demo |
| **16** | **ACCESS DEMO** | **7:20** | Printed sheet drives this |
| **17** | **ORACLE DEMO** | **2:00** | |
| 18 | Access vs Oracle | 0:50 | Three findings, one surprise |
| 19 | Problems caught | 0:50 | The 2019-season-opened-in-2018 story |
| 20 | Verification | 0:40 | The 2020 line is the strongest |
| 21 | Close | 0:30 | Five numbers, then questions |
| 22 | References | — | Leave up during Q&A |

---

## Access demo — 7:20

Driven by the printed sheet. Order and timings there; summary only here.

**Thirteen tables, 4:00.** Down the navigation pane in order. Nine of them are
5–10 seconds each. Slow down on four:

- **MATCHES** — sort by duration. 396 minutes, 26–24 in the fifth
- **PLAYERS** — Isner 6'10", Anderson 6'8". That is *why* the match took 6½ hours
- **RANKINGS** — Alcaraz 406 → 146 → 132
- **TOURS** — built for WTA, loaded with ATP. Your think-ahead point

**Six queries, 3:20.**

1. `qryDemoParticipantPairs` — one match becomes two rows
2. `qryPlayerCareerRecord` — **Federer 251–50.** Answers the question from slide 2
3. `qryPlayerTournamentResult` — Alcaraz 2024, nothing stored. **Pause here**
4. `qryServeSummary` — Isner 21.5 aces a match, career. Callback to the long match
5. `qryHeadToHead` — type two names, 16 meetings
6. `qryComebackWins` — the only reason MATCH_SETS exists

## Oracle demo — 2:00

1. The same thirteen tables in Oracle DDL (0:20)
2. The same query, the same numbers — same keys, so it is a real comparison (0:40)
3. `IIF` vs `CASE WHEN`; `&` vs `||` (0:30)
4. `COUNT(DISTINCT …)` runs here and does not exist in Access (0:30)

---

## Three lines worth memorising

> "There is no result column anywhere in this database. Add one more match and every
> one of these answers updates itself."

> "Madrid changed surface. If surface sat on the tournament instead of the edition,
> recording that would silently rewrite a decade of history."

> "Row counts prove a load ran. These prove the joins are right."

## Delivery notes

**Close the loop on Federer.** You open by asking how many matches he has won. Query
2 answers it: 251. Say so explicitly — "that question I opened with."

**The Isner/Anderson thread is your spine.** MATCHES shows the 396-minute match,
PLAYERS explains why it happened, and `qryServeSummary` pays it off with his career
ace average. Three separate moments, one story.

**Say the numbers.** 191,411 rows. 24,880 matches. 16 relationships. 14 constraints.

**Pause after the 2020 line.** The database reproduces a pandemic-disrupted season
without being told 2020 was unusual. That is the most quietly impressive thing in
the whole talk and it is easy to rush past.

**If a query fails on stage**, say what it should have returned and move on. There
are no backup slides any more — slides 17 and 18 were removed — so the printed sheet
is your only parachute. Keep it in front of you.

---

## Before you present

- [ ] Open `TennisAnalytics.accdb` and leave it open
- [ ] **Relationships window: add all 13 tables, arrange, Ctrl+S.** It opens empty otherwise
- [ ] Set datasheet font to 14pt+ on the tables and queries you will show
- [ ] Oracle connected, one query already run
- [ ] Printed speaker notes in hand
- [ ] Decide Option A, B or C above — then rehearse twice with a timer
