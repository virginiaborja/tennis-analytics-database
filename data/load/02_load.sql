-- ============================================================
--  Load data into MySQL from data/processed/*.csv
--
--  These are the SAME generated files the Access database loads
--  from, which is what makes "same query, same answer on both
--  platforms" a real test rather than a coincidence.
--
--  Files must first be copied to the folder named by
--  @@secure_file_priv:
--    C:\ProgramData\MySQL\MySQL Server 8.0\Uploads
--
--  Foreign key checks stay ON throughout: tables load parent-first,
--  so a successful load is itself a referential integrity test.
-- ============================================================

USE tennis_analytics;

DELETE FROM MATCH_STATS;
DELETE FROM MATCH_SETS;
DELETE FROM MATCHES;
DELETE FROM TOURNAMENT_ENTRIES;
DELETE FROM RANKINGS;
DELETE FROM TOURNAMENT_EDITIONS;
DELETE FROM TOURNAMENTS;
DELETE FROM PLAYERS;
DELETE FROM TOURNAMENT_CATEGORIES;
DELETE FROM ROUNDS;
DELETE FROM SURFACES;
DELETE FROM COUNTRIES;
DELETE FROM TOURS;

-- ---------------------------------------------------------- lookups

LOAD DATA INFILE 'C:/ProgramData/MySQL/MySQL Server 8.0/Uploads/TOURS.csv'
INTO TABLE TOURS
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\r\n' IGNORE 1 ROWS
(TourID, TourCode, TourName);

LOAD DATA INFILE 'C:/ProgramData/MySQL/MySQL Server 8.0/Uploads/COUNTRIES.csv'
INTO TABLE COUNTRIES
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\r\n' IGNORE 1 ROWS
(CountryID, IOCCode, CountryName);

LOAD DATA INFILE 'C:/ProgramData/MySQL/MySQL Server 8.0/Uploads/SURFACES.csv'
INTO TABLE SURFACES
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\r\n' IGNORE 1 ROWS
(SurfaceID, SurfaceName);

LOAD DATA INFILE 'C:/ProgramData/MySQL/MySQL Server 8.0/Uploads/ROUNDS.csv'
INTO TABLE ROUNDS
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\r\n' IGNORE 1 ROWS
(RoundID, RoundCode, RoundName, RoundSequence);

LOAD DATA INFILE 'C:/ProgramData/MySQL/MySQL Server 8.0/Uploads/TOURNAMENT_CATEGORIES.csv'
INTO TABLE TOURNAMENT_CATEGORIES
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\r\n' IGNORE 1 ROWS
(CategoryID, CategoryCode, CategoryName, IsGrandSlam);

-- ---------------------------------------------------------- entities
-- Empty CSV fields become NULL rather than 0 or '' - handled with
-- user variables and NULLIF on every nullable column.

LOAD DATA INFILE 'C:/ProgramData/MySQL/MySQL Server 8.0/Uploads/PLAYERS.csv'
INTO TABLE PLAYERS
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\r\n' IGNORE 1 ROWS
(PlayerID, TourID, SourcePlayerID, FullName,
 @FirstName, @LastName, @CountryID, @BirthDate, @HeightCm,
 @PlaysHand, @BackhandStyle, @TurnedProYear)
SET FirstName     = NULLIF(@FirstName, ''),
    LastName      = NULLIF(@LastName, ''),
    CountryID     = NULLIF(@CountryID, ''),
    BirthDate     = NULLIF(@BirthDate, ''),
    HeightCm      = NULLIF(@HeightCm, ''),
    PlaysHand     = NULLIF(@PlaysHand, ''),
    BackhandStyle = NULLIF(@BackhandStyle, ''),
    TurnedProYear = NULLIF(@TurnedProYear, '');

LOAD DATA INFILE 'C:/ProgramData/MySQL/MySQL Server 8.0/Uploads/TOURNAMENTS.csv'
INTO TABLE TOURNAMENTS
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\r\n' IGNORE 1 ROWS
(TournamentID, TourID, TournamentName);

LOAD DATA INFILE 'C:/ProgramData/MySQL/MySQL Server 8.0/Uploads/TOURNAMENT_EDITIONS.csv'
INTO TABLE TOURNAMENT_EDITIONS
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\r\n' IGNORE 1 ROWS
(EditionID, TournamentID, EditionYear, SourceTourneyID, StartDate,
 SurfaceID, CategoryID, @DrawSize, @IsIndoor, @PrizePoolAmount, @PrizePoolCurrency)
SET DrawSize          = NULLIF(@DrawSize, ''),
    IsIndoor          = NULLIF(@IsIndoor, ''),
    PrizePoolAmount   = NULLIF(@PrizePoolAmount, ''),
    PrizePoolCurrency = NULLIF(@PrizePoolCurrency, '');

-- ------------------------------------------------------- associative

LOAD DATA INFILE 'C:/ProgramData/MySQL/MySQL Server 8.0/Uploads/TOURNAMENT_ENTRIES.csv'
INTO TABLE TOURNAMENT_ENTRIES
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\r\n' IGNORE 1 ROWS
(EditionID, PlayerID, @Seed, @EntryType)
SET Seed      = NULLIF(@Seed, ''),
    EntryType = NULLIF(@EntryType, '');

-- ------------------------------------------------------------ facts

LOAD DATA INFILE 'C:/ProgramData/MySQL/MySQL Server 8.0/Uploads/MATCHES.csv'
INTO TABLE MATCHES
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\r\n' IGNORE 1 ROWS
(MatchID, EditionID, RoundID, MatchNum, WinnerID, LoserID,
 @ScoreText, BestOf, @MinutesDuration, MatchStatus)
SET ScoreText       = NULLIF(@ScoreText, ''),
    MinutesDuration = NULLIF(@MinutesDuration, '');

LOAD DATA INFILE 'C:/ProgramData/MySQL/MySQL Server 8.0/Uploads/MATCH_SETS.csv'
INTO TABLE MATCH_SETS
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\r\n' IGNORE 1 ROWS
(MatchID, SetNumber, WinnerGames, LoserGames, @TiebreakLoserPoints, IsMatchTiebreak)
SET TiebreakLoserPoints = NULLIF(@TiebreakLoserPoints, '');

LOAD DATA INFILE 'C:/ProgramData/MySQL/MySQL Server 8.0/Uploads/MATCH_STATS.csv'
INTO TABLE MATCH_STATS
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\r\n' IGNORE 1 ROWS
(MatchID, PlayerID, @Aces, @DoubleFaults, @ServePoints, @FirstServesIn,
 @FirstServePointsWon, @SecondServePointsWon, @ServeGames,
 @BreakPointsSaved, @BreakPointsFaced)
SET Aces                 = NULLIF(@Aces, ''),
    DoubleFaults         = NULLIF(@DoubleFaults, ''),
    ServePoints          = NULLIF(@ServePoints, ''),
    FirstServesIn        = NULLIF(@FirstServesIn, ''),
    FirstServePointsWon  = NULLIF(@FirstServePointsWon, ''),
    SecondServePointsWon = NULLIF(@SecondServePointsWon, ''),
    ServeGames           = NULLIF(@ServeGames, ''),
    BreakPointsSaved     = NULLIF(@BreakPointsSaved, ''),
    BreakPointsFaced     = NULLIF(@BreakPointsFaced, '');

LOAD DATA INFILE 'C:/ProgramData/MySQL/MySQL Server 8.0/Uploads/RANKINGS.csv'
INTO TABLE RANKINGS
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\r\n' IGNORE 1 ROWS
(PlayerID, RankingDate, RankPosition, @RankPoints)
SET RankPoints = NULLIF(@RankPoints, '');

-- ----------------------------------------------------------- report

SELECT 'TOURS' AS table_name, COUNT(*) AS rows_loaded FROM TOURS
UNION ALL SELECT 'COUNTRIES', COUNT(*) FROM COUNTRIES
UNION ALL SELECT 'SURFACES', COUNT(*) FROM SURFACES
UNION ALL SELECT 'ROUNDS', COUNT(*) FROM ROUNDS
UNION ALL SELECT 'TOURNAMENT_CATEGORIES', COUNT(*) FROM TOURNAMENT_CATEGORIES
UNION ALL SELECT 'PLAYERS', COUNT(*) FROM PLAYERS
UNION ALL SELECT 'TOURNAMENTS', COUNT(*) FROM TOURNAMENTS
UNION ALL SELECT 'TOURNAMENT_EDITIONS', COUNT(*) FROM TOURNAMENT_EDITIONS
UNION ALL SELECT 'TOURNAMENT_ENTRIES', COUNT(*) FROM TOURNAMENT_ENTRIES
UNION ALL SELECT 'MATCHES', COUNT(*) FROM MATCHES
UNION ALL SELECT 'MATCH_SETS', COUNT(*) FROM MATCH_SETS
UNION ALL SELECT 'MATCH_STATS', COUNT(*) FROM MATCH_STATS
UNION ALL SELECT 'RANKINGS', COUNT(*) FROM RANKINGS;
