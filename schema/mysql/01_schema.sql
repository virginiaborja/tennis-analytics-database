-- ============================================================
--  Professional Tennis Analytics Database - MySQL 8.0 schema
--  CSC 5023 Advanced Database Systems
--
--  Logically identical to access/TennisAnalytics.accdb:
--  13 tables, 16 foreign keys, 14 CHECK constraints.
--  Surrogate keys are supplied by the ETL, never generated here,
--  so both databases hold identical key values.
-- ============================================================

USE tennis_analytics;

SET FOREIGN_KEY_CHECKS = 0;
DROP TABLE IF EXISTS MATCH_STATS, MATCH_SETS, MATCHES, TOURNAMENT_ENTRIES,
                     RANKINGS, TOURNAMENT_EDITIONS, TOURNAMENTS, PLAYERS,
                     TOURNAMENT_CATEGORIES, ROUNDS, SURFACES, COUNTRIES, TOURS;
SET FOREIGN_KEY_CHECKS = 1;

-- ---------------------------------------------------------- lookups

CREATE TABLE TOURS (
  TourID   INT         NOT NULL,
  TourCode CHAR(3)     NOT NULL,
  TourName VARCHAR(50) NOT NULL,
  CONSTRAINT PK_TOURS PRIMARY KEY (TourID),
  CONSTRAINT UQ_TOURS_CODE UNIQUE (TourCode)
) ENGINE=InnoDB;

CREATE TABLE COUNTRIES (
  CountryID   INT         NOT NULL,
  IOCCode     CHAR(3)     NOT NULL,
  CountryName VARCHAR(60) NOT NULL,
  CONSTRAINT PK_COUNTRIES PRIMARY KEY (CountryID),
  CONSTRAINT UQ_COUNTRIES_IOC UNIQUE (IOCCode)
) ENGINE=InnoDB;

CREATE TABLE SURFACES (
  SurfaceID   INT         NOT NULL,
  SurfaceName VARCHAR(20) NOT NULL,
  CONSTRAINT PK_SURFACES PRIMARY KEY (SurfaceID),
  CONSTRAINT UQ_SURFACES_NAME UNIQUE (SurfaceName)
) ENGINE=InnoDB;

CREATE TABLE ROUNDS (
  RoundID       INT         NOT NULL,
  RoundCode     VARCHAR(5)  NOT NULL,
  RoundName     VARCHAR(30) NOT NULL,
  RoundSequence INT         NOT NULL,
  CONSTRAINT PK_ROUNDS PRIMARY KEY (RoundID),
  CONSTRAINT UQ_ROUNDS_CODE UNIQUE (RoundCode),
  CONSTRAINT UQ_ROUNDS_SEQ  UNIQUE (RoundSequence)
) ENGINE=InnoDB;

CREATE TABLE TOURNAMENT_CATEGORIES (
  CategoryID   INT         NOT NULL,
  CategoryCode VARCHAR(5)  NOT NULL,
  CategoryName VARCHAR(40) NOT NULL,
  IsGrandSlam  TINYINT     NOT NULL,
  CONSTRAINT PK_CATEGORIES PRIMARY KEY (CategoryID),
  CONSTRAINT UQ_CATEGORIES_CODE UNIQUE (CategoryCode)
) ENGINE=InnoDB;

-- ---------------------------------------------------------- entities

CREATE TABLE PLAYERS (
  PlayerID       INT         NOT NULL,
  TourID         INT         NOT NULL,
  SourcePlayerID VARCHAR(12) NOT NULL,
  FullName       VARCHAR(80) NOT NULL,
  FirstName      VARCHAR(40) NULL,
  LastName       VARCHAR(60) NULL,
  CountryID      INT         NULL,
  BirthDate      DATE        NULL,
  HeightCm       INT         NULL,
  PlaysHand      CHAR(1)     NULL,
  BackhandStyle  CHAR(1)     NULL,
  TurnedProYear  INT         NULL,
  CONSTRAINT PK_PLAYERS PRIMARY KEY (PlayerID),
  CONSTRAINT UQ_PLAYERS_SRC UNIQUE (TourID, SourcePlayerID),
  CONSTRAINT FK_PLAYERS_TOUR    FOREIGN KEY (TourID)    REFERENCES TOURS (TourID),
  CONSTRAINT FK_PLAYERS_COUNTRY FOREIGN KEY (CountryID) REFERENCES COUNTRIES (CountryID),
  CONSTRAINT CK_PLAYERS_HAND   CHECK (PlaysHand IS NULL OR PlaysHand IN ('R','L','U')),
  CONSTRAINT CK_PLAYERS_HEIGHT CHECK (HeightCm  IS NULL OR HeightCm BETWEEN 140 AND 230)
) ENGINE=InnoDB;

CREATE TABLE TOURNAMENTS (
  TournamentID   INT         NOT NULL,
  TourID         INT         NOT NULL,
  TournamentName VARCHAR(60) NOT NULL,
  CONSTRAINT PK_TOURNAMENTS PRIMARY KEY (TournamentID),
  CONSTRAINT UQ_TOURNAMENTS_NAME UNIQUE (TourID, TournamentName),
  CONSTRAINT FK_TOURNAMENTS_TOUR FOREIGN KEY (TourID) REFERENCES TOURS (TourID)
) ENGINE=InnoDB;

CREATE TABLE TOURNAMENT_EDITIONS (
  EditionID         INT           NOT NULL,
  TournamentID      INT           NOT NULL,
  EditionYear       INT           NOT NULL,
  SourceTourneyID   VARCHAR(20)   NOT NULL,
  StartDate         DATE          NOT NULL,
  SurfaceID         INT           NOT NULL,
  CategoryID        INT           NOT NULL,
  DrawSize          INT           NULL,
  IsIndoor          TINYINT       NULL,
  PrizePoolAmount   DECIMAL(12,2) NULL,
  PrizePoolCurrency CHAR(3)       NULL,
  CONSTRAINT PK_EDITIONS PRIMARY KEY (EditionID),
  CONSTRAINT UQ_EDITIONS_SRC  UNIQUE (SourceTourneyID),
  CONSTRAINT UQ_EDITIONS_YEAR UNIQUE (TournamentID, EditionYear),
  CONSTRAINT FK_EDITIONS_TOURNAMENT FOREIGN KEY (TournamentID) REFERENCES TOURNAMENTS (TournamentID),
  CONSTRAINT FK_EDITIONS_SURFACE    FOREIGN KEY (SurfaceID)    REFERENCES SURFACES (SurfaceID),
  CONSTRAINT FK_EDITIONS_CATEGORY   FOREIGN KEY (CategoryID)   REFERENCES TOURNAMENT_CATEGORIES (CategoryID),
  CONSTRAINT CK_EDITIONS_YEAR CHECK (EditionYear BETWEEN 1968 AND 2026)
) ENGINE=InnoDB;

-- ------------------------------------------------------- associative

CREATE TABLE TOURNAMENT_ENTRIES (
  EditionID INT        NOT NULL,
  PlayerID  INT        NOT NULL,
  Seed      INT        NULL,
  EntryType VARCHAR(4) NULL,
  CONSTRAINT PK_ENTRIES PRIMARY KEY (EditionID, PlayerID),
  CONSTRAINT FK_ENTRIES_EDITION FOREIGN KEY (EditionID) REFERENCES TOURNAMENT_EDITIONS (EditionID) ON DELETE CASCADE,
  CONSTRAINT FK_ENTRIES_PLAYER  FOREIGN KEY (PlayerID)  REFERENCES PLAYERS (PlayerID),
  CONSTRAINT CK_ENTRIES_SEED CHECK (Seed IS NULL OR Seed BETWEEN 1 AND 40)
) ENGINE=InnoDB;

-- ------------------------------------------------------------ facts

CREATE TABLE MATCHES (
  MatchID         INT         NOT NULL,
  EditionID       INT         NOT NULL,
  RoundID         INT         NOT NULL,
  MatchNum        INT         NOT NULL,
  WinnerID        INT         NOT NULL,
  LoserID         INT         NOT NULL,
  ScoreText       VARCHAR(40) NULL,
  BestOf          INT         NOT NULL,
  MinutesDuration INT         NULL,
  MatchStatus     VARCHAR(10) NOT NULL,
  CONSTRAINT PK_MATCHES PRIMARY KEY (MatchID),
  CONSTRAINT UQ_MATCHES_NUM UNIQUE (EditionID, MatchNum),
  CONSTRAINT FK_MATCHES_EDITION FOREIGN KEY (EditionID) REFERENCES TOURNAMENT_EDITIONS (EditionID) ON DELETE CASCADE,
  CONSTRAINT FK_MATCHES_ROUND   FOREIGN KEY (RoundID)   REFERENCES ROUNDS (RoundID),
  CONSTRAINT FK_MATCHES_WINNER  FOREIGN KEY (WinnerID)  REFERENCES PLAYERS (PlayerID),
  CONSTRAINT FK_MATCHES_LOSER   FOREIGN KEY (LoserID)   REFERENCES PLAYERS (PlayerID),
  CONSTRAINT CK_MATCHES_DIFFERENT_PLAYERS CHECK (WinnerID <> LoserID),
  CONSTRAINT CK_MATCHES_BESTOF  CHECK (BestOf IN (3,5)),
  CONSTRAINT CK_MATCHES_MINUTES CHECK (MinutesDuration IS NULL OR (MinutesDuration > 0 AND MinutesDuration < 600)),
  CONSTRAINT CK_MATCHES_STATUS  CHECK (MatchStatus IN ('Completed','Retired','Walkover','Defaulted','Unknown'))
) ENGINE=InnoDB;

CREATE TABLE MATCH_SETS (
  MatchID             INT NOT NULL,
  SetNumber           INT NOT NULL,
  WinnerGames         INT NOT NULL,
  LoserGames          INT NOT NULL,
  TiebreakLoserPoints INT NULL,
  IsMatchTiebreak     TINYINT NOT NULL,
  CONSTRAINT PK_MATCH_SETS PRIMARY KEY (MatchID, SetNumber),
  CONSTRAINT FK_SETS_MATCH FOREIGN KEY (MatchID) REFERENCES MATCHES (MatchID) ON DELETE CASCADE,
  CONSTRAINT CK_SETS_SETNUMBER CHECK (SetNumber BETWEEN 1 AND 5),
  CONSTRAINT CK_SETS_GAMES     CHECK (WinnerGames >= 0 AND LoserGames >= 0)
) ENGINE=InnoDB;

CREATE TABLE MATCH_STATS (
  MatchID              INT NOT NULL,
  PlayerID             INT NOT NULL,
  Aces                 INT NULL,
  DoubleFaults         INT NULL,
  ServePoints          INT NULL,
  FirstServesIn        INT NULL,
  FirstServePointsWon  INT NULL,
  SecondServePointsWon INT NULL,
  ServeGames           INT NULL,
  BreakPointsSaved     INT NULL,
  BreakPointsFaced     INT NULL,
  CONSTRAINT PK_MATCH_STATS PRIMARY KEY (MatchID, PlayerID),
  CONSTRAINT FK_STATS_MATCH  FOREIGN KEY (MatchID)  REFERENCES MATCHES (MatchID) ON DELETE CASCADE,
  CONSTRAINT FK_STATS_PLAYER FOREIGN KEY (PlayerID) REFERENCES PLAYERS (PlayerID),
  CONSTRAINT CK_STATS_NONNEG      CHECK (Aces IS NULL OR Aces >= 0),
  CONSTRAINT CK_STATS_FIRSTSERVE  CHECK (FirstServesIn IS NULL OR ServePoints IS NULL OR FirstServesIn <= ServePoints),
  CONSTRAINT CK_STATS_BREAKPOINTS CHECK (BreakPointsSaved IS NULL OR BreakPointsFaced IS NULL OR BreakPointsSaved <= BreakPointsFaced)
) ENGINE=InnoDB;

CREATE TABLE RANKINGS (
  PlayerID     INT  NOT NULL,
  RankingDate  DATE NOT NULL,
  RankPosition INT  NOT NULL,
  RankPoints   INT  NULL,
  CONSTRAINT PK_RANKINGS PRIMARY KEY (PlayerID, RankingDate),
  CONSTRAINT FK_RANKINGS_PLAYER FOREIGN KEY (PlayerID) REFERENCES PLAYERS (PlayerID) ON DELETE CASCADE,
  CONSTRAINT CK_RANKINGS_POSITION CHECK (RankPosition >= 1)
) ENGINE=InnoDB;

SELECT 'schema created' AS status, COUNT(*) AS tables_created
FROM information_schema.tables
WHERE table_schema = 'tennis_analytics' AND table_type = 'BASE TABLE';
