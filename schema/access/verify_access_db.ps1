# Verification pass over TennisAnalytics.accdb.
# Row counts and relationship inventory, then a set of queries whose answers
# are independently checkable against well-known ATP results for 2015-2024.

$ErrorActionPreference = "Stop"
$Root   = Split-Path -Parent $PSScriptRoot
$DbPath = Join-Path $Root "access\TennisAnalytics.accdb"

Get-Process MSACCESS -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 400

$acc = New-Object -ComObject Access.Application
$acc.Visible = $false
$acc.OpenCurrentDatabase($DbPath)
$cn = $acc.CurrentProject.Connection
$db = $acc.CurrentDb()

function Show($title, $sql, $limit = 10) {
    Write-Output ""
    Write-Output "--- $title"
    $rs = $cn.Execute($sql)
    $n = 0
    while (-not $rs.EOF -and $n -lt $limit) {
        $line = @()
        foreach ($f in $rs.Fields) { $line += ("{0}" -f $f.Value) }
        Write-Output ("    " + ($line -join " | "))
        $rs.MoveNext(); $n++
    }
    $rs.Close()
}

Write-Output "=========== TABLE ROW COUNTS ==========="
foreach ($t in @("TOURS","COUNTRIES","SURFACES","ROUNDS","TOURNAMENT_CATEGORIES","PLAYERS",
                 "TOURNAMENTS","TOURNAMENT_EDITIONS","TOURNAMENT_ENTRIES","MATCHES",
                 "MATCH_SETS","MATCH_STATS","RANKINGS")) {
    $rs = $cn.Execute("SELECT COUNT(*) AS N FROM [$t]")
    Write-Output ("    {0,-24} {1,7}" -f $t, $rs.Fields.Item("N").Value)
    $rs.Close()
}

Write-Output ""
Write-Output "=========== RELATIONSHIPS (referential integrity) ==========="
$rels = $db.Relations
Write-Output ("    total relationships: {0}" -f $rels.Count)
for ($i = 0; $i -lt $rels.Count; $i++) {
    $r = $rels.Item($i)
    $attr = $r.Attributes
    $cascade = if ($attr -band 4096) { " CASCADE-DELETE" } else { "" }
    Write-Output ("    {0,-28} {1} -> {2}{3}" -f $r.Name, $r.ForeignTable, $r.Table, $cascade)
}

Write-Output ""
Write-Output "=========== CORRECTNESS SPOT CHECKS ==========="

Show "Most titles 2015-2024 (expect Djokovic well clear at the top)" @"
SELECT TOP 10 FullName, Titles, GrandSlamTitles FROM qryTitleCount ORDER BY Titles DESC
"@

Show "Most Grand Slam titles 2015-2024 (expect Djokovic ~12, Nadal ~6, Alcaraz ~4)" @"
SELECT TOP 8 FullName, GrandSlamTitles, Titles FROM qryTitleCount
WHERE GrandSlamTitles > 0 ORDER BY GrandSlamTitles DESC
"@

Show "Best clay win% , min 100 clay matches (expect Nadal at or near the top)" @"
SELECT TOP 8 FullName, SurfaceName, Wins, Losses, WinPct
FROM qryPlayerSurfaceRecord
WHERE SurfaceName = 'Clay' AND (Wins + Losses) >= 100
ORDER BY WinPct DESC
"@

Show "Highest average aces per match (expect Isner / Karlovic / Opelka)" @"
SELECT TOP 8 FullName, MatchesWithStats, AvgAces, FirstServePct FROM qryServeSummary
ORDER BY AvgAces DESC
"@

Show "Wimbledon champions by year (expect Djokovic 2015,2018,2019,2021,2022; Murray 2016; Federer 2017; Alcaraz 2023,2024)" @"
SELECT EditionYear, Champion FROM qryTournamentChampions
WHERE TournamentName = 'Wimbledon' ORDER BY EditionYear
"@ 12

Show "Head-to-head Djokovic v Nadal 2015-2024 (each row one meeting)" @"
SELECT e.EditionYear, t.TournamentName, s.SurfaceName, r.RoundName, w.FullName AS Winner, m.ScoreText
FROM (((((MATCHES AS m
  INNER JOIN PLAYERS AS w ON m.WinnerID = w.PlayerID)
  INNER JOIN PLAYERS AS l ON m.LoserID = l.PlayerID)
  INNER JOIN TOURNAMENT_EDITIONS AS e ON m.EditionID = e.EditionID)
  INNER JOIN TOURNAMENTS AS t ON e.TournamentID = t.TournamentID)
  INNER JOIN SURFACES AS s ON e.SurfaceID = s.SurfaceID)
  INNER JOIN ROUNDS AS r ON m.RoundID = r.RoundID
WHERE (w.FullName='Novak Djokovic' AND l.FullName='Rafael Nadal')
   OR (w.FullName='Rafael Nadal' AND l.FullName='Novak Djokovic')
ORDER BY e.EditionYear
"@ 20

Show "Players with titles on the most surfaces" @"
SELECT TOP 6 FullName, SurfacesWonOn, Titles FROM qryMultiSurfaceChampions
"@

Show "Most successful countries by match wins" @"
SELECT TOP 8 CountryName, Players, Wins, Losses FROM qryCountrySuccess
"@

Show "Career win% leaders, min 200 matches" @"
SELECT TOP 8 FullName, CountryName, MatchesPlayed, Wins, Losses, WinPct
FROM qryPlayerCareerRecord WHERE MatchesPlayed >= 200 ORDER BY WinPct DESC
"@

Show "Derived tournament result - Alcaraz at the 2024 majors" @"
SELECT EditionYear, TournamentName, Result FROM qryPlayerTournamentResult
WHERE FullName = 'Carlos Alcaraz' AND EditionYear = 2024
  AND TournamentName IN ('Australian Open','Roland Garros','Wimbledon','US Open')
ORDER BY TournamentName
"@

Show "Most wins after losing the first set" @"
SELECT TOP 6 FullName, WinsAfterLosingFirstSet FROM qryComebackWins
"@

Show "Match status distribution" @"
SELECT MatchStatus, COUNT(*) AS N FROM MATCHES GROUP BY MatchStatus ORDER BY COUNT(*) DESC
"@

# NOTE: COUNT(DISTINCT x) is not supported by the Access database engine, so the
# edition count comes from a separate aggregate rather than an inline DISTINCT.
Show "Matches and editions per season" @"
SELECT e.EditionYear,
       COUNT(*) AS Editions,
       (SELECT COUNT(*) FROM MATCHES AS m2
          INNER JOIN TOURNAMENT_EDITIONS AS e2 ON m2.EditionID = e2.EditionID
        WHERE e2.EditionYear = e.EditionYear) AS Matches
FROM TOURNAMENT_EDITIONS AS e
GROUP BY e.EditionYear ORDER BY e.EditionYear
"@ 12

try { $acc.CloseCurrentDatabase() } catch { }
try { $acc.Quit() } catch { }
Start-Sleep -Milliseconds 600
Get-Process MSACCESS -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Write-Output "`nVerification complete."
