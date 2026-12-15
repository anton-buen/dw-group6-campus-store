# Performance & Recovery Drill Benchmark Report

- **Role:** Performance Tuner
- **Prepared by:** Dwayne Anthony Ilano (`dwun03`)
- **Database:** `campus_store` (PostgreSQL)

## Session 2 plan comparison

The fact-backed ROLLUP over `mart.v_net_sales` used 173 shared-buffer hits and took 12.800 ms. The same branch/term aggregation over `mart.mv_net_sales_branch_term` used 1 shared-buffer hit and took 0.151 ms. The materialized view is refreshed from the governed metric; net sales is not redefined in the summary.

Full plans are in `evidence/session2_plan_before.txt` and `evidence/session2_plan_after.txt`.

## Session 3 backup and recovery

| Step | Command or check | Result |
|---|---|---|
| Before | `SELECT COUNT(*) FROM mart.fct_sales;` and `SELECT SUM(net_sales) FROM mart.v_net_sales;` | 9,359 rows; 1,541,594.50 net sales |
| Backup | `pg_dump -Fc -U postgres -d campus_store -f sql/08_ops/campus_store_recovery.dump` | 1,111,981 bytes (1,085.92 KB); 0.709 seconds |
| Injected failure | `DROP TABLE mart.fct_sales CASCADE;` | Dropped dependent view `mart.v_net_sales` and materialized view `mart.mv_net_sales_branch_term`. The table's RLS policy and grants were also absent after the drop. |
| Restore | `pg_restore --clean --if-exists --exit-on-error -U postgres -d campus_store sql/08_ops/campus_store_recovery.dump` | Exit code 0; 1.173 seconds |
| Post-restore maintenance | `ANALYZE;` then `REFRESH MATERIALIZED VIEW mart.mv_net_sales_branch_term;` | Completed successfully |
| After | `SELECT COUNT(*) AS rows, SUM(net_sales) AS net_sales FROM mart.v_net_sales;` | 9,359 rows; 1,541,594.50 net sales |
| Security objects | Inspect `pg_policies` and `information_schema.role_table_grants` for `mart.fct_sales` | `rls_fct_sales_branch_only` and all 8 prior grants, including `role_branch_manager` SELECT, were restored |

The baseline, post-drop, and post-restore command output is captured in `evidence/session3_pre_drop_inventory.txt`, `evidence/session3_after_drop_inventory.txt`, and `evidence/session3_post_restore_inventory.txt`. The local recovery archive is ignored by Git and must not be committed.