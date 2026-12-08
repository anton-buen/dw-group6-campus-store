-- SESSION 2, task 6: Analytical SQL                            Lead: Query Analyst
-- Answer the business questions in docs/01_business_questions.md.
-- Use ROLLUP or CUBE where a question asks for subtotals, and window functions where it asks
-- for a rank, a running total, a moving average or a change from the previous period.
-- Read net sales from your one governed metric (sql/03_marts/04_metric_net_sales.sql).
-- For every ROLLUP / CUBE answer, add a check that the subtotals add up to the grand total.
--
-- Performance Tuner: EXPLAIN (ANALYZE, BUFFERS) for one of these queries, before and after
-- one index or summary table. Say what changed in the plan.
\set ON_ERROR_STOP on

CREATE OR REPLACE FUNCTION pg_temp.assert_net_sales_reconciliation(
    p_question text,
    p_query_total numeric,
    p_metric_total numeric,
    p_subtotals numeric[] DEFAULT ARRAY[]::numeric[]
)
RETURNS text
LANGUAGE plpgsql
AS $$
DECLARE
    baseline_total numeric;
    subtotal numeric;
BEGIN
    SELECT SUM(net_sales)
    INTO baseline_total
    FROM mart.v_net_sales;

    IF baseline_total IS DISTINCT FROM 1541459.50::numeric THEN
        RAISE EXCEPTION '%: governed net-sales total should be 1541459.50, got %',
            p_question, baseline_total;
    END IF;

    IF p_query_total IS DISTINCT FROM p_metric_total THEN
        RAISE EXCEPTION '%: query total % does not match metric total %',
            p_question, p_query_total, p_metric_total;
    END IF;

    FOREACH subtotal IN ARRAY COALESCE(p_subtotals, ARRAY[]::numeric[])
    LOOP
        IF subtotal IS DISTINCT FROM p_query_total THEN
            RAISE EXCEPTION '%: subtotal % does not match grand total %',
                p_question, subtotal, p_query_total;
        END IF;
    END LOOP;

    RETURN format(
        'PASS: %s reconciles at %s; governed baseline is %s',
        p_question, p_query_total, baseline_total
    );
END;
$$;

-- Q1: Net sales per branch type, branch, and term (ROLLUP + subtotal check)
\o 'evidence\\session2_q1_explain.txt'
\echo 'Q1: Net sales per branch type, branch, and term (ROLLUP)'
EXPLAIN (ANALYZE, BUFFERS)
SELECT
    b.branch_type,
    b.branch_name,
    t.term_code,
    SUM(v.net_sales) AS net_sales
FROM mart.v_net_sales v
JOIN mart.dim_branch b ON v.branch_key = b.branch_key
JOIN shared.dim_term t ON v.term_key = t.term_key
GROUP BY ROLLUP (b.branch_type, b.branch_name, t.term_code);
\o

SELECT
    CASE WHEN GROUPING(b.branch_type) = 1 THEN 'ALL BRANCH TYPES' ELSE b.branch_type END AS branch_type,
    CASE WHEN GROUPING(b.branch_name) = 1 THEN 'ALL BRANCHES'     ELSE b.branch_name END AS branch_name,
    CASE WHEN GROUPING(t.term_code)   = 1 THEN 'ALL TERMS'        ELSE t.term_code   END AS term_code,
    SUM(v.net_sales) AS net_sales
FROM mart.v_net_sales v
JOIN mart.dim_branch b ON v.branch_key = b.branch_key
JOIN shared.dim_term t ON v.term_key   = t.term_key
GROUP BY ROLLUP (b.branch_type, b.branch_name, t.term_code)
ORDER BY
    GROUPING(b.branch_type), b.branch_type,
    GROUPING(b.branch_name), b.branch_name,
    GROUPING(t.term_code),   t.term_code;

-- Q1 Subtotal Check: verify each ROLLUP level sums to the exact grand total
WITH q1 AS (
    SELECT
        GROUPING(b.branch_type) AS g_type,
        GROUPING(b.branch_name) AS g_branch,
        GROUPING(t.term_code)   AS g_term,
        SUM(v.net_sales)        AS net_sales
    FROM mart.v_net_sales v
    JOIN mart.dim_branch b ON v.branch_key = b.branch_key
    JOIN shared.dim_term t ON v.term_key   = t.term_key
    GROUP BY ROLLUP (b.branch_type, b.branch_name, t.term_code)
),
totals AS (
    SELECT
        SUM(net_sales) FILTER (WHERE g_type = 0 AND g_branch = 0 AND g_term = 0) AS detail_sum,
        SUM(net_sales) FILTER (WHERE g_type = 0 AND g_branch = 0 AND g_term = 1) AS branch_subtotal_sum,
        SUM(net_sales) FILTER (WHERE g_type = 0 AND g_branch = 1 AND g_term = 1) AS branch_type_subtotal_sum,
        SUM(net_sales) FILTER (WHERE g_type = 1 AND g_branch = 1 AND g_term = 1) AS grand_total
    FROM q1
),
metric AS (
    SELECT SUM(net_sales) AS metric_total
    FROM mart.v_net_sales
)
SELECT
    detail_sum,
    branch_subtotal_sum,
    branch_type_subtotal_sum,
    grand_total,
    metric_total,
    pg_temp.assert_net_sales_reconciliation(
        'Q1 ROLLUP',
        grand_total,
        metric_total,
        ARRAY[detail_sum, branch_subtotal_sum, branch_type_subtotal_sum]
    ) AS reconciliation
FROM totals
CROSS JOIN metric;

-- Q2: Net sales by product category and customer type (CUBE + subtotal check)
\o 'evidence\\session2_q2_explain.txt'
\echo 'Q2: Net sales by product category and customer type (CUBE)'
EXPLAIN (ANALYZE, BUFFERS)
SELECT
    p.category,
    c.customer_type,
    SUM(v.net_sales) AS net_sales
FROM mart.v_net_sales v
JOIN mart.dim_product p ON v.product_key = p.product_key
JOIN mart.dim_customer c ON v.customer_key = c.customer_key
GROUP BY CUBE (p.category, c.customer_type);
\o

SELECT
    CASE WHEN GROUPING(p.category)      = 1 THEN 'ALL CATEGORIES'     ELSE p.category      END AS product_category,
    CASE WHEN GROUPING(c.customer_type) = 1 THEN 'ALL CUSTOMER TYPES' ELSE c.customer_type END AS customer_type,
    SUM(v.net_sales) AS net_sales
FROM mart.v_net_sales v
JOIN mart.dim_product p  ON v.product_key  = p.product_key
JOIN mart.dim_customer c ON v.customer_key = c.customer_key
GROUP BY CUBE (p.category, c.customer_type)
ORDER BY
    GROUPING(p.category),      p.category,
    GROUPING(c.customer_type), c.customer_type;

-- Q2 Subtotal Check: verify category subtotals and customer_type subtotals match grand total
WITH q2 AS (
    SELECT
        GROUPING(p.category)      AS g_cat,
        GROUPING(c.customer_type) AS g_cust,
        SUM(v.net_sales)          AS net_sales
    FROM mart.v_net_sales v
    JOIN mart.dim_product p  ON v.product_key  = p.product_key
    JOIN mart.dim_customer c ON v.customer_key = c.customer_key
    GROUP BY CUBE (p.category, c.customer_type)
),
totals AS (
    SELECT
        SUM(net_sales) FILTER (WHERE g_cat = 0 AND g_cust = 0) AS detail_sum,
        SUM(net_sales) FILTER (WHERE g_cat = 0 AND g_cust = 1) AS category_subtotal_sum,
        SUM(net_sales) FILTER (WHERE g_cat = 1 AND g_cust = 0) AS customer_type_subtotal_sum,
        SUM(net_sales) FILTER (WHERE g_cat = 1 AND g_cust = 1) AS grand_total
    FROM q2
),
metric AS (
    SELECT SUM(net_sales) AS metric_total
    FROM mart.v_net_sales
)
SELECT
    detail_sum,
    category_subtotal_sum,
    customer_type_subtotal_sum,
    grand_total,
    metric_total,
    pg_temp.assert_net_sales_reconciliation(
        'Q2 CUBE',
        grand_total,
        metric_total,
        ARRAY[detail_sum, category_subtotal_sum, customer_type_subtotal_sum]
    ) AS reconciliation
FROM totals
CROSS JOIN metric;

-- Q3: Top 5 products of each branch in each term, by net sales
\o 'evidence\\session2_q3_explain.txt'
\echo 'Q3: Top 5 products of each branch in each term by net sales'
EXPLAIN (ANALYZE, BUFFERS)
WITH ranked AS (
    SELECT
        b.branch_name,
        t.term_code,
        p.product_code,
        p.product_name,
        SUM(v.net_sales) AS net_sales,
        RANK() OVER (
            PARTITION BY b.branch_name, t.term_code
            ORDER BY SUM(v.net_sales) DESC
        ) AS sales_rank
    FROM mart.v_net_sales v
    JOIN mart.dim_branch b  ON v.branch_key  = b.branch_key
    JOIN shared.dim_term t  ON v.term_key    = t.term_key
    JOIN mart.dim_product p ON v.product_key = p.product_key
    GROUP BY b.branch_name, t.term_code, p.product_code, p.product_name
)
SELECT branch_name, term_code, sales_rank, product_code, product_name, net_sales
FROM ranked
WHERE sales_rank <= 5
ORDER BY branch_name, term_code, sales_rank;
\o

WITH ranked AS (
    SELECT
        b.branch_name,
        t.term_code,
        p.product_code,
        p.product_name,
        SUM(v.net_sales) AS net_sales,
        RANK() OVER (
            PARTITION BY b.branch_name, t.term_code
            ORDER BY SUM(v.net_sales) DESC
        ) AS sales_rank
    FROM mart.v_net_sales v
    JOIN mart.dim_branch b  ON v.branch_key  = b.branch_key
    JOIN shared.dim_term t  ON v.term_key    = t.term_key
    JOIN mart.dim_product p ON v.product_key = p.product_key
    GROUP BY b.branch_name, t.term_code, p.product_code, p.product_name
)
SELECT branch_name, term_code, sales_rank, product_code, product_name, net_sales
FROM ranked
WHERE sales_rank <= 5
ORDER BY branch_name, term_code, sales_rank;

WITH q3_totals AS (
    SELECT
        b.branch_name,
        t.term_code,
        p.product_code,
        p.product_name,
        SUM(v.net_sales) AS net_sales
    FROM mart.v_net_sales v
    JOIN mart.dim_branch b  ON v.branch_key  = b.branch_key
    JOIN shared.dim_term t  ON v.term_key    = t.term_key
    JOIN mart.dim_product p ON v.product_key = p.product_key
    GROUP BY b.branch_name, t.term_code, p.product_code, p.product_name
),
metric AS (
    SELECT SUM(v.net_sales) AS metric_total
    FROM mart.v_net_sales v
    JOIN mart.dim_branch b  ON v.branch_key  = b.branch_key
    JOIN shared.dim_term t  ON v.term_key    = t.term_key
    JOIN mart.dim_product p ON v.product_key = p.product_key
)
SELECT
    SUM(q3_totals.net_sales) AS grouped_total,
    metric.metric_total,
    pg_temp.assert_net_sales_reconciliation(
        'Q3 product ranking input',
        SUM(q3_totals.net_sales),
        metric.metric_total
    ) AS reconciliation
FROM q3_totals
CROSS JOIN metric
GROUP BY metric.metric_total;

-- Q4a: Monthly net sales per branch, MoM change (LAG), and term running total
\o 'evidence\\session2_q4a_explain.txt'
\echo 'Q4a: Monthly sales, month-over-month change, and term running total'
EXPLAIN (ANALYZE, BUFFERS)
WITH monthly AS (
    SELECT
        b.branch_name,
        t.term_code,
        d.year_month,
        SUM(v.net_sales) AS monthly_net_sales
    FROM mart.v_net_sales v
    JOIN mart.dim_branch b ON v.branch_key = b.branch_key
    JOIN shared.dim_date d ON v.date_key = d.date_key
    JOIN shared.dim_term t ON v.term_key = t.term_key
    GROUP BY b.branch_name, t.term_code, d.year_month
)
SELECT
    branch_name,
    term_code,
    year_month,
    monthly_net_sales,
    monthly_net_sales - LAG(monthly_net_sales) OVER (
        PARTITION BY branch_name ORDER BY year_month
    ) AS mom_change,
    SUM(monthly_net_sales) OVER (
        PARTITION BY branch_name, term_code
        ORDER BY year_month
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS term_running_total
FROM monthly
ORDER BY branch_name, year_month;
\o

WITH monthly AS (
    SELECT
        b.branch_name,
        t.term_code,
        d.year_month,
        SUM(v.net_sales) AS monthly_net_sales
    FROM mart.v_net_sales v
    JOIN mart.dim_branch b ON v.branch_key = b.branch_key
    JOIN shared.dim_date d ON v.date_key   = d.date_key
    JOIN shared.dim_term t ON v.term_key   = t.term_key
    GROUP BY b.branch_name, t.term_code, d.year_month
)
SELECT
    branch_name,
    term_code,
    year_month,
    monthly_net_sales,
    monthly_net_sales - LAG(monthly_net_sales) OVER (
        PARTITION BY branch_name ORDER BY year_month
    ) AS mom_change,
    SUM(monthly_net_sales) OVER (
        PARTITION BY branch_name, term_code
        ORDER BY year_month
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS term_running_total
FROM monthly
ORDER BY branch_name, year_month;

WITH monthly AS (
    SELECT
        b.branch_name,
        t.term_code,
        d.year_month,
        SUM(v.net_sales) AS monthly_net_sales
    FROM mart.v_net_sales v
    JOIN mart.dim_branch b ON v.branch_key = b.branch_key
    JOIN shared.dim_date d ON v.date_key = d.date_key
    JOIN shared.dim_term t ON v.term_key = t.term_key
    GROUP BY b.branch_name, t.term_code, d.year_month
),
metric AS (
    SELECT SUM(v.net_sales) AS metric_total
    FROM mart.v_net_sales v
    JOIN mart.dim_branch b ON v.branch_key = b.branch_key
    JOIN shared.dim_date d ON v.date_key = d.date_key
    JOIN shared.dim_term t ON v.term_key = t.term_key
)
SELECT
    SUM(monthly.monthly_net_sales) AS grouped_total,
    metric.metric_total,
    pg_temp.assert_net_sales_reconciliation(
        'Q4a monthly branch totals',
        SUM(monthly.monthly_net_sales),
        metric.metric_total
    ) AS reconciliation
FROM monthly
CROSS JOIN metric
GROUP BY metric.metric_total;

-- Q4b: Canteens 7-day moving average of daily net sales (latest 14 days shown)
\o 'evidence\\session2_q4b_explain.txt'
\echo 'Q4b: Canteen daily net sales and 7-day moving average'
EXPLAIN (ANALYZE, BUFFERS)
WITH canteens AS (
    SELECT branch_key, branch_name
    FROM mart.dim_branch
    WHERE branch_type = 'CANTEEN'
),
date_bounds AS (
    SELECT MIN(d.full_date) AS first_sale_date, MAX(d.full_date) AS last_sale_date
    FROM mart.v_net_sales v
    JOIN shared.dim_date d ON v.date_key = d.date_key
),
daily_canteen AS (
    SELECT
        b.branch_name,
        d.full_date,
        COALESCE(SUM(v.net_sales), 0) AS daily_net_sales
    FROM canteens b
    CROSS JOIN date_bounds bounds
    JOIN shared.dim_date d
        ON d.full_date BETWEEN bounds.first_sale_date AND bounds.last_sale_date
    LEFT JOIN mart.v_net_sales v
        ON v.branch_key = b.branch_key
       AND v.date_key = d.date_key
    GROUP BY b.branch_name, d.full_date
),
moving AS (
    SELECT
        branch_name,
        full_date,
        daily_net_sales,
        ROUND(AVG(daily_net_sales) OVER (
            PARTITION BY branch_name
            ORDER BY full_date
            ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
        ), 2) AS moving_avg_7d,
        ROW_NUMBER() OVER (PARTITION BY branch_name ORDER BY full_date DESC) AS rn_recent
    FROM daily_canteen
)
SELECT branch_name, full_date, daily_net_sales, moving_avg_7d
FROM moving
WHERE rn_recent <= 7
ORDER BY branch_name, full_date;
\o

WITH canteens AS (
    SELECT branch_key, branch_name
    FROM mart.dim_branch
    WHERE branch_type = 'CANTEEN'
),
date_bounds AS (
    SELECT MIN(d.full_date) AS first_sale_date, MAX(d.full_date) AS last_sale_date
    FROM mart.v_net_sales v
    JOIN shared.dim_date d ON v.date_key = d.date_key
),
daily_canteen AS (
    SELECT
        b.branch_name,
        d.full_date,
        COALESCE(SUM(v.net_sales), 0) AS daily_net_sales
    FROM canteens b
    CROSS JOIN date_bounds bounds
    JOIN shared.dim_date d
        ON d.full_date BETWEEN bounds.first_sale_date AND bounds.last_sale_date
    LEFT JOIN mart.v_net_sales v
        ON v.branch_key = b.branch_key
       AND v.date_key = d.date_key
    GROUP BY b.branch_name, d.full_date
),
moving AS (
    SELECT
        branch_name,
        full_date,
        daily_net_sales,
        ROUND(AVG(daily_net_sales) OVER (
            PARTITION BY branch_name
            ORDER BY full_date
            ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
        ), 2) AS moving_avg_7d,
        ROW_NUMBER() OVER (PARTITION BY branch_name ORDER BY full_date DESC) AS rn_recent
    FROM daily_canteen
)
SELECT branch_name, full_date, daily_net_sales, moving_avg_7d
FROM moving
WHERE rn_recent <= 7
ORDER BY branch_name, full_date;

WITH canteens AS (
    SELECT branch_key, branch_name
    FROM mart.dim_branch
    WHERE branch_type = 'CANTEEN'
),
date_bounds AS (
    SELECT MIN(d.full_date) AS first_sale_date, MAX(d.full_date) AS last_sale_date
    FROM mart.v_net_sales v
    JOIN shared.dim_date d ON v.date_key = d.date_key
),
daily_canteen AS (
    SELECT
        b.branch_name,
        d.full_date,
        COALESCE(SUM(v.net_sales), 0) AS daily_net_sales
    FROM canteens b
    CROSS JOIN date_bounds bounds
    JOIN shared.dim_date d
        ON d.full_date BETWEEN bounds.first_sale_date AND bounds.last_sale_date
    LEFT JOIN mart.v_net_sales v
        ON v.branch_key = b.branch_key
       AND v.date_key = d.date_key
    GROUP BY b.branch_name, d.full_date
),
metric AS (
    SELECT SUM(v.net_sales) AS metric_total
    FROM mart.v_net_sales v
    JOIN mart.dim_branch b ON v.branch_key = b.branch_key
    JOIN shared.dim_date d ON v.date_key = d.date_key
    WHERE b.branch_type = 'CANTEEN'
)
SELECT
    SUM(daily_canteen.daily_net_sales) AS grouped_total,
    metric.metric_total,
    pg_temp.assert_net_sales_reconciliation(
        'Q4b canteen daily totals',
        SUM(daily_canteen.daily_net_sales),
        metric.metric_total
    ) AS reconciliation
FROM daily_canteen
CROSS JOIN metric
GROUP BY metric.metric_total;

-- Q5a: Canteen average daily net sales — exam weeks vs other weeks
\o 'evidence\\session2_q5a_explain.txt'
\echo 'Q5a: Canteen average daily net sales in exam and regular weeks'
EXPLAIN (ANALYZE, BUFFERS)
WITH daily_canteen AS (
    SELECT
        d.full_date,
        d.is_exam_week,
        SUM(v.net_sales) AS daily_net_sales
    FROM mart.v_net_sales v
    JOIN mart.dim_branch b ON v.branch_key = b.branch_key
    JOIN shared.dim_date d ON v.date_key = d.date_key
    WHERE b.branch_type = 'CANTEEN'
    GROUP BY d.full_date, d.is_exam_week
)
SELECT
    CASE WHEN is_exam_week THEN 'Exam Week' ELSE 'Regular Week' END AS week_type,
    COUNT(*) AS active_days,
    ROUND(AVG(daily_net_sales), 2) AS avg_daily_net_sales,
    SUM(daily_net_sales) AS total_net_sales
FROM daily_canteen
GROUP BY is_exam_week
ORDER BY is_exam_week DESC;
\o

WITH daily_canteen AS (
    SELECT
        d.full_date,
        d.is_exam_week,
        SUM(v.net_sales) AS daily_net_sales
    FROM mart.v_net_sales v
    JOIN mart.dim_branch b ON v.branch_key = b.branch_key
    JOIN shared.dim_date d ON v.date_key   = d.date_key
    WHERE b.branch_type = 'CANTEEN'
    GROUP BY d.full_date, d.is_exam_week
)
SELECT
    CASE WHEN is_exam_week THEN 'Exam Week' ELSE 'Regular Week' END AS week_type,
    COUNT(*)                      AS active_days,
    ROUND(AVG(daily_net_sales), 2) AS avg_daily_net_sales,
    SUM(daily_net_sales)          AS total_net_sales
FROM daily_canteen
GROUP BY is_exam_week
ORDER BY is_exam_week DESC;

WITH daily_canteen AS (
    SELECT
        d.full_date,
        d.is_exam_week,
        SUM(v.net_sales) AS daily_net_sales
    FROM mart.v_net_sales v
    JOIN mart.dim_branch b ON v.branch_key = b.branch_key
    JOIN shared.dim_date d ON v.date_key = d.date_key
    WHERE b.branch_type = 'CANTEEN'
    GROUP BY d.full_date, d.is_exam_week
),
metric AS (
    SELECT SUM(v.net_sales) AS metric_total
    FROM mart.v_net_sales v
    JOIN mart.dim_branch b ON v.branch_key = b.branch_key
    JOIN shared.dim_date d ON v.date_key = d.date_key
    WHERE b.branch_type = 'CANTEEN'
)
SELECT
    SUM(daily_canteen.daily_net_sales) AS grouped_total,
    metric.metric_total,
    pg_temp.assert_net_sales_reconciliation(
        'Q5a canteen exam-week comparison',
        SUM(daily_canteen.daily_net_sales),
        metric.metric_total
    ) AS reconciliation
FROM daily_canteen
CROSS JOIN metric
GROUP BY metric.metric_total;

-- Q5b: Student spend per buyer by college (joined via shared dimensions)
\o 'evidence\\session2_q5b_explain.txt'
\echo 'Q5b: Student spend per buyer by college'
EXPLAIN (ANALYZE, BUFFERS)
SELECT
    col.college_code,
    col.college_name,
    COUNT(DISTINCT c.customer_key) AS student_buyers,
    SUM(v.net_sales) AS total_net_sales,
    ROUND(SUM(v.net_sales) / NULLIF(COUNT(DISTINCT c.customer_key), 0), 2) AS spend_per_buyer
FROM mart.v_net_sales v
JOIN mart.dim_customer c ON v.customer_key = c.customer_key
JOIN shared.dim_student s ON c.student_id = s.student_id AND s.is_current = true
JOIN shared.dim_program pr ON s.program_key = pr.program_key
JOIN shared.dim_college col ON pr.college_key = col.college_key
WHERE c.customer_type = 'STUDENT'
GROUP BY col.college_code, col.college_name
ORDER BY spend_per_buyer DESC;
\o

SELECT
    col.college_code,
    col.college_name,
    COUNT(DISTINCT c.customer_key)                                        AS student_buyers,
    SUM(v.net_sales)                                                      AS total_net_sales,
    ROUND(SUM(v.net_sales) / NULLIF(COUNT(DISTINCT c.customer_key), 0), 2) AS spend_per_buyer
FROM mart.v_net_sales v
JOIN mart.dim_customer c   ON v.customer_key = c.customer_key
JOIN shared.dim_student s  ON c.student_id   = s.student_id AND s.is_current = true
JOIN shared.dim_program pr ON s.program_key  = pr.program_key
JOIN shared.dim_college col ON pr.college_key = col.college_key
WHERE c.customer_type = 'STUDENT'
GROUP BY col.college_code, col.college_name
ORDER BY spend_per_buyer DESC;

WITH college_sales AS (
    SELECT
        col.college_code,
        col.college_name,
        SUM(v.net_sales) AS total_net_sales
    FROM mart.v_net_sales v
    JOIN mart.dim_customer c ON v.customer_key = c.customer_key
    JOIN shared.dim_student s ON c.student_id = s.student_id AND s.is_current = true
    JOIN shared.dim_program pr ON s.program_key = pr.program_key
    JOIN shared.dim_college col ON pr.college_key = col.college_key
    WHERE c.customer_type = 'STUDENT'
    GROUP BY col.college_code, col.college_name
),
metric AS (
    SELECT SUM(v.net_sales) AS metric_total
    FROM mart.v_net_sales v
    JOIN mart.dim_customer c ON v.customer_key = c.customer_key
    JOIN shared.dim_student s ON c.student_id = s.student_id AND s.is_current = true
    JOIN shared.dim_program pr ON s.program_key = pr.program_key
    JOIN shared.dim_college col ON pr.college_key = col.college_key
    WHERE c.customer_type = 'STUDENT'
)
SELECT
    SUM(college_sales.total_net_sales) AS grouped_total,
    metric.metric_total,
    pg_temp.assert_net_sales_reconciliation(
        'Q5b student spend by college',
        SUM(college_sales.total_net_sales),
        metric.metric_total
    ) AS reconciliation
FROM college_sales
CROSS JOIN metric
GROUP BY metric.metric_total;

-- Q6: Price-changed products — units sold & net sales at old vs new price
\o 'evidence\\session2_q6_explain.txt'
\echo 'Q6: Units and net sales for products with a price change'
EXPLAIN (ANALYZE, BUFFERS)
WITH changed_products AS (
    SELECT product_code
    FROM mart.dim_product
    GROUP BY product_code
    HAVING COUNT(*) > 1
)
SELECT
    p.product_code,
    p.product_name,
    CASE WHEN p.is_current THEN 'NEW_PRICE' ELSE 'OLD_PRICE' END AS price_period,
    p.unit_price AS dim_unit_price,
    p.valid_from,
    p.valid_to,
    SUM(v.net_units) AS units_sold,
    SUM(v.net_sales) AS net_sales
FROM mart.v_net_sales v
JOIN mart.dim_product p ON v.product_key = p.product_key
JOIN changed_products cp ON p.product_code = cp.product_code
GROUP BY p.product_code, p.product_name, p.is_current, p.unit_price, p.valid_from, p.valid_to
ORDER BY p.product_code, p.valid_from;
\o

WITH changed_products AS (
    SELECT product_code
    FROM mart.dim_product
    GROUP BY product_code
    HAVING COUNT(*) > 1
)
SELECT
    p.product_code,
    p.product_name,
    CASE WHEN p.is_current THEN 'NEW_PRICE' ELSE 'OLD_PRICE' END AS price_period,
    p.unit_price     AS dim_unit_price,
    p.valid_from,
    p.valid_to,
    SUM(v.net_units) AS units_sold,
    SUM(v.net_sales) AS net_sales
FROM mart.v_net_sales v
JOIN mart.dim_product p      ON v.product_key  = p.product_key
JOIN changed_products cp     ON p.product_code = cp.product_code
GROUP BY p.product_code, p.product_name, p.is_current, p.unit_price, p.valid_from, p.valid_to
ORDER BY p.product_code, p.valid_from;

WITH changed_products AS (
    SELECT product_code
    FROM mart.dim_product
    GROUP BY product_code
    HAVING COUNT(*) > 1
),
changed_product_sales AS (
    SELECT SUM(v.net_sales) AS grouped_total
    FROM mart.v_net_sales v
    JOIN mart.dim_product p ON v.product_key = p.product_key
    JOIN changed_products cp ON p.product_code = cp.product_code
),
metric AS (
    SELECT SUM(v.net_sales) AS metric_total
    FROM mart.v_net_sales v
    JOIN mart.dim_product p ON v.product_key = p.product_key
    JOIN changed_products cp ON p.product_code = cp.product_code
)
SELECT
    changed_product_sales.grouped_total,
    metric.metric_total,
    pg_temp.assert_net_sales_reconciliation(
        'Q6 changed-product price periods',
        changed_product_sales.grouped_total,
        metric.metric_total
    ) AS reconciliation
FROM changed_product_sales
CROSS JOIN metric;

-- EVIDENCE 2.12: Query Plan Optimization via Materialized Summary Table
\o 'evidence\\session2_plan_before.txt'
\echo 'Q1 baseline plan: fact-backed governed metric'
EXPLAIN (ANALYZE, BUFFERS)
SELECT b.branch_type, b.branch_name, t.term_code, SUM(v.net_sales) AS net_sales
FROM mart.v_net_sales v
JOIN mart.dim_branch b ON v.branch_key = b.branch_key
JOIN shared.dim_term t ON v.term_key   = t.term_key
GROUP BY ROLLUP (b.branch_type, b.branch_name, t.term_code);
\o

CREATE MATERIALIZED VIEW IF NOT EXISTS mart.mv_net_sales_branch_term AS
SELECT
    b.branch_type,
    b.branch_name,
    t.term_code,
    SUM(v.net_sales) AS net_sales
FROM mart.v_net_sales v
JOIN mart.dim_branch b ON v.branch_key = b.branch_key
JOIN shared.dim_term t ON v.term_key   = t.term_key
GROUP BY b.branch_type, b.branch_name, t.term_code;

REFRESH MATERIALIZED VIEW mart.mv_net_sales_branch_term;
ANALYZE mart.mv_net_sales_branch_term;

\o 'evidence\\session2_plan_after.txt'
\echo 'Q1 optimized plan: refreshed branch-term summary'
EXPLAIN (ANALYZE, BUFFERS)
SELECT branch_type, branch_name, term_code, SUM(net_sales) AS net_sales
FROM mart.mv_net_sales_branch_term
GROUP BY ROLLUP (branch_type, branch_name, term_code);
\o
