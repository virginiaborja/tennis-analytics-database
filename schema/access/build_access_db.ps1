# =====================================================================
#  Professional Tennis Analytics Database - Microsoft Access build
#  CSC 5023 Advanced Database Systems
#
#  Creates TennisAnalytics.accdb from data/processed/*.csv:
#    tables -> primary keys -> foreign keys (referential integrity)
#    -> CHECK constraints -> bulk load -> saved queries
#
#  Run:  powershell -ExecutionPolicy Bypass -File access\build_access_db.ps1
# =====================================================================

$ErrorActionPreference = "Stop"

$Root      = Split-Path -Parent $PSScriptRoot
$Processed = Join-Path $Root "data\processed"
$DbPath    = Join-Path $Root "access\TennisAnalytics.accdb"

Write-Output "Root      : $Root"
Write-Output "Processed : $Processed"
Write-Output "Database  : $DbPath"

# ---------------------------------------------------------------- schema.ini
# The Access text driver guesses column types from the first rows, which gets
# nullable numeric columns wrong. schema.ini states them explicitly.
# Date columns are declared Text and converted with DateSerial on insert so the
# import does not depend on the machine's regional date format.

$schema = @{
 "TOURS"                 = @("TourID Long","TourCode Text","TourName Text")
 "COUNTRIES"             = @("CountryID Long","IOCCode Text","CountryName Text")
 "SURFACES"              = @("SurfaceID Long","SurfaceName Text")
 "ROUNDS"                = @("RoundID Long","RoundCode Text","RoundName Text","RoundSequence Long")
 "TOURNAMENT_CATEGORIES" = @("CategoryID Long","CategoryCode Text","CategoryName Text","IsGrandSlam Long")
 "PLAYERS"               = @("PlayerID Long","TourID Long","SourcePlayerID Text","FullName Text",
                             "FirstName Text","LastName Text","CountryID Long","BirthDate Text",
                             "HeightCm Long","PlaysHand Text","BackhandStyle Text","TurnedProYear Long")
 "TOURNAMENTS"           = @("TournamentID Long","TourID Long","TournamentName Text")
 "TOURNAMENT_EDITIONS"   = @("EditionID Long","TournamentID Long","EditionYear Long",
                             "SourceTourneyID Text","StartDate Text","SurfaceID Long","CategoryID Long",
                             "DrawSize Long","IsIndoor Long","PrizePoolAmount Double","PrizePoolCurrency Text")
 "TOURNAMENT_ENTRIES"    = @("EditionID Long","PlayerID Long","Seed Long","EntryType Text")
 "MATCHES"               = @("MatchID Long","EditionID Long","RoundID Long","MatchNum Long",
                             "WinnerID Long","LoserID Long","ScoreText Text","BestOf Long",
                             "MinutesDuration Long","MatchStatus Text")
 "MATCH_SETS"            = @("MatchID Long","SetNumber Long","WinnerGames Long","LoserGames Long",
                             "TiebreakLoserPoints Long","IsMatchTiebreak Long")
 "MATCH_STATS"           = @("MatchID Long","PlayerID Long","Aces Long","DoubleFaults Long",
                             "ServePoints Long","FirstServesIn Long","FirstServePointsWon Long",
                             "SecondServePointsWon Long","ServeGames Long","BreakPointsSaved Long",
                             "BreakPointsFaced Long")
 "RANKINGS"              = @("PlayerID Long","RankingDate Text","RankPosition Long","RankPoints Long")
}

$ini = New-Object System.Text.StringBuilder
foreach ($t in $schema.Keys) {
    [void]$ini.AppendLine("[$t.csv]")
    [void]$ini.AppendLine("ColNameHeader=True")
    [void]$ini.AppendLine("Format=CSVDelimited")
    [void]$ini.AppendLine("CharacterSet=65001")
    $i = 1
    foreach ($c in $schema[$t]) { [void]$ini.AppendLine("Col$i=$c"); $i++ }
    [void]$ini.AppendLine("")
}
$iniPath = Join-Path $Processed "schema.ini"
[System.IO.File]::WriteAllText($iniPath, $ini.ToString(), (New-Object System.Text.UTF8Encoding $false))
Write-Output "Wrote $iniPath"

# ------------------------------------------------------------------- create
if (Test-Path $DbPath) {
    Write-Output "Removing previous build..."
    Remove-Item $DbPath -Force
}

Write-Output "`nStarting Access..."
Get-Process MSACCESS -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 500
$acc = New-Object -ComObject Access.Application
$acc.Visible = $false
$acc.NewCurrentDatabase($DbPath)
$cn = $acc.CurrentProject.Connection
Write-Output "Created $DbPath"

function Exec($sql) { $cn.Execute($sql) | Out-Null }

# ------------------------------------------------------------------- tables
Write-Output "`n[1] Creating tables, primary keys and foreign keys"

$ddl = @(
@"
CREATE TABLE TOURS (
  TourID   LONG     NOT NULL,
  TourCode TEXT(3)  NOT NULL,
  TourName TEXT(50) NOT NULL,
  CONSTRAINT PK_TOURS PRIMARY KEY (TourID),
  CONSTRAINT UQ_TOURS_CODE UNIQUE (TourCode)
)
"@,
@"
CREATE TABLE COUNTRIES (
  CountryID   LONG     NOT NULL,
  IOCCode     TEXT(3)  NOT NULL,
  CountryName TEXT(60) NOT NULL,
  CONSTRAINT PK_COUNTRIES PRIMARY KEY (CountryID),
  CONSTRAINT UQ_COUNTRIES_IOC UNIQUE (IOCCode)
)
"@,
@"
CREATE TABLE SURFACES (
  SurfaceID   LONG     NOT NULL,
  SurfaceName TEXT(20) NOT NULL,
  CONSTRAINT PK_SURFACES PRIMARY KEY (SurfaceID),
  CONSTRAINT UQ_SURFACES_NAME UNIQUE (SurfaceName)
)
"@,
@"
CREATE TABLE ROUNDS (
  RoundID       LONG     NOT NULL,
  RoundCode     TEXT(5)  NOT NULL,
  RoundName     TEXT(30) NOT NULL,
  RoundSequence LONG     NOT NULL,
  CONSTRAINT PK_ROUNDS PRIMARY KEY (RoundID),
  CONSTRAINT UQ_ROUNDS_CODE UNIQUE (RoundCode),
  CONSTRAINT UQ_ROUNDS_SEQ UNIQUE (RoundSequence)
)
"@,
@"
CREATE TABLE TOURNAMENT_CATEGORIES (
  CategoryID   LONG     NOT NULL,
  CategoryCode TEXT(5)  NOT NULL,
  CategoryName TEXT(40) NOT NULL,
  IsGrandSlam  LONG     NOT NULL,
  CONSTRAINT PK_CATEGORIES PRIMARY KEY (CategoryID),
  CONSTRAINT UQ_CATEGORIES_CODE UNIQUE (CategoryCode)
)
"@,
@"
CREATE TABLE PLAYERS (
  PlayerID       LONG     NOT NULL,
  TourID         LONG     NOT NULL,
  SourcePlayerID TEXT(12) NOT NULL,
  FullName       TEXT(80) NOT NULL,
  FirstName      TEXT(40),
  LastName       TEXT(60),
  CountryID      LONG,
  BirthDate      DATETIME,
  HeightCm       LONG,
  PlaysHand      TEXT(1),
  BackhandStyle  TEXT(1),
  TurnedProYear  LONG,
  CONSTRAINT PK_PLAYERS PRIMARY KEY (PlayerID),
  CONSTRAINT UQ_PLAYERS_SRC UNIQUE (TourID, SourcePlayerID),
  CONSTRAINT FK_PLAYERS_TOUR FOREIGN KEY (TourID) REFERENCES TOURS (TourID),
  CONSTRAINT FK_PLAYERS_COUNTRY FOREIGN KEY (CountryID) REFERENCES COUNTRIES (CountryID)
)
"@,
@"
CREATE TABLE TOURNAMENTS (
  TournamentID   LONG     NOT NULL,
  TourID         LONG     NOT NULL,
  TournamentName TEXT(60) NOT NULL,
  CONSTRAINT PK_TOURNAMENTS PRIMARY KEY (TournamentID),
  CONSTRAINT UQ_TOURNAMENTS_NAME UNIQUE (TourID, TournamentName),
  CONSTRAINT FK_TOURNAMENTS_TOUR FOREIGN KEY (TourID) REFERENCES TOURS (TourID)
)
"@,
@"
CREATE TABLE TOURNAMENT_EDITIONS (
  EditionID         LONG     NOT NULL,
  TournamentID      LONG     NOT NULL,
  EditionYear       LONG     NOT NULL,
  SourceTourneyID   TEXT(20) NOT NULL,
  StartDate         DATETIME NOT NULL,
  SurfaceID         LONG     NOT NULL,
  CategoryID        LONG     NOT NULL,
  DrawSize          LONG,
  IsIndoor          LONG,
  PrizePoolAmount   CURRENCY,
  PrizePoolCurrency TEXT(3),
  CONSTRAINT PK_EDITIONS PRIMARY KEY (EditionID),
  CONSTRAINT UQ_EDITIONS_SRC UNIQUE (SourceTourneyID),
  CONSTRAINT UQ_EDITIONS_YEAR UNIQUE (TournamentID, EditionYear),
  CONSTRAINT FK_EDITIONS_TOURNAMENT FOREIGN KEY (TournamentID) REFERENCES TOURNAMENTS (TournamentID),
  CONSTRAINT FK_EDITIONS_SURFACE FOREIGN KEY (SurfaceID) REFERENCES SURFACES (SurfaceID),
  CONSTRAINT FK_EDITIONS_CATEGORY FOREIGN KEY (CategoryID) REFERENCES TOURNAMENT_CATEGORIES (CategoryID)
)
"@,
@"
CREATE TABLE TOURNAMENT_ENTRIES (
  EditionID LONG    NOT NULL,
  PlayerID  LONG    NOT NULL,
  Seed      LONG,
  EntryType TEXT(4),
  CONSTRAINT PK_ENTRIES PRIMARY KEY (EditionID, PlayerID),
  CONSTRAINT FK_ENTRIES_EDITION FOREIGN KEY (EditionID) REFERENCES TOURNAMENT_EDITIONS (EditionID) ON DELETE CASCADE,
  CONSTRAINT FK_ENTRIES_PLAYER FOREIGN KEY (PlayerID) REFERENCES PLAYERS (PlayerID)
)
"@,
@"
CREATE TABLE MATCHES (
  MatchID         LONG     NOT NULL,
  EditionID       LONG     NOT NULL,
  RoundID         LONG     NOT NULL,
  MatchNum        LONG     NOT NULL,
  WinnerID        LONG     NOT NULL,
  LoserID         LONG     NOT NULL,
  ScoreText       TEXT(40),
  BestOf          LONG     NOT NULL,
  MinutesDuration LONG,
  MatchStatus     TEXT(10) NOT NULL,
  CONSTRAINT PK_MATCHES PRIMARY KEY (MatchID),
  CONSTRAINT UQ_MATCHES_NUM UNIQUE (EditionID, MatchNum),
  CONSTRAINT FK_MATCHES_EDITION FOREIGN KEY (EditionID) REFERENCES TOURNAMENT_EDITIONS (EditionID) ON DELETE CASCADE,
  CONSTRAINT FK_MATCHES_ROUND FOREIGN KEY (RoundID) REFERENCES ROUNDS (RoundID),
  CONSTRAINT FK_MATCHES_WINNER FOREIGN KEY (WinnerID) REFERENCES PLAYERS (PlayerID),
  CONSTRAINT FK_MATCHES_LOSER FOREIGN KEY (LoserID) REFERENCES PLAYERS (PlayerID)
)
"@,
@"
CREATE TABLE MATCH_SETS (
  MatchID             LONG NOT NULL,
  SetNumber           LONG NOT NULL,
  WinnerGames         LONG NOT NULL,
  LoserGames          LONG NOT NULL,
  TiebreakLoserPoints LONG,
  IsMatchTiebreak     LONG NOT NULL,
  CONSTRAINT PK_MATCH_SETS PRIMARY KEY (MatchID, SetNumber),
  CONSTRAINT FK_SETS_MATCH FOREIGN KEY (MatchID) REFERENCES MATCHES (MatchID) ON DELETE CASCADE
)
"@,
@"
CREATE TABLE MATCH_STATS (
  MatchID              LONG NOT NULL,
  PlayerID             LONG NOT NULL,
  Aces                 LONG,
  DoubleFaults         LONG,
  ServePoints          LONG,
  FirstServesIn        LONG,
  FirstServePointsWon  LONG,
  SecondServePointsWon LONG,
  ServeGames           LONG,
  BreakPointsSaved     LONG,
  BreakPointsFaced     LONG,
  CONSTRAINT PK_MATCH_STATS PRIMARY KEY (MatchID, PlayerID),
  CONSTRAINT FK_STATS_MATCH FOREIGN KEY (MatchID) REFERENCES MATCHES (MatchID) ON DELETE CASCADE,
  CONSTRAINT FK_STATS_PLAYER FOREIGN KEY (PlayerID) REFERENCES PLAYERS (PlayerID)
)
"@,
@"
CREATE TABLE RANKINGS (
  PlayerID     LONG     NOT NULL,
  RankingDate  DATETIME NOT NULL,
  RankPosition LONG     NOT NULL,
  RankPoints   LONG,
  CONSTRAINT PK_RANKINGS PRIMARY KEY (PlayerID, RankingDate),
  CONSTRAINT FK_RANKINGS_PLAYER FOREIGN KEY (PlayerID) REFERENCES PLAYERS (PlayerID) ON DELETE CASCADE
)
"@
)

foreach ($stmt in $ddl) {
    $name = ([regex]::Match($stmt, "CREATE TABLE (\w+)")).Groups[1].Value
    Exec $stmt
    Write-Output ("    created {0}" -f $name)
}

# ------------------------------------------------------- CHECK constraints
# Access exposes Validation Rules in the GUI; true CHECK constraints are only
# available through DDL executed over the ACE provider, as here. Each is
# attempted individually so the build reports exactly what the engine accepted
# - that result is evidence for the portability section of the User Guide.
Write-Output "`n[2] Adding CHECK constraints"

$checks = @(
  @("CK_MATCHES_DIFFERENT_PLAYERS", "ALTER TABLE MATCHES ADD CONSTRAINT CK_MATCHES_DIFFERENT_PLAYERS CHECK (WinnerID <> LoserID)"),
  @("CK_MATCHES_BESTOF",            "ALTER TABLE MATCHES ADD CONSTRAINT CK_MATCHES_BESTOF CHECK (BestOf IN (3,5))"),
  @("CK_MATCHES_MINUTES",           "ALTER TABLE MATCHES ADD CONSTRAINT CK_MATCHES_MINUTES CHECK (MinutesDuration IS NULL OR (MinutesDuration > 0 AND MinutesDuration < 600))"),
  @("CK_MATCHES_STATUS",            "ALTER TABLE MATCHES ADD CONSTRAINT CK_MATCHES_STATUS CHECK (MatchStatus IN ('Completed','Retired','Walkover','Defaulted','Unknown'))"),
  @("CK_SETS_SETNUMBER",            "ALTER TABLE MATCH_SETS ADD CONSTRAINT CK_SETS_SETNUMBER CHECK (SetNumber BETWEEN 1 AND 5)"),
  @("CK_SETS_GAMES",                "ALTER TABLE MATCH_SETS ADD CONSTRAINT CK_SETS_GAMES CHECK (WinnerGames >= 0 AND LoserGames >= 0)"),
  @("CK_STATS_NONNEG",              "ALTER TABLE MATCH_STATS ADD CONSTRAINT CK_STATS_NONNEG CHECK (Aces IS NULL OR Aces >= 0)"),
  @("CK_STATS_FIRSTSERVE",          "ALTER TABLE MATCH_STATS ADD CONSTRAINT CK_STATS_FIRSTSERVE CHECK (FirstServesIn IS NULL OR ServePoints IS NULL OR FirstServesIn <= ServePoints)"),
  @("CK_STATS_BREAKPOINTS",         "ALTER TABLE MATCH_STATS ADD CONSTRAINT CK_STATS_BREAKPOINTS CHECK (BreakPointsSaved IS NULL OR BreakPointsFaced IS NULL OR BreakPointsSaved <= BreakPointsFaced)"),
  @("CK_RANKINGS_POSITION",         "ALTER TABLE RANKINGS ADD CONSTRAINT CK_RANKINGS_POSITION CHECK (RankPosition >= 1)"),
  @("CK_PLAYERS_HAND",              "ALTER TABLE PLAYERS ADD CONSTRAINT CK_PLAYERS_HAND CHECK (PlaysHand IS NULL OR PlaysHand IN ('R','L','U'))"),
  @("CK_PLAYERS_HEIGHT",            "ALTER TABLE PLAYERS ADD CONSTRAINT CK_PLAYERS_HEIGHT CHECK (HeightCm IS NULL OR (HeightCm BETWEEN 140 AND 230))"),
  @("CK_EDITIONS_YEAR",             "ALTER TABLE TOURNAMENT_EDITIONS ADD CONSTRAINT CK_EDITIONS_YEAR CHECK (EditionYear BETWEEN 1968 AND 2026)"),
  @("CK_ENTRIES_SEED",              "ALTER TABLE TOURNAMENT_ENTRIES ADD CONSTRAINT CK_ENTRIES_SEED CHECK (Seed IS NULL OR Seed BETWEEN 1 AND 40)")
)

$okChecks = 0; $failChecks = @()
foreach ($c in $checks) {
    try { Exec $c[1]; $okChecks++; Write-Output ("    ok      {0}" -f $c[0]) }
    catch { $failChecks += $c[0]; Write-Output ("    FAILED  {0} :: {1}" -f $c[0], $_.Exception.Message) }
}
Write-Output ("    {0} of {1} CHECK constraints accepted" -f $okChecks, $checks.Count)

# --------------------------------------------------------------- bulk load
# One INSERT..SELECT per table against the Access text driver. Far faster than
# row-by-row inserts and it keeps both databases loading from identical files.
Write-Output "`n[3] Loading data from data/processed"

$src = "[Text;HDR=YES;DATABASE=$Processed]"

$loads = [ordered]@{
 "TOURS"                 = "SELECT TourID, TourCode, TourName FROM $src.[TOURS#csv]"
 "COUNTRIES"             = "SELECT CountryID, IOCCode, CountryName FROM $src.[COUNTRIES#csv]"
 "SURFACES"              = "SELECT SurfaceID, SurfaceName FROM $src.[SURFACES#csv]"
 "ROUNDS"                = "SELECT RoundID, RoundCode, RoundName, RoundSequence FROM $src.[ROUNDS#csv]"
 "TOURNAMENT_CATEGORIES" = "SELECT CategoryID, CategoryCode, CategoryName, IsGrandSlam FROM $src.[TOURNAMENT_CATEGORIES#csv]"
 "PLAYERS"               = @"
SELECT PlayerID, TourID, SourcePlayerID, FullName, FirstName, LastName, CountryID,
       IIF(LEN(NZ(BirthDate,''))=10, DateSerial(CLNG(LEFT(BirthDate,4)),CLNG(MID(BirthDate,6,2)),CLNG(RIGHT(BirthDate,2))), NULL),
       HeightCm, PlaysHand, BackhandStyle, TurnedProYear
FROM $src.[PLAYERS#csv]
"@
 "TOURNAMENTS"           = "SELECT TournamentID, TourID, TournamentName FROM $src.[TOURNAMENTS#csv]"
 "TOURNAMENT_EDITIONS"   = @"
SELECT EditionID, TournamentID, EditionYear, SourceTourneyID,
       DateSerial(CLNG(LEFT(StartDate,4)),CLNG(MID(StartDate,6,2)),CLNG(RIGHT(StartDate,2))),
       SurfaceID, CategoryID, DrawSize, IsIndoor, PrizePoolAmount, PrizePoolCurrency
FROM $src.[TOURNAMENT_EDITIONS#csv]
"@
 "TOURNAMENT_ENTRIES"    = "SELECT EditionID, PlayerID, Seed, EntryType FROM $src.[TOURNAMENT_ENTRIES#csv]"
 "MATCHES"               = "SELECT MatchID, EditionID, RoundID, MatchNum, WinnerID, LoserID, ScoreText, BestOf, MinutesDuration, MatchStatus FROM $src.[MATCHES#csv]"
 "MATCH_SETS"            = "SELECT MatchID, SetNumber, WinnerGames, LoserGames, TiebreakLoserPoints, IsMatchTiebreak FROM $src.[MATCH_SETS#csv]"
 "MATCH_STATS"           = "SELECT MatchID, PlayerID, Aces, DoubleFaults, ServePoints, FirstServesIn, FirstServePointsWon, SecondServePointsWon, ServeGames, BreakPointsSaved, BreakPointsFaced FROM $src.[MATCH_STATS#csv]"
 "RANKINGS"              = @"
SELECT PlayerID,
       DateSerial(CLNG(LEFT(RankingDate,4)),CLNG(MID(RankingDate,6,2)),CLNG(RIGHT(RankingDate,2))),
       RankPosition, RankPoints
FROM $src.[RANKINGS#csv]
"@
}

$cols = @{
 "TOURS"="TourID, TourCode, TourName"
 "COUNTRIES"="CountryID, IOCCode, CountryName"
 "SURFACES"="SurfaceID, SurfaceName"
 "ROUNDS"="RoundID, RoundCode, RoundName, RoundSequence"
 "TOURNAMENT_CATEGORIES"="CategoryID, CategoryCode, CategoryName, IsGrandSlam"
 "PLAYERS"="PlayerID, TourID, SourcePlayerID, FullName, FirstName, LastName, CountryID, BirthDate, HeightCm, PlaysHand, BackhandStyle, TurnedProYear"
 "TOURNAMENTS"="TournamentID, TourID, TournamentName"
 "TOURNAMENT_EDITIONS"="EditionID, TournamentID, EditionYear, SourceTourneyID, StartDate, SurfaceID, CategoryID, DrawSize, IsIndoor, PrizePoolAmount, PrizePoolCurrency"
 "TOURNAMENT_ENTRIES"="EditionID, PlayerID, Seed, EntryType"
 "MATCHES"="MatchID, EditionID, RoundID, MatchNum, WinnerID, LoserID, ScoreText, BestOf, MinutesDuration, MatchStatus"
 "MATCH_SETS"="MatchID, SetNumber, WinnerGames, LoserGames, TiebreakLoserPoints, IsMatchTiebreak"
 "MATCH_STATS"="MatchID, PlayerID, Aces, DoubleFaults, ServePoints, FirstServesIn, FirstServePointsWon, SecondServePointsWon, ServeGames, BreakPointsSaved, BreakPointsFaced"
 "RANKINGS"="PlayerID, RankingDate, RankPosition, RankPoints"
}

foreach ($t in $loads.Keys) {
    $sql = "INSERT INTO $t (" + $cols[$t] + ") " + $loads[$t]
    $sw = [Diagnostics.Stopwatch]::StartNew()
    Exec $sql
    $sw.Stop()
    $rs = $cn.Execute("SELECT COUNT(*) AS N FROM $t")
    Write-Output ("    {0,-24} {1,7} rows  ({2:N1}s)" -f $t, $rs.Fields.Item("N").Value, $sw.Elapsed.TotalSeconds)
    $rs.Close()
}

# ---------------------------------------------------------- saved queries
# Access's analogue of views. Deliberately written inside the subset of SQL
# that both Access and Oracle can express, so the Oracle build can mirror them.
Write-Output "`n[4] Creating saved queries"

$db = $acc.CurrentDb()

$queries = [ordered]@{

"qryMatchParticipants" = @"
SELECT m.MatchID, m.EditionID, m.RoundID, m.WinnerID AS PlayerID, m.LoserID AS OpponentID, 1 AS IsWin
FROM MATCHES AS m
UNION ALL
SELECT m.MatchID, m.EditionID, m.RoundID, m.LoserID AS PlayerID, m.WinnerID AS OpponentID, 0 AS IsWin
FROM MATCHES AS m;
"@

"qryPlayerCareerRecord" = @"
SELECT p.PlayerID, p.FullName, c.CountryName,
       COUNT(*) AS MatchesPlayed,
       SUM(mp.IsWin) AS Wins,
       COUNT(*) - SUM(mp.IsWin) AS Losses,
       ROUND(100 * SUM(mp.IsWin) / COUNT(*), 1) AS WinPct
FROM (qryMatchParticipants AS mp
      INNER JOIN PLAYERS AS p ON mp.PlayerID = p.PlayerID)
      LEFT JOIN COUNTRIES AS c ON p.CountryID = c.CountryID
GROUP BY p.PlayerID, p.FullName, c.CountryName
HAVING COUNT(*) >= 50
ORDER BY ROUND(100 * SUM(mp.IsWin) / COUNT(*), 1) DESC;
"@

"qryPlayerSurfaceRecord" = @"
SELECT p.FullName, s.SurfaceName,
       COUNT(*) AS MatchesPlayed,
       SUM(mp.IsWin) AS Wins,
       COUNT(*) - SUM(mp.IsWin) AS Losses,
       ROUND(100 * SUM(mp.IsWin) / COUNT(*), 1) AS WinPct
FROM ((qryMatchParticipants AS mp
       INNER JOIN PLAYERS AS p ON mp.PlayerID = p.PlayerID)
       INNER JOIN TOURNAMENT_EDITIONS AS e ON mp.EditionID = e.EditionID)
       INNER JOIN SURFACES AS s ON e.SurfaceID = s.SurfaceID
GROUP BY p.FullName, s.SurfaceName
HAVING COUNT(*) >= 20
ORDER BY p.FullName, s.SurfaceName;
"@

"qryTournamentChampions" = @"
SELECT e.EditionYear, t.TournamentName, cat.CategoryName, s.SurfaceName, p.FullName AS Champion
FROM (((((MATCHES AS m
      INNER JOIN ROUNDS AS r ON m.RoundID = r.RoundID)
      INNER JOIN TOURNAMENT_EDITIONS AS e ON m.EditionID = e.EditionID)
      INNER JOIN TOURNAMENTS AS t ON e.TournamentID = t.TournamentID)
      INNER JOIN TOURNAMENT_CATEGORIES AS cat ON e.CategoryID = cat.CategoryID)
      INNER JOIN SURFACES AS s ON e.SurfaceID = s.SurfaceID)
      INNER JOIN PLAYERS AS p ON m.WinnerID = p.PlayerID
WHERE r.RoundCode = 'F'
ORDER BY e.EditionYear DESC, t.TournamentName;
"@

"qryTitleCount" = @"
SELECT p.FullName,
       COUNT(*) AS Titles,
       SUM(IIF(cat.IsGrandSlam = 1, 1, 0)) AS GrandSlamTitles
FROM (((MATCHES AS m
      INNER JOIN ROUNDS AS r ON m.RoundID = r.RoundID)
      INNER JOIN TOURNAMENT_EDITIONS AS e ON m.EditionID = e.EditionID)
      INNER JOIN TOURNAMENT_CATEGORIES AS cat ON e.CategoryID = cat.CategoryID)
      INNER JOIN PLAYERS AS p ON m.WinnerID = p.PlayerID
WHERE r.RoundCode = 'F'
GROUP BY p.FullName
ORDER BY COUNT(*) DESC;
"@

"qryPlayerEditionBestRound" = @"
SELECT mp.EditionID, mp.PlayerID, MAX(r.RoundSequence) AS BestRoundSequence
FROM qryMatchParticipants AS mp
     INNER JOIN ROUNDS AS r ON mp.RoundID = r.RoundID
GROUP BY mp.EditionID, mp.PlayerID;
"@

"qryPlayerTournamentResult" = @"
SELECT DISTINCT e.EditionYear, t.TournamentName, p.FullName, r.RoundName AS LastRoundPlayed,
       IIF(r.RoundCode = 'F' AND mp.IsWin = 1, 'Champion', 'Lost in ' & r.RoundName) AS Result
FROM ((((qryPlayerEditionBestRound AS b
      INNER JOIN ROUNDS AS r ON b.BestRoundSequence = r.RoundSequence)
      INNER JOIN TOURNAMENT_EDITIONS AS e ON b.EditionID = e.EditionID)
      INNER JOIN TOURNAMENTS AS t ON e.TournamentID = t.TournamentID)
      INNER JOIN PLAYERS AS p ON b.PlayerID = p.PlayerID)
      INNER JOIN qryMatchParticipants AS mp
        ON mp.EditionID = b.EditionID AND mp.PlayerID = b.PlayerID AND mp.RoundID = r.RoundID
ORDER BY e.EditionYear DESC, t.TournamentName;
"@

"qryDemoParticipantPairs" = @"
SELECT TOP 20 mp.MatchID, p.FullName AS Player, o.FullName AS Opponent, mp.IsWin
FROM ((qryMatchParticipants AS mp
      INNER JOIN PLAYERS AS p ON mp.PlayerID = p.PlayerID)
      INNER JOIN PLAYERS AS o ON mp.OpponentID = o.PlayerID)
ORDER BY mp.MatchID;
"@

"qryHeadToHead" = @"
PARAMETERS [Player A full name] TEXT(80), [Player B full name] TEXT(80);
SELECT w.FullName AS Winner, l.FullName AS Loser, e.EditionYear, t.TournamentName,
       s.SurfaceName, r.RoundName, m.ScoreText
FROM (((((MATCHES AS m
      INNER JOIN PLAYERS AS w ON m.WinnerID = w.PlayerID)
      INNER JOIN PLAYERS AS l ON m.LoserID = l.PlayerID)
      INNER JOIN TOURNAMENT_EDITIONS AS e ON m.EditionID = e.EditionID)
      INNER JOIN TOURNAMENTS AS t ON e.TournamentID = t.TournamentID)
      INNER JOIN SURFACES AS s ON e.SurfaceID = s.SurfaceID)
      INNER JOIN ROUNDS AS r ON m.RoundID = r.RoundID
WHERE (w.FullName = [Player A full name] AND l.FullName = [Player B full name])
   OR (w.FullName = [Player B full name] AND l.FullName = [Player A full name])
ORDER BY e.EditionYear DESC;
"@

"qryServeSummary" = @"
SELECT p.FullName,
       COUNT(*) AS MatchesWithStats,
       ROUND(AVG(st.Aces), 2) AS AvgAces,
       ROUND(AVG(st.DoubleFaults), 2) AS AvgDoubleFaults,
       ROUND(100 * SUM(st.FirstServesIn) / SUM(st.ServePoints), 1) AS FirstServePct,
       ROUND(100 * SUM(st.BreakPointsSaved) / SUM(st.BreakPointsFaced), 1) AS BreakPointsSavedPct
FROM MATCH_STATS AS st INNER JOIN PLAYERS AS p ON st.PlayerID = p.PlayerID
WHERE st.ServePoints > 0 AND st.BreakPointsFaced > 0
GROUP BY p.FullName
HAVING COUNT(*) >= 50
ORDER BY ROUND(AVG(st.Aces), 2) DESC;
"@

"qryRankingHistory" = @"
SELECT p.FullName, rk.RankingDate, rk.RankPosition, rk.RankPoints
FROM RANKINGS AS rk INNER JOIN PLAYERS AS p ON rk.PlayerID = p.PlayerID
ORDER BY p.FullName, rk.RankingDate;
"@

"qryPlayerRecordByCountry" = @"
SELECT p.PlayerID, p.FullName, c.CountryName,
       SUM(mp.IsWin) AS Wins,
       COUNT(*) - SUM(mp.IsWin) AS Losses
FROM ((qryMatchParticipants AS mp
      INNER JOIN PLAYERS AS p ON mp.PlayerID = p.PlayerID)
      INNER JOIN COUNTRIES AS c ON p.CountryID = c.CountryID)
GROUP BY p.PlayerID, p.FullName, c.CountryName;
"@

"qryCountrySuccess" = @"
SELECT CountryName,
       COUNT(*) AS Players,
       SUM(Wins) AS Wins,
       SUM(Losses) AS Losses
FROM qryPlayerRecordByCountry
GROUP BY CountryName
ORDER BY SUM(Wins) DESC;
"@

"qryTitlesByPlayerSurface" = @"
SELECT p.PlayerID, p.FullName, s.SurfaceName, COUNT(*) AS Titles
FROM (((MATCHES AS m
      INNER JOIN ROUNDS AS r ON m.RoundID = r.RoundID)
      INNER JOIN TOURNAMENT_EDITIONS AS e ON m.EditionID = e.EditionID)
      INNER JOIN SURFACES AS s ON e.SurfaceID = s.SurfaceID)
      INNER JOIN PLAYERS AS p ON m.WinnerID = p.PlayerID
WHERE r.RoundCode = 'F'
GROUP BY p.PlayerID, p.FullName, s.SurfaceName;
"@

"qryMultiSurfaceChampions" = @"
SELECT FullName,
       COUNT(*) AS SurfacesWonOn,
       SUM(Titles) AS Titles
FROM qryTitlesByPlayerSurface
GROUP BY FullName
HAVING COUNT(*) >= 2
ORDER BY COUNT(*) DESC, SUM(Titles) DESC;
"@

"qryComebackWins" = @"
SELECT p.FullName, COUNT(*) AS WinsAfterLosingFirstSet
FROM ((MATCHES AS m
      INNER JOIN MATCH_SETS AS ms ON m.MatchID = ms.MatchID)
      INNER JOIN PLAYERS AS p ON m.WinnerID = p.PlayerID)
WHERE ms.SetNumber = 1 AND ms.WinnerGames < ms.LoserGames AND m.MatchStatus = 'Completed'
GROUP BY p.FullName
ORDER BY COUNT(*) DESC;
"@
}

$okQ = 0; $failQ = @()
foreach ($name in $queries.Keys) {
    try {
        $qd = $db.CreateQueryDef($name, $queries[$name])
        $okQ++
        Write-Output ("    ok      {0}" -f $name)
    } catch {
        $failQ += $name
        Write-Output ("    FAILED  {0} :: {1}" -f $name, $_.Exception.Message)
    }
}

# ------------------------------------------------------------------ finish
Write-Output "`n[5] Summary"
Write-Output ("    CHECK constraints : {0}/{1}" -f $okChecks, $checks.Count)
if ($failChecks.Count) { Write-Output ("    failed checks     : {0}" -f ($failChecks -join ", ")) }
Write-Output ("    saved queries     : {0}/{1}" -f $okQ, $queries.Count)
if ($failQ.Count) { Write-Output ("    failed queries    : {0}" -f ($failQ -join ", ")) }

try { $acc.CloseCurrentDatabase() } catch { Write-Output "    (CloseCurrentDatabase raised: $($_.Exception.Message))" }
try { $acc.Quit() } catch { }
try { [System.Runtime.InteropServices.Marshal]::ReleaseComObject($acc) | Out-Null } catch { }
Start-Sleep -Milliseconds 800
Get-Process MSACCESS -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue

Write-Output "`nBuilt: $DbPath"
