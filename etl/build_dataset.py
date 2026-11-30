"""
Professional Tennis Analytics Database - ETL
CSC 5023 Advanced Database Systems

Reads the raw TML-Database season files and player master from data/raw/,
decomposes the denormalized 50-column match rows into the 3NF relational
tables described in design/PHASE1_DESIGN.md, and writes load-ready CSVs to
data/processed/.

Both the Access and the Oracle databases load from these same output files,
which is what guarantees the two implementations hold identical data.

Run:  python etl/build_dataset.py
"""

import csv, os, re, sys, collections, datetime

RAW = os.path.join("data", "raw")
OUT = os.path.join("data", "processed")
REF = os.path.join("data", "reference")

SEASONS = list(range(2015, 2025))

# Scope decision (PHASE1_DESIGN.md section F6): tour-level singles only.
# Davis Cup (D), Olympics (O) and legacy/exhibition (A) are excluded - they
# have no ranking points and/or team formats that break round derivation.
KEEP_LEVELS = {"G", "M", "500", "250", "F"}

# The Next Gen ATP Finals is a development exhibition using first-to-four-games
# sets and a 3rd/4th place playoff. Its scoring breaks MATCH_SETS semantics and
# it awards no ranking points, so it is out of scope.
EXCLUDE_TOURNAMENTS = {"Next Gen ATP Finals"}

# The source names the same recurring event differently across seasons. Without
# this map one tournament becomes several, and "tournament champions by year"
# silently under-reports. Only genuine renames/respellings are merged here -
# Cologne 1/2, Adelaide-2 and the 2021 Melbourne events really were separate
# tournaments held in the same city and are deliberately left alone.
TOURNAMENT_ALIASES = {
    "Tour Finals":      "ATP Finals",
    "ATP Tour Finals":  "ATP Finals",
    "Rio De Janeiro":   "Rio de Janeiro",
    "Winston Salem":    "Winston-Salem",
    "Nur-Sultan":       "Astana",
    "New York":         "New York Open",
    "Adelaide-1":       "Adelaide",
}

CATEGORY_NAMES = {
    "G":   ("Grand Slam",     1),
    "M":   ("Masters 1000",   0),
    "500": ("ATP 500",        0),
    "250": ("ATP 250",        0),
    "F":   ("ATP Tour Finals", 0),
}

# RoundSequence drives "reached at least the quarterfinals" comparisons.
# Named RoundSequence, not RoundOrder - ORDER is reserved in both platforms.
ROUND_DEFS = [
    ("R128", "Round of 128",   1),
    ("R64",  "Round of 64",    2),
    ("R32",  "Round of 32",    3),
    ("R16",  "Round of 16",    4),
    ("RR",   "Round Robin",    5),
    ("QF",   "Quarterfinal",   6),
    ("SF",   "Semifinal",      7),
    ("F",    "Final",          8),
]

# IOC code -> country name. Verify against an IOC reference before citing;
# any code missing here is reported at the end of the run.
IOC = {
"ARG":"Argentina","AUS":"Australia","AUT":"Austria","BAR":"Barbados","BEL":"Belgium",
"BIH":"Bosnia and Herzegovina","BLR":"Belarus","BOL":"Bolivia","BRA":"Brazil","BUL":"Bulgaria",
"CAN":"Canada","CHI":"Chile","CHN":"China","COL":"Colombia","CRC":"Costa Rica","CRO":"Croatia",
"CYP":"Cyprus","CZE":"Czech Republic","DEN":"Denmark","DOM":"Dominican Republic","ECU":"Ecuador",
"EGY":"Egypt","ESA":"El Salvador","ESP":"Spain","EST":"Estonia","FIN":"Finland","FRA":"France",
"GBR":"Great Britain","GEO":"Georgia","GER":"Germany","GRE":"Greece","GUA":"Guatemala",
"HKG":"Hong Kong","HUN":"Hungary","INA":"Indonesia","IND":"India","IRI":"Iran","IRL":"Ireland",
"ISR":"Israel","ITA":"Italy","JAM":"Jamaica","JPN":"Japan","KAZ":"Kazakhstan","KOR":"South Korea",
"KUW":"Kuwait","LAT":"Latvia","LBN":"Lebanon","LTU":"Lithuania","LUX":"Luxembourg","MAR":"Morocco",
"MDA":"Moldova","MEX":"Mexico","MKD":"North Macedonia","MON":"Monaco","MNE":"Montenegro",
"NED":"Netherlands","NOR":"Norway","NZL":"New Zealand","PAK":"Pakistan","PAR":"Paraguay",
"PER":"Peru","PHI":"Philippines","POL":"Poland","POR":"Portugal","PUR":"Puerto Rico","QAT":"Qatar",
"ROU":"Romania","RSA":"South Africa","RUS":"Russia","SLO":"Slovenia","SMR":"San Marino",
"SRB":"Serbia","SUI":"Switzerland","SVK":"Slovakia","SWE":"Sweden","SYR":"Syria","THA":"Thailand",
"TPE":"Chinese Taipei","TUN":"Tunisia","TUR":"Turkey","UAE":"United Arab Emirates","UKR":"Ukraine",
"URU":"Uruguay","USA":"United States","UZB":"Uzbekistan","VEN":"Venezuela","VIE":"Vietnam",
"ZIM":"Zimbabwe","ALG":"Algeria","ARM":"Armenia","AZE":"Azerbaijan","BAH":"Bahamas",
"CIV":"Ivory Coast","CUB":"Cuba","ISL":"Iceland","MAS":"Malaysia","MLT":"Malta","NGR":"Nigeria",
"OMA":"Oman","PAN":"Panama","SGP":"Singapore","TTO":"Trinidad and Tobago","PHL":"Philippines",
"PRK":"North Korea","PLE":"Palestine","PAL":"Palestine","PNG":"Papua New Guinea",
"JOR":"Jordan",
}

SET_RE  = re.compile(r"^(\d+)-(\d+)(?:\((\d+)\))?$")
MTB_RE  = re.compile(r"^\[(\d+)-(\d+)\]$")


def log(msg):
    print(msg, flush=True)


def s(v):
    return (v or "").strip().strip('"')


def as_int(v, lo=None, hi=None):
    v = s(v)
    if v in ("", "-", "NA"):
        return None
    try:
        n = int(float(v))
    except ValueError:
        return None
    if lo is not None and n < lo:
        return None
    if hi is not None and n > hi:
        return None
    return n


def as_date(v):
    """Source dates are YYYYMMDD integers."""
    v = s(v)
    if len(v) != 8 or not v.isdigit():
        return None
    try:
        return datetime.date(int(v[:4]), int(v[4:6]), int(v[6:]))
    except ValueError:
        return None


def parse_score(score):
    """
    Returns (status, [set rows]).

    Sets are recorded from the match winner's perspective: WinnerGames is the
    games won by the player who won the match. TiebreakLoserPoints is the points
    scored by the loser OF THAT TIEBREAK, which is the notation the source uses.
    """
    txt = s(score)
    if not txt:
        return "Unknown", []
    upper = txt.upper()
    if "W/O" in upper or "WO " == upper[:3]:
        status = "Walkover"
    elif "DEF" in upper:
        status = "Defaulted"
    elif "RET" in upper:
        status = "Retired"
    else:
        status = "Completed"

    sets, n = [], 0
    for tok in txt.split():
        m = SET_RE.match(tok)
        if m:
            n += 1
            sets.append({
                "SetNumber": n,
                "WinnerGames": int(m.group(1)),
                "LoserGames": int(m.group(2)),
                "TiebreakLoserPoints": int(m.group(3)) if m.group(3) else None,
                "IsMatchTiebreak": 0,
            })
            continue
        m = MTB_RE.match(tok)
        if m:
            n += 1
            sets.append({
                "SetNumber": n,
                "WinnerGames": int(m.group(1)),
                "LoserGames": int(m.group(2)),
                "TiebreakLoserPoints": None,
                "IsMatchTiebreak": 1,
            })
    if n > 5:                       # defensive: never seen, but keep the CHECK honest
        sets = sets[:5]
    return status, sets


def write_csv(name, header, rows):
    path = os.path.join(OUT, name + ".csv")
    with open(path, "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(header)
        w.writerows(rows)
    log("    %-24s %7d rows" % (name + ".csv", len(rows)))


def main():
    for d in (OUT, REF):
        os.makedirs(d, exist_ok=True)

    # ------------------------------------------------------------------ load
    log("\n[1] Reading raw season files")
    raw = []
    for y in SEASONS:
        p = os.path.join(RAW, "%d.csv" % y)
        with open(p, encoding="utf8", errors="replace") as f:
            rows = list(csv.DictReader(f))
        kept = [r for r in rows
                if s(r["tourney_level"]) in KEEP_LEVELS
                and s(r["tourney_name"]) not in EXCLUDE_TOURNAMENTS]
        raw.extend(kept)
        log("    %d  %5d rows -> %5d in scope" % (y, len(rows), len(kept)))
    log("    TOTAL in scope: %d matches" % len(raw))

    # ------------------------------------------------------------- lookups
    log("\n[2] Building lookup tables")

    tours = [(1, "ATP", "ATP Tour"), (2, "WTA", "WTA Tour")]
    TOUR_ATP = 1

    surfaces, surf_id = [], {}
    for nm in sorted({s(r["surface"]) or "Unknown" for r in raw}):
        surf_id[nm] = len(surf_id) + 1
        surfaces.append((surf_id[nm], nm))

    rounds, round_id = [], {}
    for code, nm, seq in ROUND_DEFS:
        round_id[code] = len(round_id) + 1
        rounds.append((round_id[code], code, nm, seq))

    cats, cat_id = [], {}
    for code in ["G", "M", "500", "250", "F"]:
        nm, is_gs = CATEGORY_NAMES[code]
        cat_id[code] = len(cat_id) + 1
        cats.append((cat_id[code], code, nm, is_gs))

    # -------------------------------------------------------------- players
    log("\n[3] Building PLAYERS")
    master = {}
    with open(os.path.join(RAW, "ATP_Database.csv"), encoding="utf8", errors="replace") as f:
        for r in csv.DictReader(f):
            master[s(r["id"])] = r

    used = set()
    for r in raw:
        used.add(s(r["winner_id"]))
        used.add(s(r["loser_id"]))
    missing = sorted(p for p in used if p not in master)
    log("    distinct players in scope : %d" % len(used))
    log("    unmatched in player master: %d" % len(missing))

    # height falls back to the per-match height when the master is blank
    ht_fallback = {}
    for r in raw:
        for side in ("winner", "loser"):
            pid = s(r[side + "_id"])
            h = as_int(r[side + "_ht"], 140, 230)
            if h and pid not in ht_fallback:
                ht_fallback[pid] = h

    countries, country_id = [], {}
    unknown_ioc = set()

    def country_key(code):
        code = s(code).upper()
        if not code:
            return None
        if code not in country_id:
            nm = IOC.get(code)
            if nm is None:
                unknown_ioc.add(code)
                nm = code
            country_id[code] = len(country_id) + 1
            countries.append((country_id[code], code, nm))
        return country_id[code]

    players, player_id = [], {}
    for src in sorted(used):
        m = master.get(src, {})
        full = s(m.get("player")) or s(m.get("atpname")) or "Unknown %s" % src
        parts = full.split(" ", 1)
        first = parts[0] if len(parts) == 2 else None
        last = parts[1] if len(parts) == 2 else full
        pid = len(player_id) + 1
        player_id[src] = pid
        players.append((
            pid, TOUR_ATP, src, full, first, last,
            country_key(m.get("ioc")),
            as_date(m.get("birthdate")) or "",
            as_int(m.get("height"), 140, 230) or ht_fallback.get(src) or "",
            (s(m.get("hand")) or "")[:1] or "",
            (s(m.get("backhand")) or "")[:1] or "",
            as_int(m.get("turnedpro"), 1960, 2026) or "",
        ))

    # -------------------------------------------- tournaments and editions
    log("\n[4] Building TOURNAMENTS and TOURNAMENT_EDITIONS")
    tourn_id, tournaments = {}, []
    ed_id, editions = {}, []
    for r in raw:
        nm = s(r["tourney_name"])
        nm = TOURNAMENT_ALIASES.get(nm, nm)
        if nm not in tourn_id:
            tourn_id[nm] = len(tourn_id) + 1
            tournaments.append((tourn_id[nm], TOUR_ATP, nm))
        src_ed = s(r["tourney_id"])
        if src_ed not in ed_id:
            d = as_date(r["tourney_date"])
            # The season year comes from the source tournament id, not from the
            # start date: the 2019 season opened on 2018-12-31, so deriving the
            # year from StartDate would file Brisbane, Doha and Pune under 2018
            # twice and break UNIQUE(TournamentID, EditionYear).
            season = src_ed.split("-")[0]
            year = int(season) if season.isdigit() and len(season) == 4 else (d.year if d else None)
            ed_id[src_ed] = len(ed_id) + 1
            editions.append((
                ed_id[src_ed], tourn_id[nm], year, src_ed,
                d or "", surf_id[s(r["surface"]) or "Unknown"],
                cat_id[s(r["tourney_level"])],
                as_int(r["draw_size"]) or "",
                1 if s(r.get("indoor")).upper() == "I" else 0,
                "", "",                       # PrizePoolAmount, PrizePoolCurrency
            ))

    # ------------------------------------------------------ matches + child
    log("\n[5] Building MATCHES, MATCH_SETS, MATCH_STATS")
    matches, msets, mstats = [], [], []
    seen_match, dup_match = set(), 0
    status_counts = collections.Counter()
    stat_fixes = collections.Counter()
    rank_obs = {}

    STAT_COLS = ["ace", "df", "svpt", "1stIn", "1stWon", "2ndWon", "SvGms", "bpSaved", "bpFaced"]

    mid = 0
    for r in raw:
        ed = ed_id[s(r["tourney_id"])]
        num = as_int(r["match_num"])
        key = (ed, num)
        if num is None or key in seen_match:
            dup_match += 1
            continue
        seen_match.add(key)
        mid += 1

        w = player_id[s(r["winner_id"])]
        l = player_id[s(r["loser_id"])]
        rcode = s(r["round"])
        if rcode not in round_id:
            continue
        status, sets = parse_score(r["score"])
        status_counts[status] += 1

        matches.append((
            mid, ed, round_id[rcode], num, w, l,
            s(r["score"]), as_int(r["best_of"]) or 3,
            as_int(r["minutes"], 1, 600) or "", status,
        ))

        for st in sets:
            msets.append((mid, st["SetNumber"], st["WinnerGames"], st["LoserGames"],
                          st["TiebreakLoserPoints"] if st["TiebreakLoserPoints"] is not None else "",
                          st["IsMatchTiebreak"]))

        for pref, pid in (("w_", w), ("l_", l)):
            vals = [as_int(r.get(pref + c)) for c in STAT_COLS]
            # Two rows in ten seasons are internally impossible (more first
            # serves in than points played; more break points saved than faced).
            # Null the offending values rather than invent a correction - the
            # CHECK constraints in both databases would otherwise reject them.
            ace, df, svpt, fin, fwon, swon, sgms, bsv, bfc = vals
            if fin is not None and svpt is not None and fin > svpt:
                vals[3] = vals[4] = None
                stat_fixes["FirstServesIn > ServePoints"] += 1
            if bsv is not None and bfc is not None and bsv > bfc:
                vals[7] = None
                stat_fixes["BreakPointsSaved > BreakPointsFaced"] += 1
            if any(v is not None for v in vals):
                mstats.append(tuple([mid, pid] + ["" if v is None else v for v in vals]))

        # ranking observations: (player, tournament start date)
        d = as_date(r["tourney_date"])
        if d:
            for side, pid in (("winner", w), ("loser", l)):
                rk = as_int(r[side + "_rank"], 1, 5000)
                pts = as_int(r[side + "_rank_points"], 0, 20000)
                if rk:
                    rank_obs.setdefault((pid, d), (rk, pts))

    rankings = [(p, d, rk, "" if pts is None else pts)
                for (p, d), (rk, pts) in sorted(rank_obs.items(), key=lambda x: (x[0][0], x[0][1]))]

    # ------------------------------------------------------------- entries
    log("\n[6] Building TOURNAMENT_ENTRIES")
    entries = {}
    for r in raw:
        ed = ed_id[s(r["tourney_id"])]
        for side in ("winner", "loser"):
            pid = player_id[s(r[side + "_id"])]
            seed = as_int(r[side + "_seed"], 1, 40)
            ent = s(r[side + "_entry"])[:4]
            cur = entries.get((ed, pid))
            if cur is None or (cur[0] is None and seed is not None):
                entries[(ed, pid)] = (seed, ent)
    entry_rows = [(ed, pid, "" if sd is None else sd, en) for (ed, pid), (sd, en) in sorted(entries.items())]

    # --------------------------------------------------------------- write
    log("\n[7] Writing data/processed/")
    write_csv("TOURS", ["TourID", "TourCode", "TourName"], tours)
    write_csv("COUNTRIES", ["CountryID", "IOCCode", "CountryName"], countries)
    write_csv("SURFACES", ["SurfaceID", "SurfaceName"], surfaces)
    write_csv("ROUNDS", ["RoundID", "RoundCode", "RoundName", "RoundSequence"], rounds)
    write_csv("TOURNAMENT_CATEGORIES", ["CategoryID", "CategoryCode", "CategoryName", "IsGrandSlam"], cats)
    write_csv("PLAYERS", ["PlayerID", "TourID", "SourcePlayerID", "FullName", "FirstName", "LastName",
                          "CountryID", "BirthDate", "HeightCm", "PlaysHand", "BackhandStyle",
                          "TurnedProYear"], players)
    write_csv("TOURNAMENTS", ["TournamentID", "TourID", "TournamentName"], tournaments)
    write_csv("TOURNAMENT_EDITIONS", ["EditionID", "TournamentID", "EditionYear", "SourceTourneyID",
                                      "StartDate", "SurfaceID", "CategoryID", "DrawSize", "IsIndoor",
                                      "PrizePoolAmount", "PrizePoolCurrency"], editions)
    write_csv("TOURNAMENT_ENTRIES", ["EditionID", "PlayerID", "Seed", "EntryType"], entry_rows)
    write_csv("MATCHES", ["MatchID", "EditionID", "RoundID", "MatchNum", "WinnerID", "LoserID",
                          "ScoreText", "BestOf", "MinutesDuration", "MatchStatus"], matches)
    write_csv("MATCH_SETS", ["MatchID", "SetNumber", "WinnerGames", "LoserGames",
                             "TiebreakLoserPoints", "IsMatchTiebreak"], msets)
    write_csv("MATCH_STATS", ["MatchID", "PlayerID", "Aces", "DoubleFaults", "ServePoints",
                              "FirstServesIn", "FirstServePointsWon", "SecondServePointsWon",
                              "ServeGames", "BreakPointsSaved", "BreakPointsFaced"], mstats)
    write_csv("RANKINGS", ["PlayerID", "RankingDate", "RankPosition", "RankPoints"], rankings)

    # ------------------------------------------------------------ reporting
    log("\n[8] Load report")
    log("    match status : %s" % dict(status_counts))
    log("    duplicate/unusable match rows skipped: %d" % dup_match)
    log("    impossible stat values nulled: %s" % (dict(stat_fixes) or "none"))
    log("    ranking observation dates: %d" % len({d for _, d in rank_obs}))
    if unknown_ioc:
        log("    !! IOC codes with no name mapping (CountryName = code): %s"
            % ", ".join(sorted(unknown_ioc)))
    if missing:
        log("    !! players not in master (name = 'Unknown <id>'): %s" % ", ".join(missing[:20]))
    log("\nDone.")


if __name__ == "__main__":
    main()
