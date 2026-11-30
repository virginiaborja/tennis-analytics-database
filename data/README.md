# Data

## What is committed

Only the **generic lookup tables** — the coded vocabularies the schema depends on, which are not derived from the licensed source data:

| File | Rows | Contents |
|---|---|---|
| `reference/TOURS.csv` | 2 | ATP / WTA |
| `reference/SURFACES.csv` | 3 | Clay, Grass, Hard |
| `reference/ROUNDS.csv` | 8 | Round codes, names and `RoundSequence` ordering |
| `reference/TOURNAMENT_CATEGORIES.csv` | 5 | Grand Slam, Masters 1000, 500, 250, Tour Finals |
| `reference/COUNTRIES.csv` | 74 | IOC country codes |

Plus the scripts that load and describe the data:

| File | Purpose |
|---|---|
| `load/02_load.sql` | `LOAD DATA INFILE` script. Loads parent tables first with foreign key checks left on, so a successful load is itself a referential integrity test. |
| `schema.ini` | Column type declarations. The Access text import driver guesses types from the first rows and gets nullable numerics wrong; this states them explicitly. |

## What is not committed

The match, player and tournament data is derived from TML-Database, whose terms permit **non-commercial use only** and state that *"redistribution or resale of the raw database is not authorized"*. None of it is published here — not the raw files, and not tables derived from them:

| Path | Size | How to regenerate |
|---|---|---|
| `raw/` | 6.3 MB — 11 season CSVs + player master | Download from [TML-Database](https://github.com/Tennismylife/TML-Database) |
| `processed/` | 4.8 MB — all 13 normalised tables | `python etl/build_dataset.py` |
| `reference/PLAYERS.csv`, `TOURNAMENTS.csv`, `TOURNAMENT_EDITIONS.csv` | 79 KB | copy from `processed/` after running the ETL |
| `samples/` | 42 KB | not needed once `processed/` exists |
| `TennisAnalytics.accdb` | 13.8 MB | `schema\access\build_access_db.ps1` |
| `tennis_analytics_dump.sql` | 5.4 MB | `mysqldump`, or the schema + load scripts |

## Rebuilding the full dataset

```powershell
# 1. download the season files from TML-Database into data/raw/
# 2. normalise them into data/processed/ (all 13 tables)
python etl/build_dataset.py
python etl/validate_dataset.py
```

`build_dataset.py` writes every table to `data/processed/`. The five lookup CSVs in `reference/` are simply copies of their `processed/` counterparts, kept in the repository so the schema is readable without downloading anything.

Loading then needs the CSVs where MySQL will accept them: `02_load.sql` uses `LOAD DATA INFILE`, which is restricted to the folder named by `@@secure_file_priv` (by default `C:\ProgramData\MySQL\MySQL Server 8.0\Uploads`). Copy `data/processed/*.csv` there first.

Row counts in the full set: 24,880 matches · 64,792 match sets · 49,472 stat rows · 25,422 tournament entries · 25,386 ranking snapshots · 732 players · 621 tournament editions.

## Source and licence

Raw data: **TML-Database (TennisMyLife)** — <https://github.com/Tennismylife/TML-Database>

That repository has **no license file** (`license: null`); its README grants *"personal, educational and non-commercial research use"* only. Full attribution is in the [root README](../README.md#data-source--license).

## Scope

ATP singles, seasons 2015–2024. The 2020 season is intentionally sparse (32 tournament editions against a typical 65) because of the pandemic-shortened calendar — Wimbledon 2020 is correctly absent, which the demo script uses as a data-integrity check.

`TOURS` already contains both `ATP` and `WTA` rows, and every player and tournament key is unique on `(TourID, source id)`. WTA data can be loaded alongside the ATP data without key collisions or schema changes.
