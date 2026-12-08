# UST Campus Store Warehouse — Group 6

**Course:** CSELEC1C Data Warehousing · Final Case Study (100 points)  
**Database:** PostgreSQL 16 (`campus_store`)  
**BI Dashboard:** Metabase (Free Edition) — see `dashboard/README.md` and `dashboard/dashboard_spec.json`  
**Verified Final Baseline:** `9,359` fact lines · `₱1,541,459.50` net sales (`mart.v_net_sales`)

---

## Group 6 Roles

| Member | Role | Owned Areas |
| :--- | :--- | :--- |
| **Buenafe, Antonio III B.** | Data Architect | Grain, star schema, shared dimensions (`shared.*`), SCD Type 2 design, ADRs & Bus Matrix |
| **Pangan, Marc Stephen S.** | ETL Engineer | Staging (`stg.*`), intermediate cleaning (`int.*`), surrogate keys, CDC, backfill, runbook |
| **Fian, Althea Kate P.** | Data Steward | Data-quality tests, rejects (`rej.*`), audit totals, freshness alert, RLS, lineage |
| **Cupalao, Andrei Jonathan E.** | Query Analyst | Governed `mart.v_net_sales` metric, Q1–Q6 analytical SQL, Metabase dashboard |
| **Ilano, Dwayne Anthony E.** | Performance Tuner | `EXPLAIN (ANALYZE, BUFFERS)` plans, summary materialized view, backup & recovery drill |

---

## Prerequisites

* **PostgreSQL 16+** with `psql`, `createdb`, `dropdb`, `pg_dump`, and `pg_restore` on your `PATH`
* **Metabase (Free Edition)** (optional, to rebuild the interactive dashboard locally from `dashboard/dashboard_spec.json`)

Run all commands below from the root of this repository in a system terminal (PowerShell / Bash), **not** inside `psql`.

---

## Complete Fresh-Laptop Build (In Order)

### 0. Create Clean Database & Load Initial Source
```powershell
psql -d postgres -c "DROP DATABASE IF EXISTS campus_store WITH (FORCE);" -c "CREATE DATABASE campus_store;"
psql -d campus_store -f source/01_campus_store_source.sql
psql -d campus_store -f sql/00_setup/01_schemas.sql
psql -d campus_store -f sql/00_setup/02_star_schema.sql
```

### 1. Session 1 — Staging, Cleaning, Star Schema, Shared Dimensions & Data Quality
```powershell
psql -d campus_store -f sql/01_staging/01_stage_source.sql
psql -d campus_store -f sql/02_intermediate/02_clean_dimensions.sql
psql -d campus_store -f sql/02_intermediate/01_clean_sales.sql
psql -d campus_store -f sql/02_intermediate/03_clean_enrollment.sql
psql -d campus_store -f sql/03_marts/01_load_dimensions.sql
psql -d campus_store -f sql/03_marts/03_shared_dimensions.sql
psql -d campus_store -f sql/03_marts/02_load_fct_sales.sql
psql -d campus_store -f sql/04_tests/02_audit_totals.sql
psql -d campus_store -f sql/04_tests/01_data_quality_tests.sql
psql -d campus_store -f sql/04_tests/03_freshness_alert.sql
```

**Session 1 Checkpoints:** `src.sales` (`8,815`) = `mart.fct_sales` (`8,780`) + `rej.rej_sales` (`20`) + `int.int_sales_dedup_removed` (`15`), `0.00` unexplained peso variance; all 5 DQ checks `PASS`; freshness alert flags `BKS-QPAV` stale by `7` days as of `2026-05-01`.

### 2. Session 2 — CDC, SCD Type 2, Schema Evolution, Backfill & Analytics
```powershell
psql -d campus_store -f source/02_source_changes_to_may07.sql
psql -d campus_store -f sql/05_cdc/01_watermark_load.sql
psql -d campus_store -f sql/04_tests/02_audit_totals.sql

psql -d campus_store -f source/03_change_log_may08_to_14.sql
psql -d campus_store -f sql/05_cdc/02_change_log_load.sql
psql -d campus_store -f sql/05_cdc/02_change_log_load.sql

psql -d campus_store -f source/04_price_change_may15.sql
psql -d campus_store -f sql/05_cdc/03_scd2_product_price.sql

psql -d campus_store -f source/05_late_sales_and_new_column_may19.sql
psql -d campus_store -f sql/05_cdc/04_late_data_and_new_column.sql

psql -d campus_store -f source/06_reextract_2026-03-17.sql
psql -d campus_store -f sql/05_cdc/05_rerun_and_backfill.sql

psql -d campus_store -f sql/03_marts/04_metric_net_sales.sql
psql -d campus_store -f sql/06_analytics/business_questions.sql
```

**Session 2 Checkpoints:** `mart.v_net_sales` holds **`9,359` rows** and **`₱1,541,459.50`** net sales; all Q1–Q6 reconciliation assertions `PASS`; `mart.mv_net_sales_branch_term` cuts Q1 shared-buffer hits from `173` to `1`.

### 3. Session 3 — Row-Level Security & Backup / Recovery
```powershell
psql -d campus_store -f sql/07_security/01_row_level_security.sql
pg_dump -Fc -d campus_store -f sql/08_ops/campus_store.dump
pg_dumpall --roles-only -f sql/08_ops/roles.sql
```

**Session 3 Checkpoints:** Owner sees all `9,359` rows (`₱1,541,459.50`), `mgr_bks_main` sees only `1,915` rows (`₱615,484.50`), and `mgr_cnt_carp` sees only `2,716` rows (`₱170,181.00`). See `sql/08_ops/backup_and_restore.md` and `docs/07_runbook_template.md` for full recovery benchmarks and procedures.