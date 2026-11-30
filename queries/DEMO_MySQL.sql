-- ============================================================
--  MySQL DEMO SCRIPT  -  CSC 5023  -  Virginia Borja
--
--  Open a connection FIRST (Database > Connect to Database),
--  then open this file.
--
--  Run ONE statement at a time: click anywhere inside it and
--  press Ctrl+Enter.  Do NOT press the lightning bolt without
--  the cursor placed - that runs the whole script at once.
-- ============================================================

USE tennis_analytics;


-- ------------------------------------------------------------
-- STEP 1  -  "The same thirteen tables, created with MySQL DDL."
-- ------------------------------------------------------------
SELECT TABLE_NAME, TABLE_ROWS
FROM information_schema.TABLES
WHERE TABLE_SCHEMA = 'tennis_analytics' AND TABLE_TYPE = 'BASE TABLE'
ORDER BY TABLE_NAME;


-- ------------------------------------------------------------
-- STEP 2  -  "Same query, same numbers."
--            Federer 251-50, Djokovic 491-76 - identical to Access.
-- ------------------------------------------------------------
SELECT FullName, MatchesPlayed, Wins, Losses, WinPct
FROM qryPlayerCareerRecord
WHERE FullName IN ('Roger Federer', 'Novak Djokovic')
ORDER BY WinPct DESC;


-- ------------------------------------------------------------
-- STEP 3  -  "Same logic, different dialect."
--            Access writes this with IIF() and the & operator.
--            MySQL uses CASE WHEN and CONCAT(), because in MySQL
--            the double pipe means OR, not concatenation.
-- ------------------------------------------------------------
SELECT TournamentName, Result
FROM qryPlayerTournamentResult
WHERE FullName = 'Carlos Alcaraz'
  AND EditionYear = 2024
  AND TournamentName IN ('Australian Open', 'Roland Garros', 'Wimbledon', 'US Open')
ORDER BY TournamentName;


-- ------------------------------------------------------------
-- STEP 4  -  "COUNT(DISTINCT) works here. It does not exist in Access."
--            In Access this needed two stacked queries.
-- ------------------------------------------------------------
SELECT FullName, SurfacesWonOn, Titles
FROM qryMultiSurfaceChampions
ORDER BY SurfacesWonOn DESC, Titles DESC
LIMIT 6;


-- ------------------------------------------------------------
-- STEP 5  -  "And look at the view names - all lowercase."
--            Created as qryMatchParticipants; MySQL folded the case.
--            Access preserves it. This breaks applications on migration.
-- ------------------------------------------------------------
SELECT TABLE_NAME AS view_name
FROM information_schema.VIEWS
WHERE TABLE_SCHEMA = 'tennis_analytics'
ORDER BY TABLE_NAME;


-- ------------------------------------------------------------
--  SPARE  -  if you are asked for something extra
-- ------------------------------------------------------------

-- Wimbledon champions, every season (2020 correctly absent)
SELECT EditionYear, Champion
FROM qryTournamentChampions
WHERE TournamentName = 'Wimbledon'
ORDER BY EditionYear;

-- Head-to-head: Access prompts with PARAMETERS, MySQL filters with WHERE
SELECT EditionYear, TournamentName, SurfaceName, RoundName, Winner, ScoreText
FROM qryHeadToHead
WHERE (Winner = 'Novak Djokovic' AND Loser = 'Rafael Nadal')
   OR (Winner = 'Rafael Nadal'   AND Loser = 'Novak Djokovic')
ORDER BY EditionYear;
