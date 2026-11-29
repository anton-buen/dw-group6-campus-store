# Lineage: From Source Files to the Dashboard

## End-to-End Pipeline Diagram

```mermaid
flowchart LR
    subgraph SRC_FILES["Source Extracts (source/)"]
        F1["01_campus_store_source.sql<br/>Initial sales, products, branches,<br/>customers and enrollment extracts"]
        F2["02_source_changes_to_may07.sql<br/>Sales changes through May 07"]
        F3["03_change_log_may08_to_14.sql<br/>Sales change-log events"]
        F4["04_price_change_may15.sql<br/>Product price changes and sales"]
        F5["05_late_sales_and_new_column_may19.sql<br/>Late sales and order_channel"]
        F6["06_reextract_2026-03-17.sql<br/>March 17 sales re-extract"]
    end

    subgraph SRC["1. Raw Source (src.*)"]
        S1["src.sales, src.products,<br/>src.branches, src.customers,<br/>src.academic_calendar"]
        S2["src.enroll_students,<br/>src.enroll_courses,<br/>src.enroll_enrollments"]
        S3["src.sales_change_log"]
        S4["src.sales_reextract_20260317"]
    end

    subgraph STG["2. Staging (stg.*)"]
        ST1["stg.stg_sales, stg.stg_products,<br/>stg.stg_branches, stg.stg_customers,<br/>stg.stg_academic_calendar,<br/>stg.stg_enroll_*"]
    end

    subgraph INT["3. Intermediate & Rejects (int.*, rej.*)"]
        I1["int.int_sales, int.int_products,<br/>int.int_branches, int.int_customers,<br/>int.int_enroll_*"]
        R1["rej.rej_sales<br/>int.int_sales_dedup_removed"]
    end

    subgraph MART["4. Dimensional Mart & Shared (mart.*, shared.*, audit.*)"]
        D1["shared.dim_date, shared.dim_term,<br/>shared.dim_college, shared.dim_program,<br/>shared.dim_student"]
        D2["mart.dim_branch, mart.dim_product (SCD2),<br/>mart.dim_customer"]
        FACT["mart.fct_sales<br/>(RLS: rls_fct_sales_branch_only)"]
        AUD["audit.watermarks,<br/>audit.etl_watermark,<br/>audit.deleted_sales_keys,<br/>audit.branch_manager_map,<br/>audit.dq_test_results,<br/>audit.alert"]
    end

    subgraph SEM["5. Governed Metric & Analytics"]
        V1["mart.v_net_sales<br/>(security_invoker = true)"]
        MV1["mart.mv_net_sales_branch_term<br/>(Branch and Term Summary MV)"]
        Q1["sql/06_analytics/business_questions.sql<br/>(Q1-Q6)"]
    end

    subgraph BI["6. Consumption"]
        DASH["Campus Store Dashboard<br/>(Store Manager & Branch Managers)"]
    end

    F1 --> S1
    F1 --> S2
    F2 --> S1
    F3 --> S3
    F4 --> S1
    F5 --> S1
    F6 --> S4

    S1 -- "01_stage_source.sql<br/>(1:1 copy + batch_id)" --> ST1
    S2 -- "01_stage_source.sql<br/>(1:1 copy + batch_id)" --> ST1

    ST1 -- "01_clean_sales.sql<br/>02_clean_dimensions.sql<br/>03_clean_enrollment.sql<br/>(dedupe, trim, parse dates/prices)" --> I1
    ST1 -- "01_clean_sales.sql<br/>(invalid math/quantity/date/FK)" --> R1

    ST1 -- "01_load_dimensions.sql<br/>(calendar dates and terms)" --> D1
    I1 -- "03_shared_dimensions.sql<br/>(conform 5 colleges,<br/>programs and students)" --> D1
    I1 -- "01_load_dimensions.sql<br/>(surrogate keys + -1 unknowns)" --> D2
    I1 -- "02_load_fct_sales.sql<br/>(point-in-time surrogate key lookup)" --> FACT

    S1 -- "01_watermark_load.sql<br/>03_scd2_product_price.sql<br/>04_late_data_and_new_column.sql<br/>(watermark CDC, SCD2, order_channel)" --> D2

    S1 -- "01_watermark_load.sql<br/>04_late_data_and_new_column.sql" --> FACT
    S3 -- "02_change_log_load.sql<br/>(I/U/D events + LSN)" --> FACT
    S4 -- "05_rerun_and_backfill.sql<br/>(2026-03-17 backfill)" --> FACT

    S3 -- "Change-log LSN and delete tombstones" --> AUD
    S4 -- "Backfill processing and reconciliation" --> AUD
    AUD -. "guards reruns, data quality and RLS" .-> FACT

    D1 --> FACT
    D2 --> FACT

    FACT -- "04_metric_net_sales.sql<br/>(SALE: +line_amount, REFUND: -line_amount)" --> V1
    V1 -- "Branch and term aggregation" --> MV1
    V1 --> Q1
    V1 -- "Governed Net Sales<br/>(RLS enforced)" --> DASH
    MV1 -- "Store-level KPI" --> DASH
```

## Column-Level Lineage Trace: `line_total` -> `line_amount` -> `net_sales`

| Stage               | Object.Column                                  | Script                                                                                                                                                            | Transformation Applied                                                                                                                                                                                                                                              |
| :------------------ | :--------------------------------------------- | :---------------------------------------------------------------------------------------------------------------------------------------------------------------- | :------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| **Source**          | `src.sales.line_total` (`text`)                | `source/01_campus_store_source.sql`, `source/02_source_changes_to_may07.sql`, `source/04_price_change_may15.sql`, `source/05_late_sales_and_new_column_may19.sql` | Raw POS string that may contain `PHP` prefixes, commas, spaces, or incorrect amounts. Related change-log and backfill amounts are stored in `src.sales_change_log.line_total` and `src.sales_reextract_20260317.line_total`.                                        |
| **Staging**         | `stg.stg_sales.line_total` (`text`)            | `sql/01_staging/01_stage_source.sql`                                                                                                                              | Exact 1:1 mirror of the source sales data with `batch_id` and `staged_at` metadata.                                                                                                                                                                                 |
| **Intermediate**    | `int.int_sales.line_amount` (`numeric(12,2)`)  | `sql/02_intermediate/01_clean_sales.sql`                                                                                                                          | Deduplicated on `(receipt_no, line_no)` by newest `updated_at`; PHP prefixes, commas, and spaces are removed before numeric conversion; validates `ROUND(quantity * unit_price - discount_amount, 2) = line_amount`; invalid records are routed to `rej.rej_sales`. |
| **Fact**            | `mart.fct_sales.line_amount` (`numeric(12,2)`) | `sql/03_marts/02_load_fct_sales.sql` and `sql/05_cdc/01_watermark_load.sql` through `05_rerun_and_backfill.sql`                                                   | Loaded using `(receipt_no, line_no)` as the natural key and SCD Type 2 point-in-time `product_key` lookup; deleted rows are recorded in `audit.deleted_sales_keys`; protected by `rls_fct_sales_branch_only`.                                                       |
| **Governed Metric** | `mart.v_net_sales.net_sales` (`numeric(12,2)`) | `sql/03_marts/04_metric_net_sales.sql`                                                                                                                            | `CASE WHEN txn_type = 'SALE' THEN line_amount WHEN txn_type = 'REFUND' THEN -line_amount ELSE 0 END`; uses `security_invoker = true`.                                                                                                                               |
| **Analytics & BI**  | `SUM(net_sales)`                               | `sql/06_analytics/business_questions.sql` and Dashboard                                                                                                           | Aggregated across `dim_branch`, `dim_term`, `dim_date`, `dim_product`, `dim_customer`, and `shared.dim_college`; the team's final warehouse evidence reports a grand total of PHP 1,541,459.50.                                                                     |

## Watermark and Audit Lineage

| Audit Object               | Purpose                                                                                       | Related Scripts                                                                                                 |
| :------------------------- | :-------------------------------------------------------------------------------------------- | :-------------------------------------------------------------------------------------------------------------- |
| `audit.watermarks`         | Stores the initial sales watermark and change-log LSN.                                        | `sql/01_staging/01_stage_source.sql`, `sql/05_cdc/02_change_log_load.sql`                                       |
| `audit.etl_watermark`      | Tracks the incremental fact-sales loading watermark.                                          | `sql/05_cdc/01_watermark_load.sql`                                                                              |
| `audit.deleted_sales_keys` | Records deleted receipt-line keys to prevent deleted sales from being restored during reruns. | `sql/05_cdc/01_watermark_load.sql`, `sql/05_cdc/02_change_log_load.sql`, `sql/05_cdc/05_rerun_and_backfill.sql` |
| `audit.dq_test_results`    | Stores data-quality test categories, results, failed-row counts, and execution timestamps.    | `sql/04_tests/01_data_quality_tests.sql`                                                                        |
| `audit.alert`              | Records freshness alerts for branches with stale sales data.                                  | `sql/04_tests/03_freshness_alert.sql`                                                                           |
| `audit.branch_manager_map` | Maps branch-manager roles to their assigned branches for row-level security.                  | `sql/07_security/01_row_level_security.sql`                                                                     |

## Data Steward Review and Sign-Off

| Review Area | Verification Status |
| :--- | :--- |
| Source-to-fact lineage | Documented |
| Column-level net sales lineage | Documented |
| CDC, backfill, and deletion handling | Documented |
| Audit and data-quality tracking | Documented |
| Governed net sales metric | Documented |
| Branch-level Row-Level Security | Verified through branch-manager login tests |

**Data Steward - Althea Kate Fian  
**Review Date:** November 29, 2026  
**Review Scope:** Lineage documentation, transformation traceability, audit references, and branch-level data access verification.

The Data Steward reviewed the documented pipeline, transformation trace, audit references, and branch-level access test results. The lineage documentation reflects the pipeline structure and the verification evidence available during the review.

## Data Steward Review and Sign-Off

**Role:** Data Steward - Althea Kate Fian

**Review Scope:** Source-to-mart lineage, data-quality and reject handling, audit and reconciliation records, governed net-sales metric, and branch-level row security.

**Review Summary:** The documented lineage represents the warehouse loading and transformation processes implemented in the project. Data-quality checks, reject handling, audit records, incremental loading, backfill, and the governed net-sales metric were reviewed against the implemented scripts and available execution evidence. Branch-level row security was also verified using direct logins for BKS-MAIN and CNT-CARP.

**Status:** Reviewed against the implemented pipeline and available execution evidence.

**Limitations:** This review covers the implemented warehouse pipeline and the available local execution evidence. It does not certify production deployment or continuous operational monitoring.

