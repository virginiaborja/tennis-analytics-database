# Data

## What is committed

| Folder | Contents | Why |
|---|---|---|
| `reference/` | `TOURS`, `COUNTRIES`, `SURFACES`, `ROUNDS`, `TOURNAMENT_CATEGORIES`, `TOURNAMENTS`, `TOURNAMENT_EDITIONS`, `PLAYERS` — **complete** | Small (152 KB total) and genuinely part of the schema's reference data. |
| `samples/` | A **coherent slice** of the fact tables: the first 200 matches, plus only the `MATCH_SETS`, `MATCH_STATS` and `TOURNAMENT_ENTRIES` rows that join to them, plus 499 ranking rows | Loads and joins cleanly, so the queries can be demonstrated without the full dataset. Not disconnected file heads. |
| `load/02_load.sql` | `LOAD DATA INFILE` script | Loads parent tables first with foreign key checks left on, so a successful load is itself a referential integrity test. |
| `schema.ini` | Column type declarations | The Access text import driver guesses types from the first rows and gets nullable numerics wrong; this states them explicitly. |

## What is not committed

Excluded by `.gitignore`, still present locally, all regenerable:

| Path | Size | Regenerate with |
|---|---|---|
| `raw/` | 6.3 MB — 11 raw season CSVs | download from [TML-Database](https://github.com/Tennismylife/TML-Database) — see the licence note below |
| `processed/` | 4.8 MB — full normalised load files | `python etl/build_dataset.py` |
| `TennisAnalytics.accdb` | 13.8 MB | `schema\access\build_access_db.ps1` |
| `tennis_analytics_dump.sql` | 5.4 MB full dump | `mysqldump`, or the schema + load scripts |

## Loading the full dataset

`02_load.sql` uses `LOAD DATA INFILE`, which MySQL restricts to the folder named by `@@secure_file_priv` (by default `C:\ProgramData\MySQL\MySQL Server 8.0\Uploads`). Copy `data/processed/*.csv` there first, then run the script.

Row counts in the full set: 24,880 matches · 64,792 match sets · 49,472 stat rows · 25,422 tournament entries · 25,386 ranking snapshots.

## Source and licence

Raw data: **TML-Database (TennisMyLife)** — <https://github.com/Tennismylife/TML-Database>

That repository has **no license file** (`license: null`); its README grants "personal, educational and non-commercial research use" only and states that "redistribution or resale of the raw database is not authorized". That is why `raw/` is gitignored rather than committed — it must be downloaded from the source, not from here. `reference/` and `samples/` hold derived, normalised subsets only. Full attribution is in the [root README](../README.md#data-source--license).

## Scope

ATP singles, seasons 2015–2024. The 2020 season is intentionally sparse (32 tournament editions against a typical 65) because of the pandemic-shortened calendar — Wimbledon 2020 is correctly absent, which the demo script uses as a data-integrity check.

`TOURS` already contains both `ATP` and `WTA` rows, and every player and tournament key is unique on `(TourID, source id)`. WTA data can be loaded alongside the ATP data without key collisions or schema changes.
