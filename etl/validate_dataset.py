"""
Validation gate for data/processed/.

Every check here is something the database would otherwise reject at load time
(or, worse, accept and silently answer wrong). Run this before building either
database - it is much cheaper to fix a CSV than a loaded schema.

Run:  python etl/validate_dataset.py
Exit code 0 = safe to load.
"""

import csv, os, sys, collections, datetime

OUT = os.path.join("data", "processed")
errors, warnings = [], []


def load(name):
    with open(os.path.join(OUT, name + ".csv"), encoding="utf-8") as f:
        return list(csv.DictReader(f))


def err(msg):
    errors.append(msg)


def warn(msg):
    warnings.append(msg)


def check_pk(rows, cols, table):
    seen = set()
    dups = 0
    for r in rows:
        k = tuple(r[c] for c in cols)
        if k in seen:
            dups += 1
        seen.add(k)
    if dups:
        err("%s: %d duplicate primary keys on %s" % (table, dups, "+".join(cols)))


def check_fk(child, ccol, parent_keys, ctable, ptable, optional=False):
    bad = 0
    for r in child:
        v = r[ccol]
        if v == "" or v is None:
            if not optional:
                bad += 1
            continue
        if v not in parent_keys:
            bad += 1
    if bad:
        err("%s.%s: %d rows do not resolve to %s" % (ctable, ccol, bad, ptable))


def main():
    print("Loading processed tables...")
    T = {n: load(n) for n in [
        "TOURS", "COUNTRIES", "SURFACES", "ROUNDS", "TOURNAMENT_CATEGORIES",
        "PLAYERS", "TOURNAMENTS", "TOURNAMENT_EDITIONS", "TOURNAMENT_ENTRIES",
        "MATCHES", "MATCH_SETS", "MATCH_STATS", "RANKINGS"]}
    for n, rows in T.items():
        print("   %-24s %7d" % (n, len(rows)))

    ids = lambda n, c: {r[c] for r in T[n]}

    # ---------------------------------------------------------- primary keys
    print("\n[1] Primary keys")
    check_pk(T["TOURS"], ["TourID"], "TOURS")
    check_pk(T["COUNTRIES"], ["CountryID"], "COUNTRIES")
    check_pk(T["SURFACES"], ["SurfaceID"], "SURFACES")
    check_pk(T["ROUNDS"], ["RoundID"], "ROUNDS")
    check_pk(T["TOURNAMENT_CATEGORIES"], ["CategoryID"], "TOURNAMENT_CATEGORIES")
    check_pk(T["PLAYERS"], ["PlayerID"], "PLAYERS")
    check_pk(T["TOURNAMENTS"], ["TournamentID"], "TOURNAMENTS")
    check_pk(T["TOURNAMENT_EDITIONS"], ["EditionID"], "TOURNAMENT_EDITIONS")
    check_pk(T["TOURNAMENT_ENTRIES"], ["EditionID", "PlayerID"], "TOURNAMENT_ENTRIES")
    check_pk(T["MATCHES"], ["MatchID"], "MATCHES")
    check_pk(T["MATCH_SETS"], ["MatchID", "SetNumber"], "MATCH_SETS")
    check_pk(T["MATCH_STATS"], ["MatchID", "PlayerID"], "MATCH_STATS")
    check_pk(T["RANKINGS"], ["PlayerID", "RankingDate"], "RANKINGS")

    # -------------------------------------------------------------- uniques
    print("[2] Unique constraints")
    for tbl, cols in [("COUNTRIES", ["IOCCode"]), ("SURFACES", ["SurfaceName"]),
                      ("ROUNDS", ["RoundCode"]), ("ROUNDS", ["RoundSequence"]),
                      ("TOURNAMENT_CATEGORIES", ["CategoryCode"]),
                      ("PLAYERS", ["TourID", "SourcePlayerID"]),
                      ("TOURNAMENTS", ["TourID", "TournamentName"]),
                      ("TOURNAMENT_EDITIONS", ["SourceTourneyID"]),
                      ("TOURNAMENT_EDITIONS", ["TournamentID", "EditionYear"]),
                      ("MATCHES", ["EditionID", "MatchNum"])]:
        seen, d = set(), 0
        for r in T[tbl]:
            k = tuple(r[c] for c in cols)
            if k in seen:
                d += 1
            seen.add(k)
        if d:
            err("%s: %d duplicates on UNIQUE(%s)" % (tbl, d, ",".join(cols)))

    # --------------------------------------------------------- foreign keys
    print("[3] Foreign keys")
    tour, ctry = ids("TOURS", "TourID"), ids("COUNTRIES", "CountryID")
    surf, rnd = ids("SURFACES", "SurfaceID"), ids("ROUNDS", "RoundID")
    cat, play = ids("TOURNAMENT_CATEGORIES", "CategoryID"), ids("PLAYERS", "PlayerID")
    trn, edi = ids("TOURNAMENTS", "TournamentID"), ids("TOURNAMENT_EDITIONS", "EditionID")
    mat = ids("MATCHES", "MatchID")

    check_fk(T["PLAYERS"], "TourID", tour, "PLAYERS", "TOURS")
    check_fk(T["PLAYERS"], "CountryID", ctry, "PLAYERS", "COUNTRIES", optional=True)
    check_fk(T["TOURNAMENTS"], "TourID", tour, "TOURNAMENTS", "TOURS")
    check_fk(T["TOURNAMENT_EDITIONS"], "TournamentID", trn, "TOURNAMENT_EDITIONS", "TOURNAMENTS")
    check_fk(T["TOURNAMENT_EDITIONS"], "SurfaceID", surf, "TOURNAMENT_EDITIONS", "SURFACES")
    check_fk(T["TOURNAMENT_EDITIONS"], "CategoryID", cat, "TOURNAMENT_EDITIONS", "TOURNAMENT_CATEGORIES")
    check_fk(T["TOURNAMENT_ENTRIES"], "EditionID", edi, "TOURNAMENT_ENTRIES", "TOURNAMENT_EDITIONS")
    check_fk(T["TOURNAMENT_ENTRIES"], "PlayerID", play, "TOURNAMENT_ENTRIES", "PLAYERS")
    check_fk(T["MATCHES"], "EditionID", edi, "MATCHES", "TOURNAMENT_EDITIONS")
    check_fk(T["MATCHES"], "RoundID", rnd, "MATCHES", "ROUNDS")
    check_fk(T["MATCHES"], "WinnerID", play, "MATCHES", "PLAYERS")
    check_fk(T["MATCHES"], "LoserID", play, "MATCHES", "PLAYERS")
    check_fk(T["MATCH_SETS"], "MatchID", mat, "MATCH_SETS", "MATCHES")
    check_fk(T["MATCH_STATS"], "MatchID", mat, "MATCH_STATS", "MATCHES")
    check_fk(T["MATCH_STATS"], "PlayerID", play, "MATCH_STATS", "PLAYERS")
    check_fk(T["RANKINGS"], "PlayerID", play, "RANKINGS", "PLAYERS")

    # ------------------------------------------------------ check constraints
    print("[4] CHECK constraints")
    n = sum(1 for r in T["MATCHES"] if r["WinnerID"] == r["LoserID"])
    if n:
        err("MATCHES: %d rows where WinnerID = LoserID" % n)

    n = sum(1 for r in T["MATCHES"] if r["BestOf"] not in ("3", "5"))
    if n:
        err("MATCHES: %d rows where BestOf not in (3,5)" % n)

    n = sum(1 for r in T["MATCHES"]
            if r["MatchStatus"] not in ("Completed", "Retired", "Walkover", "Defaulted", "Unknown"))
    if n:
        err("MATCHES: %d rows with unexpected MatchStatus" % n)

    n = sum(1 for r in T["MATCH_SETS"] if not (1 <= int(r["SetNumber"]) <= 5))
    if n:
        err("MATCH_SETS: %d rows with SetNumber outside 1-5" % n)

    for col in ["Aces", "DoubleFaults", "ServePoints", "FirstServesIn",
                "FirstServePointsWon", "SecondServePointsWon", "ServeGames",
                "BreakPointsSaved", "BreakPointsFaced"]:
        n = sum(1 for r in T["MATCH_STATS"] if r[col] != "" and int(r[col]) < 0)
        if n:
            err("MATCH_STATS.%s: %d negative values" % (col, n))

    n = sum(1 for r in T["MATCH_STATS"]
            if r["FirstServesIn"] != "" and r["ServePoints"] != ""
            and int(r["FirstServesIn"]) > int(r["ServePoints"]))
    if n:
        err("MATCH_STATS: %d rows where FirstServesIn > ServePoints" % n)

    n = sum(1 for r in T["MATCH_STATS"]
            if r["BreakPointsSaved"] != "" and r["BreakPointsFaced"] != ""
            and int(r["BreakPointsSaved"]) > int(r["BreakPointsFaced"]))
    if n:
        err("MATCH_STATS: %d rows where BreakPointsSaved > BreakPointsFaced" % n)

    n = sum(1 for r in T["RANKINGS"] if int(r["RankPosition"]) < 1)
    if n:
        err("RANKINGS: %d rows with RankPosition < 1" % n)

    # ---------------------------------------------- business-rule integrity
    print("[5] Business rules")

    # MATCH_STATS.PlayerID must be the winner or loser of that match.
    # This cannot be expressed as a simple CHECK constraint in either platform,
    # so it is enforced here and documented in the User Guide.
    sides = {r["MatchID"]: (r["WinnerID"], r["LoserID"]) for r in T["MATCHES"]}
    n = sum(1 for r in T["MATCH_STATS"]
            if r["MatchID"] in sides and r["PlayerID"] not in sides[r["MatchID"]])
    if n:
        err("MATCH_STATS: %d rows whose player did not play that match" % n)

    # Every match participant should have a TOURNAMENT_ENTRIES row.
    ent = {(r["EditionID"], r["PlayerID"]) for r in T["TOURNAMENT_ENTRIES"]}
    ed_of = {r["MatchID"]: r["EditionID"] for r in T["MATCHES"]}
    miss = 0
    for r in T["MATCHES"]:
        for c in ("WinnerID", "LoserID"):
            if (r["EditionID"], r[c]) not in ent:
                miss += 1
    if miss:
        err("MATCHES: %d participant slots with no TOURNAMENT_ENTRIES row" % miss)

    # Stats rows per match should be 0 or 2, never 1.
    per = collections.Counter(r["MatchID"] for r in T["MATCH_STATS"])
    odd = sum(1 for v in per.values() if v not in (0, 2))
    if odd:
        warn("MATCH_STATS: %d matches have exactly one stats row (opponent missing)" % odd)

    # Every completed match should have at least one parsed set.
    with_sets = {r["MatchID"] for r in T["MATCH_SETS"]}
    n = sum(1 for r in T["MATCHES"]
            if r["MatchStatus"] == "Completed" and r["MatchID"] not in with_sets)
    if n:
        warn("MATCHES: %d completed matches produced no MATCH_SETS rows" % n)

    # Exactly one final per edition (round-robin events aside).
    fin_round = {r["RoundID"] for r in T["ROUNDS"] if r["RoundCode"] == "F"}
    finals = collections.Counter(r["EditionID"] for r in T["MATCHES"] if r["RoundID"] in fin_round)
    multi = [e for e, c in finals.items() if c > 1]
    if multi:
        err("TOURNAMENT_EDITIONS: %d editions have more than one Final" % len(multi))
    no_final = [r["EditionID"] for r in T["TOURNAMENT_EDITIONS"] if finals.get(r["EditionID"], 0) == 0]
    if no_final:
        warn("TOURNAMENT_EDITIONS: %d editions have no Final match" % len(no_final))

    # Dates
    # EditionYear is the ATP season, which can legitimately begin in the last
    # days of the previous calendar year (the 2019 season opened 2018-12-31).
    bad, straddle = 0, 0
    for r in T["TOURNAMENT_EDITIONS"]:
        try:
            d = datetime.date.fromisoformat(r["StartDate"])
            y = int(r["EditionYear"])
            if d.year == y:
                pass
            elif d.year == y - 1 and d.month == 12:
                straddle += 1
            else:
                bad += 1
        except Exception:
            bad += 1
    if bad:
        err("TOURNAMENT_EDITIONS: %d rows with bad StartDate or year mismatch" % bad)
    if straddle:
        warn("TOURNAMENT_EDITIONS: %d editions start in December of the prior "
             "calendar year (season-boundary events - expected)" % straddle)

    # ------------------------------------------------------------- summary
    print("\n" + "=" * 60)
    if warnings:
        print("WARNINGS (%d) - expected, but know they are there:" % len(warnings))
        for w in warnings:
            print("   ~ " + w)
    if errors:
        print("\nERRORS (%d) - fix before loading:" % len(errors))
        for e in errors:
            print("   X " + e)
        print("=" * 60)
        return 1
    print("All integrity checks passed. Safe to load.")
    print("=" * 60)
    return 0


if __name__ == "__main__":
    sys.exit(main())
