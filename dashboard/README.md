# Campus Store Sales Overview

## Deliverables

- `dashboard_spec.json` is the portable reconstruction specification: dashboard layout, card queries, and visualization settings.
- `../evidence/session2_dashboard_campus_store_sales_overview.png` is the full-width dashboard screenshot for evidence item 2.11.

The dashboard is saved in the local Metabase instance at [http://localhost:3000/dashboard/2-campus-store-sales-overview](http://localhost:3000/dashboard/2-campus-store-sales-overview). That URL depends on the local Metabase instance and is not a public link. The JSON file is a project specification, not a native Metabase import archive.

## Dashboard contents

The dashboard contains four analytical charts and two KPI cards:

1. Net Sales by Branch and Term (from `mart.mv_net_sales_branch_term`)
2. Monthly Net Sales by Branch
3. Canteen Avg Daily Sales - Exam vs Regular
4. Student Spend per Buyer by College
5. KPI - Total Net Sales
6. KPI - Fact Lines

All sales amounts use the governed `mart.v_net_sales.net_sales` metric. The branch-and-term chart reads the refreshed `mart.mv_net_sales_branch_term` summary, which is built from that metric; the monthly trend reads the governed view because the summary has no date grain. The dashboard's total is ₱1,541,459.50 across 9,359 fact lines. Queries and chart settings are recorded in `dashboard_spec.json`.

## Reconstructing in Metabase

1. Load the warehouse SQL, refresh `mart.mv_net_sales_branch_term`, and connect Metabase to the `campus_store` PostgreSQL database.
2. Create one Metabase question per card using the SQL in `dashboard_spec.json`. The fact-lines KPI can use its included count query or the `fact_lines` result from the total-sales KPI query.
3. Create a dashboard named **Campus Store Sales Overview**, set it to full width, and add the six questions in the listed order.
4. Apply each card's visualization settings and layout from the specification.

Do not put database usernames or passwords in this repository. The Metabase database connection is configured locally.
