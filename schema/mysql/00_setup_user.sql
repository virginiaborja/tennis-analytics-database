-- ============================================================
--  Professional Tennis Analytics Database - MySQL setup
--  CSC 5023 Advanced Database Systems
--
--  Run ONCE as root. Creates the schema and a local application
--  user so the rest of the build never needs root credentials.
--
--    mysql -u root -p < mysql\00_setup_user.sql
--
--  (You will be prompted for your root password. Nothing is stored.)
-- ============================================================

CREATE DATABASE IF NOT EXISTS tennis_analytics
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_0900_ai_ci;

-- Local development account only. Not for any other machine.
-- The password below is a placeholder. Choose your own before running,
-- and use the same value in tools/RUN_SETUP.bat if you use that script.
CREATE USER IF NOT EXISTS 'tennis_app'@'localhost'
  IDENTIFIED BY 'CHANGE_ME_local_only';   -- <<< set your own local password here

GRANT ALL PRIVILEGES ON tennis_analytics.* TO 'tennis_app'@'localhost';

-- FILE is required for LOAD DATA INFILE, which is how the CSVs load.
GRANT FILE ON *.* TO 'tennis_app'@'localhost';

FLUSH PRIVILEGES;

SELECT 'setup complete' AS status,
       VERSION()        AS mysql_version,
       @@secure_file_priv AS uploads_folder;
