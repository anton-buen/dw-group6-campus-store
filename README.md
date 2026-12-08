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

* **PostgreSQL 16** with `psql`, `createdb`, `dropdb`, `pg_dump`, and `pg_restore` on your `PATH`
* **Metabase (Free Edition)** (optional, to rebuild the interactive dashboard locally from `dashboard/dashboard_spec.json`)

Run all commands below from the root of this repository in a system terminal (PowerShell / Bash), **not** inside `psql`.

---

## Complete Fresh-Laptop Build (In Order)

### 0. Create Clean Database & Load Initial Source
```powershell
dropdb --if-exists campus_store
createdb campus_store
psql -d campus_store -f source/01_campus_store_source.sql
psql -d campus_store -f sql/00_setup/01_schemas.sql
psql -d campus_store -f sql/00_setup/02_star_schema.sql

