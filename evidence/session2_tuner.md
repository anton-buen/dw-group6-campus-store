# Session 2 — Performance Tuner Evidence

| Rubric item | Evidence | What it demonstrates |
|---|---|---|
| 2.9 Analytical SQL | [`business_questions.sql`](../sql/06_analytics/business_questions.sql) and [`session2_analytical_sql_output.txt`](session2_analytical_sql_output.txt) | Q1–Q6 results; Q1 ROLLUP and Q2 CUBE subtotals reconcile to the governed metric. Each assertion checks the 1,541,459.50 baseline and raises an error on mismatch. |
| 2.9 Query plans | [`session2_q1_explain.txt`](session2_q1_explain.txt), [`session2_q2_explain.txt`](session2_q2_explain.txt), [`session2_q3_explain.txt`](session2_q3_explain.txt), [`session2_q4a_explain.txt`](session2_q4a_explain.txt), [`session2_q4b_explain.txt`](session2_q4b_explain.txt), [`session2_q5a_explain.txt`](session2_q5a_explain.txt), [`session2_q5b_explain.txt`](session2_q5b_explain.txt), and [`session2_q6_explain.txt`](session2_q6_explain.txt) | `EXPLAIN (ANALYZE, BUFFERS)` evidence for each business-question answer. |
| 2.10 Governed metric | [`04_metric_net_sales.sql`](../sql/03_marts/04_metric_net_sales.sql) | The single definition is `mart.v_net_sales.net_sales`; analytics and dashboard queries reference it. |
| 2.11 Dashboard | [`dashboard_spec.json`](../dashboard/dashboard_spec.json) and [`session2_dashboard_campus_store_sales_overview.png`](session2_dashboard_campus_store_sales_overview.png) | Four charts and two KPIs, including branch/term sales and a monthly trend. The branch/term card reads the refreshed summary view. |
| 2.12 Performance tuning | [`session2_plan_before.txt`](session2_plan_before.txt) and [`session2_plan_after.txt`](session2_plan_after.txt) | The fact-backed ROLLUP plan used 173 shared-buffer hits and took 10.285 ms; the summary-backed plan used 1 shared-buffer hit and took 0.045 ms in this run. |

Q4b fills missing canteen/date combinations with zero before applying its seven-calendar-day moving window. The dashboard screenshot is the repository's existing capture; the local Metabase URL was unavailable during this run, so the updated native dashboard still needs a live refresh/reconstruction before final presentation.
