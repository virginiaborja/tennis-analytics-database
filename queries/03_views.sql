-- ============================================================
--  Views - the MySQL equivalent of the Access saved queries.
--
--  Same names, same results. Where the SQL differs, the reason
--  is noted: those differences are the portability findings the
--  User Guide and presentation discuss.
-- ============================================================

USE tennis_analytics;

DROP VIEW IF EXISTS qryComebackWins, qryMultiSurfaceChampions, qryTitlesByPlayerSurface,
  qryCountrySuccess, qryPlayerRecordByCountry, qryRankingHistory, qryServeSummary,
  qryHeadToHead, qryPlayerTournamentResult, qryPlayerEditionBestRound, qryTitleCount,
  qryTournamentChampions, qryPlayerSurfaceRecord, qryPlayerCareerRecord,
  qryDemoParticipantPairs, qryMatchParticipants;

-- ------------------------------------------------------- foundation
-- Identical in both platforms. UNION ALL is portable.

CREATE VIEW qryMatchParticipants AS
SELECT MatchID, EditionID, RoundID, WinnerID AS PlayerID, LoserID AS OpponentID, 1 AS IsWin
FROM MATCHES
UNION ALL
SELECT MatchID, EditionID, RoundID, LoserID AS PlayerID, WinnerID AS OpponentID, 0 AS IsWin
FROM MATCHES;

CREATE VIEW qryDemoParticipantPairs AS
SELECT mp.MatchID, p.FullName AS Player, o.FullName AS Opponent, mp.IsWin
FROM qryMatchParticipants mp
JOIN PLAYERS p ON mp.PlayerID = p.PlayerID
JOIN PLAYERS o ON mp.OpponentID = o.PlayerID;
-- NOTE: Access requires (( )) nesting around these two joins. MySQL does not.

-- ------------------------------------------------------- analytical

CREATE VIEW qryPlayerCareerRecord AS
SELECT p.PlayerID, p.FullName, c.CountryName,
       COUNT(*)                                        AS MatchesPlayed,
       SUM(mp.IsWin)                                   AS Wins,
       COUNT(*) - SUM(mp.IsWin)                        AS Losses,
       ROUND(100 * SUM(mp.IsWin) / COUNT(*), 1)        AS WinPct
FROM qryMatchParticipants mp
JOIN PLAYERS p ON mp.PlayerID = p.PlayerID
LEFT JOIN COUNTRIES c ON p.CountryID = c.CountryID
GROUP BY p.PlayerID, p.FullName, c.CountryName
HAVING COUNT(*) >= 50;

CREATE VIEW qryPlayerSurfaceRecord AS
SELECT p.FullName, s.SurfaceName,
       COUNT(*)                                 AS MatchesPlayed,
       SUM(mp.IsWin)                            AS Wins,
       COUNT(*) - SUM(mp.IsWin)                 AS Losses,
       ROUND(100 * SUM(mp.IsWin) / COUNT(*), 1) AS WinPct
FROM qryMatchParticipants mp
JOIN PLAYERS p ON mp.PlayerID = p.PlayerID
JOIN TOURNAMENT_EDITIONS e ON mp.EditionID = e.EditionID
JOIN SURFACES s ON e.SurfaceID = s.SurfaceID
GROUP BY p.FullName, s.SurfaceName
HAVING COUNT(*) >= 20;

CREATE VIEW qryTournamentChampions AS
SELECT e.EditionYear, t.TournamentName, cat.CategoryName, s.SurfaceName,
       p.FullName AS Champion
FROM MATCHES m
JOIN ROUNDS r ON m.RoundID = r.RoundID
JOIN TOURNAMENT_EDITIONS e ON m.EditionID = e.EditionID
JOIN TOURNAMENTS t ON e.TournamentID = t.TournamentID
JOIN TOURNAMENT_CATEGORIES cat ON e.CategoryID = cat.CategoryID
JOIN SURFACES s ON e.SurfaceID = s.SurfaceID
JOIN PLAYERS p ON m.WinnerID = p.PlayerID
WHERE r.RoundCode = 'F';
-- NOTE: seven tables. Access needs five opening parentheses here; MySQL needs none.

CREATE VIEW qryTitleCount AS
SELECT p.FullName,
       COUNT(*)                                            AS Titles,
       SUM(CASE WHEN cat.IsGrandSlam = 1 THEN 1 ELSE 0 END) AS GrandSlamTitles
FROM MATCHES m
JOIN ROUNDS r ON m.RoundID = r.RoundID
JOIN TOURNAMENT_EDITIONS e ON m.EditionID = e.EditionID
JOIN TOURNAMENT_CATEGORIES cat ON e.CategoryID = cat.CategoryID
JOIN PLAYERS p ON m.WinnerID = p.PlayerID
WHERE r.RoundCode = 'F'
GROUP BY p.FullName;
-- NOTE: Access writes this as SUM(IIF(cat.IsGrandSlam = 1, 1, 0)).

CREATE VIEW qryPlayerEditionBestRound AS
SELECT mp.EditionID, mp.PlayerID, MAX(r.RoundSequence) AS BestRoundSequence
FROM qryMatchParticipants mp
JOIN ROUNDS r ON mp.RoundID = r.RoundID
GROUP BY mp.EditionID, mp.PlayerID;

CREATE VIEW qryPlayerTournamentResult AS
SELECT DISTINCT
       e.EditionYear, t.TournamentName, p.FullName,
       r.RoundName AS LastRoundPlayed,
       CASE WHEN r.RoundCode = 'F' AND mp.IsWin = 1 THEN 'Champion'
            ELSE CONCAT('Lost in ', r.RoundName) END AS Result
FROM qryPlayerEditionBestRound b
JOIN ROUNDS r ON b.BestRoundSequence = r.RoundSequence
JOIN TOURNAMENT_EDITIONS e ON b.EditionID = e.EditionID
JOIN TOURNAMENTS t ON e.TournamentID = t.TournamentID
JOIN PLAYERS p ON b.PlayerID = p.PlayerID
JOIN qryMatchParticipants mp
  ON mp.EditionID = b.EditionID AND mp.PlayerID = b.PlayerID AND mp.RoundID = r.RoundID;
-- NOTE: Access uses IIF() and the & operator. MySQL uses CASE WHEN and CONCAT(),
--       because || means OR in MySQL unless PIPES_AS_CONCAT is enabled.

CREATE VIEW qryHeadToHead AS
SELECT w.FullName AS Winner, l.FullName AS Loser, e.EditionYear, t.TournamentName,
       s.SurfaceName, r.RoundName, m.ScoreText
FROM MATCHES m
JOIN PLAYERS w ON m.WinnerID = w.PlayerID
JOIN PLAYERS l ON m.LoserID = l.PlayerID
JOIN TOURNAMENT_EDITIONS e ON m.EditionID = e.EditionID
JOIN TOURNAMENTS t ON e.TournamentID = t.TournamentID
JOIN SURFACES s ON e.SurfaceID = s.SurfaceID
JOIN ROUNDS r ON m.RoundID = r.RoundID;
-- NOTE: the Access version uses a PARAMETERS clause and prompts for two player
--       names. MySQL views cannot take parameters, so the filter moves to the
--       query:  SELECT * FROM qryHeadToHead
--               WHERE (Winner='Novak Djokovic' AND Loser='Rafael Nadal')
--                  OR (Winner='Rafael Nadal' AND Loser='Novak Djokovic');

CREATE VIEW qryServeSummary AS
SELECT p.FullName,
       COUNT(*)                                                          AS MatchesWithStats,
       ROUND(AVG(st.Aces), 2)                                            AS AvgAces,
       ROUND(AVG(st.DoubleFaults), 2)                                    AS AvgDoubleFaults,
       ROUND(100 * SUM(st.FirstServesIn) / SUM(st.ServePoints), 1)       AS FirstServePct,
       ROUND(100 * SUM(st.BreakPointsSaved) / SUM(st.BreakPointsFaced), 1) AS BreakPointsSavedPct
FROM MATCH_STATS st
JOIN PLAYERS p ON st.PlayerID = p.PlayerID
WHERE st.ServePoints > 0 AND st.BreakPointsFaced > 0
GROUP BY p.FullName
HAVING COUNT(*) >= 50;

CREATE VIEW qryRankingHistory AS
SELECT p.FullName, rk.RankingDate, rk.RankPosition, rk.RankPoints
FROM RANKINGS rk
JOIN PLAYERS p ON rk.PlayerID = p.PlayerID;

CREATE VIEW qryPlayerRecordByCountry AS
SELECT p.PlayerID, p.FullName, c.CountryName,
       SUM(mp.IsWin)            AS Wins,
       COUNT(*) - SUM(mp.IsWin) AS Losses
FROM qryMatchParticipants mp
JOIN PLAYERS p ON mp.PlayerID = p.PlayerID
JOIN COUNTRIES c ON p.CountryID = c.CountryID
GROUP BY p.PlayerID, p.FullName, c.CountryName;

CREATE VIEW qryCountrySuccess AS
SELECT c.CountryName,
       COUNT(DISTINCT p.PlayerID) AS Players,
       SUM(mp.IsWin)              AS Wins,
       COUNT(*) - SUM(mp.IsWin)   AS Losses
FROM qryMatchParticipants mp
JOIN PLAYERS p ON mp.PlayerID = p.PlayerID
JOIN COUNTRIES c ON p.CountryID = c.CountryID
GROUP BY c.CountryName;
-- NOTE: COUNT(DISTINCT x) does not exist in Access. There the same answer needs
--       two stacked queries. This is the clearest single dialect difference.

CREATE VIEW qryTitlesByPlayerSurface AS
SELECT p.PlayerID, p.FullName, s.SurfaceName, COUNT(*) AS Titles
FROM MATCHES m
JOIN ROUNDS r ON m.RoundID = r.RoundID
JOIN TOURNAMENT_EDITIONS e ON m.EditionID = e.EditionID
JOIN SURFACES s ON e.SurfaceID = s.SurfaceID
JOIN PLAYERS p ON m.WinnerID = p.PlayerID
WHERE r.RoundCode = 'F'
GROUP BY p.PlayerID, p.FullName, s.SurfaceName;

CREATE VIEW qryMultiSurfaceChampions AS
SELECT p.FullName,
       COUNT(DISTINCT s.SurfaceName) AS SurfacesWonOn,
       COUNT(*)                      AS Titles
FROM MATCHES m
JOIN ROUNDS r ON m.RoundID = r.RoundID
JOIN TOURNAMENT_EDITIONS e ON m.EditionID = e.EditionID
JOIN SURFACES s ON e.SurfaceID = s.SurfaceID
JOIN PLAYERS p ON m.WinnerID = p.PlayerID
WHERE r.RoundCode = 'F'
GROUP BY p.FullName
HAVING COUNT(DISTINCT s.SurfaceName) >= 2;
-- NOTE: one view in MySQL. In Access this needed a helper query first.

CREATE VIEW qryComebackWins AS
SELECT p.FullName, COUNT(*) AS WinsAfterLosingFirstSet
FROM MATCHES m
JOIN MATCH_SETS ms ON m.MatchID = ms.MatchID
JOIN PLAYERS p ON m.WinnerID = p.PlayerID
WHERE ms.SetNumber = 1 AND ms.WinnerGames < ms.LoserGames AND m.MatchStatus = 'Completed'
GROUP BY p.FullName;

SELECT 'views created' AS status, COUNT(*) AS n
FROM information_schema.views WHERE table_schema = 'tennis_analytics';
