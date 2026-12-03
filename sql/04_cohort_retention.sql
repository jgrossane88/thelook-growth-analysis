/* ------------------------------------------------------------
   Query 1: Retention by first-purchase cohort year
   Why:     Tests whether rising returning revenue reflects
            real loyalty gains or just a larger customer base.
   Method:  1) first_orders: each customer's cohort month
            2) customer_months: one row per customer per active
               month, with months since first purchase
            3) cohort_counts: customers returning in months 1-3,
               by cohort year (cohorts through Jul 2026 only, so
               every cohort has 3 months of history)
   Finding: Loyalty is genuinely improving. Month-1 retention
            was flat at ~3% (2019-2023), then rose to 3.9% (2024),
            4.3% (2025), 6.3% (2026). Month-3 retention rose from
            1.4% (2023) to 4.2% (2026). But ~94% of customers
            still don't return in month 1: retention is the
            biggest growth opportunity.
   ------------------------------------------------------------ */
WITH first_orders AS (
  SELECT
    user_id,
    DATE_TRUNC(DATE(MIN(created_at)), MONTH) AS first_order_month
  FROM `bigquery-public-data.thelook_ecommerce.order_items`
  WHERE status IN ('Shipped', 'Complete', 'Processing')
    AND created_at < '2026-11-01'
  GROUP BY user_id
),
customer_months AS (
  SELECT DISTINCT
    oi.user_id,
    f.first_order_month                     AS cohort_month,
    DATE_TRUNC(DATE(oi.created_at), MONTH)  AS order_month,
    DATE_DIFF(DATE_TRUNC(DATE(oi.created_at),MONTH), f.first_order_month , MONTH)            AS months_since_first
  FROM `bigquery-public-data.thelook_ecommerce.order_items` oi
  JOIN first_orders f
    ON oi.user_id = f.user_id
  WHERE oi.status IN ('Shipped', 'Complete', 'Processing')
    AND oi.created_at < '2026-11-01'
)
,
cohort_counts AS (
  SELECT
    EXTRACT(YEAR FROM cohort_month)                          AS cohort_year,
    SUM(CASE WHEN months_since_first = 0 THEN 1 ELSE 0 END)  AS customers,
    SUM(CASE WHEN months_since_first = 1 THEN 1 ELSE 0 END)  AS back_m1,
    SUM(CASE WHEN months_since_first = 2 THEN 1 ELSE 0 END)  AS back_m2,
    SUM(CASE WHEN months_since_first = 3 THEN 1 ELSE 0 END)  AS back_m3
  FROM customer_months
  WHERE cohort_month <= '2026-07-01'
  GROUP BY cohort_year
)
SELECT
  cohort_year,
  customers,
  ROUND(SAFE_DIVIDE(back_m1, customers) * 100, 1) AS m1_retention_pct,
  ROUND(SAFE_DIVIDE(back_m2, customers) * 100, 1) AS m2_retention_pct,
  ROUND(SAFE_DIVIDE(back_m3, customers) * 100, 1) AS m3_retention_pct
FROM cohort_counts
ORDER BY cohort_year;
