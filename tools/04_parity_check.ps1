# ===========================================================
#  Cross-platform parity check
#
#  Runs the same question against Microsoft Access and MySQL and
#  compares the answers. Because both databases were loaded from
#  the same generated CSVs with the same surrogate keys, matching
#  answers are meaningful rather than coincidental.
# ===========================================================

$ErrorActionPreference = "Continue"
$Root   = Split-Path -Parent $PSScriptRoot
$DbPath = Join-Path $Root "data\TennisAnalytics.accdb"
$MySql  = "C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe"
# Password is read from the TENNIS_DB_PASSWORD environment variable so it is
# never stored in this file. Set it for the session before running:
#   $env:TENNIS_DB_PASSWORD = "your_local_password"
if (-not $env:TENNIS_DB_PASSWORD) { throw "Set the TENNIS_DB_PASSWORD environment variable before running this script." }
$MyArgs = @("-u","tennis_app","-p$($env:TENNIS_DB_PASSWORD)","-N","-B","tennis_analytics","-e")

Get-Process MSACCESS -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 400
$acc = New-Object -ComObject Access.Application
$acc.Visible = $false
$acc.OpenCurrentDatabase($DbPath)
$cn = $acc.CurrentProject.Connection

function AccessRows($sql) {
    $out = @()
    try { $rs = $cn.Execute($sql) }
    catch { return @("<<ACCESS ERROR: " + $_.Exception.Message.Trim() + ">>") }
    if ($null -eq $rs) { return @("<<ACCESS ERROR: null recordset>>") }
    $guard = 0
    while (-not $rs.EOF -and $guard -lt 5000) {
        $vals = @(); foreach ($f in $rs.Fields) { $vals += ("{0}" -f $f.Value).Trim() }
        $out += ($vals -join " | ")
        $rs.MoveNext(); $guard++
    }
    try { $rs.Close() } catch { }
    return $out
}

function MySqlRows($sql) {
    $raw = & $MySql @MyArgs $sql 2>&1 | Where-Object { $_ -notmatch "insecure" }
    return @($raw | ForEach-Object { ($_ -split "`t" | ForEach-Object { $_.Trim() }) -join " | " })
}

$checks = @(
  @{ name = "Table row counts"
     acc  = "SELECT 'MATCHES', COUNT(*) FROM MATCHES UNION ALL SELECT 'MATCH_SETS', COUNT(*) FROM MATCH_SETS UNION ALL SELECT 'MATCH_STATS', COUNT(*) FROM MATCH_STATS UNION ALL SELECT 'RANKINGS', COUNT(*) FROM RANKINGS UNION ALL SELECT 'PLAYERS', COUNT(*) FROM PLAYERS"
     my   = "SELECT 'MATCHES', COUNT(*) FROM MATCHES UNION ALL SELECT 'MATCH_SETS', COUNT(*) FROM MATCH_SETS UNION ALL SELECT 'MATCH_STATS', COUNT(*) FROM MATCH_STATS UNION ALL SELECT 'RANKINGS', COUNT(*) FROM RANKINGS UNION ALL SELECT 'PLAYERS', COUNT(*) FROM PLAYERS" },

  @{ name = "Career record - Federer and Djokovic"
     acc  = "SELECT FullName, MatchesPlayed, Wins, Losses, WinPct FROM qryPlayerCareerRecord WHERE FullName IN ('Roger Federer','Novak Djokovic') ORDER BY FullName"
     my   = "SELECT FullName, MatchesPlayed, Wins, Losses, WinPct FROM qryPlayerCareerRecord WHERE FullName IN ('Roger Federer','Novak Djokovic') ORDER BY FullName" },

  @{ name = "Grand Slam titles, top 5"
     acc  = "SELECT TOP 5 FullName, GrandSlamTitles, Titles FROM qryTitleCount WHERE GrandSlamTitles > 0 ORDER BY GrandSlamTitles DESC, FullName"
     my   = "SELECT FullName, GrandSlamTitles, Titles FROM qryTitleCount WHERE GrandSlamTitles > 0 ORDER BY GrandSlamTitles DESC, FullName LIMIT 5" },

  @{ name = "Nadal on clay"
     acc  = "SELECT FullName, SurfaceName, Wins, Losses, WinPct FROM qryPlayerSurfaceRecord WHERE FullName='Rafael Nadal' ORDER BY SurfaceName"
     my   = "SELECT FullName, SurfaceName, Wins, Losses, WinPct FROM qryPlayerSurfaceRecord WHERE FullName='Rafael Nadal' ORDER BY SurfaceName" },

  @{ name = "Serve summary - Isner and Anderson"
     acc  = "SELECT FullName, MatchesWithStats, AvgAces, FirstServePct FROM qryServeSummary WHERE FullName IN ('John Isner','Kevin Anderson') ORDER BY FullName"
     my   = "SELECT FullName, MatchesWithStats, AvgAces, FirstServePct FROM qryServeSummary WHERE FullName IN ('John Isner','Kevin Anderson') ORDER BY FullName" },

  @{ name = "Alcaraz 2024 majors (derived result)"
     acc  = "SELECT TournamentName, Result FROM qryPlayerTournamentResult WHERE FullName='Carlos Alcaraz' AND EditionYear=2024 AND TournamentName IN ('Australian Open','Roland Garros','Wimbledon','US Open') ORDER BY TournamentName"
     my   = "SELECT TournamentName, Result FROM qryPlayerTournamentResult WHERE FullName='Carlos Alcaraz' AND EditionYear=2024 AND TournamentName IN ('Australian Open','Roland Garros','Wimbledon','US Open') ORDER BY TournamentName" },

  @{ name = "Wimbledon champions by year"
     acc  = "SELECT EditionYear, Champion FROM qryTournamentChampions WHERE TournamentName='Wimbledon' ORDER BY EditionYear"
     my   = "SELECT EditionYear, Champion FROM qryTournamentChampions WHERE TournamentName='Wimbledon' ORDER BY EditionYear" },

  # Access's qryHeadToHead takes a PARAMETERS clause and cannot be queried
  # without supplying values, so the Access side goes to the base tables.
  # That asymmetry is itself one of the documented dialect differences.
  @{ name = "Djokovic v Nadal head-to-head count"
     acc  = "SELECT COUNT(*) FROM (MATCHES AS m INNER JOIN PLAYERS AS w ON m.WinnerID=w.PlayerID) INNER JOIN PLAYERS AS l ON m.LoserID=l.PlayerID WHERE (w.FullName='Novak Djokovic' AND l.FullName='Rafael Nadal') OR (w.FullName='Rafael Nadal' AND l.FullName='Novak Djokovic')"
     my   = "SELECT COUNT(*) FROM qryHeadToHead WHERE (Winner='Novak Djokovic' AND Loser='Rafael Nadal') OR (Winner='Rafael Nadal' AND Loser='Novak Djokovic')" },

  @{ name = "Comeback wins, top 5"
     acc  = "SELECT TOP 5 FullName, WinsAfterLosingFirstSet FROM qryComebackWins ORDER BY WinsAfterLosingFirstSet DESC, FullName"
     my   = "SELECT FullName, WinsAfterLosingFirstSet FROM qryComebackWins ORDER BY WinsAfterLosingFirstSet DESC, FullName LIMIT 5" },

  @{ name = "Country success, top 5"
     acc  = "SELECT TOP 5 CountryName, Players, Wins FROM qryCountrySuccess ORDER BY Wins DESC, CountryName"
     my   = "SELECT CountryName, Players, Wins FROM qryCountrySuccess ORDER BY Wins DESC, CountryName LIMIT 5" },

  @{ name = "Multi-surface champions, top 5"
     acc  = "SELECT TOP 5 FullName, SurfacesWonOn, Titles FROM qryMultiSurfaceChampions ORDER BY SurfacesWonOn DESC, Titles DESC, FullName"
     my   = "SELECT FullName, SurfacesWonOn, Titles FROM qryMultiSurfaceChampions ORDER BY SurfacesWonOn DESC, Titles DESC, FullName LIMIT 5" }
)

$pass = 0; $fail = 0
foreach ($c in $checks) {
    $a = AccessRows $c.acc
    $m = MySqlRows  $c.my
    $same = ($a.Count -eq $m.Count)
    if ($same) { for ($i = 0; $i -lt $a.Count; $i++) { if ($a[$i] -ne $m[$i]) { $same = $false; break } } }

    if ($same) {
        $pass++
        Write-Output ("[MATCH]    {0}  ({1} rows)" -f $c.name, $a.Count)
    } else {
        $fail++
        Write-Output ("[MISMATCH] {0}" -f $c.name)
        Write-Output "   Access:"; $a | ForEach-Object { "      $_" }
        Write-Output "   MySQL :"; $m | ForEach-Object { "      $_" }
    }
}

Write-Output ""
Write-Output ("=" * 58)
Write-Output ("  PARITY: {0} matched, {1} mismatched, out of {2}" -f $pass, $fail, $checks.Count)
Write-Output ("=" * 58)

try { $acc.CloseCurrentDatabase() } catch { }
try { $acc.Quit() } catch { }
Start-Sleep -Milliseconds 500
Get-Process MSACCESS -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
