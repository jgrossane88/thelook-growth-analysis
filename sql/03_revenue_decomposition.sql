/* ==========================================================
   Query 1: Revenue from new vs. returning customers
   Why:     Shows whether growth comes from acquiring new
            customers or from existing customers buying again.
   Method:  1) first_orders: each customer's first purchase month
            2) items: label each sale New (same month as first
               purchase) or Returning (any later month)
            3) Sum revenue by label
   Finding:  Finding: Returning customers' share of revenue rose every
            year: 24.2% (Oct 2023) -> 31.1% -> 32.8% -> 38.3%
            (Oct 2026). Oct 2025 -> Oct 2026: total +118%
            (+$189.9K); new customers +100% (57% of the
            increase), returning +155% (43% of the increase).
            Growth is driven by both, with retention gaining.
            Caveat: a growing customer base raises returning
            share automatically; cohort analysis (file 04) tests
            whether retention rates actually improved.
            Note: Oct 2026 still settling (was $374.3K on 11/24,
            $350.8K on 12/01).

   Rules:    Cutoff: created_at < '2026-11-01'
             Revenue: status IN ('Shipped','Complete','Processing')
             (both defined in 01_data_validation.sql)
  ============================================================ */

WITH first_orders AS (
  SELECT
    user_id,
    DATE_TRUNC(DATE(MIN(created_at)), MONTH) AS first_order_month
  FROM `bigquery-public-data.thelook_ecommerce.order_items`
  WHERE status IN ('Shipped', 'Complete', 'Processing')
    AND created_at < '2026-11-01'
  GROUP BY user_id
),
items AS (
  SELECT
    DATE_TRUNC(DATE(oi.created_at), MONTH) AS order_month,
    oi.sale_price,
    CASE
      WHEN DATE_TRUNC(DATE(oi.created_at), MONTH) = f.first_order_month THEN 'New'
      ELSE 'Returning'
    END AS customer_type
  FROM `bigquery-public-data.thelook_ecommerce.order_items` oi
  JOIN first_orders f
    ON oi.user_id = f.user_id
  WHERE oi.status IN ('Shipped', 'Complete', 'Processing')
    AND oi.created_at < '2026-11-01'
)

SELECT
  order_month,
  ROUND(SUM(CASE WHEN customer_type = 'New'       THEN sale_price ELSE 0 END), 2) AS new_revenue,
  ROUND(SUM(CASE WHEN customer_type = 'Returning' THEN sale_price ELSE 0 END), 2) AS returning_revenue,
  ROUND(SAFE_DIVIDE(
    SUM(CASE WHEN customer_type = 'Returning' THEN sale_price ELSE 0 END),
    SUM(sale_price)
  ) * 100, 1) AS returning_share_pct
FROM items
GROUP BY order_month
ORDER BY order_month DESC;

/* ==========================================================
   Query 2: Revenue growth by traffic source
   Finding: Finding: Last 12 months (Nov 2025 - Oct 2026) vs. prior 12:
            revenue +73.4% ($1.61M -> $2.79M). Growth is even
            across channels (+67% to +81%); channel mix unchanged
            (Search 70.3% -> 70.8% of revenue). No single channel
            drives the acceleration. Risk: ~71% of revenue
            depends on Search.
  ============================================================ */
WITH by_source AS (
  SELECT
    u.traffic_source AS traffic_source,
    SUM(CASE WHEN oi.created_at <  '2025-11-01' THEN oi.sale_price ELSE 0 END) AS revenue_prior_12m,
    SUM(CASE WHEN oi.created_at >= '2025-11-01'       THEN oi.sale_price ELSE 0 END) AS revenue_last_12m
  FROM `bigquery-public-data.thelook_ecommerce.order_items` oi
  JOIN `bigquery-public-data.thelook_ecommerce.users` u
    ON  oi.user_id = u.id
  WHERE oi.status IN ('Shipped', 'Complete', 'Processing')
    AND oi.created_at >= '2024-11-01'
    AND oi.created_at <  '2026-11-01'
  GROUP BY traffic_source
)

SELECT
  traffic_source,
  ROUND(revenue_prior_12m, 2) AS revenue_prior_12m,
  ROUND(revenue_last_12m, 2)  AS revenue_last_12m,
  ROUND(SAFE_DIVIDE(revenue_last_12m - revenue_prior_12m, revenue_prior_12m) * 100, 1) AS growth_pct,
  ROUND(SAFE_DIVIDE(
    revenue_last_12m - revenue_prior_12m,
    SUM(revenue_last_12m - revenue_prior_12m) OVER ()
  ) * 100, 1) AS share_of_increase_pct
FROM by_source
ORDER BY revenue_last_12m DESC;

/* ==========================================================
   Query 3: Revenue growth by country
   Findings:Growth even across top markets (+58% to +85%,
            avg +73.4%). Revenue concentrated: China 34%,
            US 23%, Brasil 14% (top 3 = 71% of revenue and
            71% of growth).
  ============================================================ */
WITH by_country AS (
  SELECT
    u.country AS country,
    SUM(CASE WHEN oi.created_at <  '2025-11-01' THEN oi.sale_price ELSE 0 END) AS revenue_prior_12m,
    SUM(CASE WHEN oi.created_at >= '2025-11-01' THEN oi.sale_price ELSE 0 END) AS revenue_last_12m
  FROM `bigquery-public-data.thelook_ecommerce.order_items` oi
  JOIN `bigquery-public-data.thelook_ecommerce.users` u
    ON oi.user_id = u.id
  WHERE oi.status IN ('Shipped', 'Complete', 'Processing')
    AND oi.created_at >= '2024-11-01'
    AND oi.created_at <  '2026-11-01'
  GROUP BY country
)
-- by_country has: country, revenue_prior_12m, revenue_last_12m
SELECT
  country,
  ROUND(revenue_prior_12m, 2) AS revenue_prior_12m,
  ROUND(revenue_last_12m, 2)  AS revenue_last_12m,
  ROUND(SAFE_DIVIDE(revenue_last_12m - revenue_prior_12m, revenue_prior_12m) * 100, 1) AS growth_pct,
  ROUND(SAFE_DIVIDE(
    revenue_last_12m - revenue_prior_12m,
    SUM(revenue_last_12m - revenue_prior_12m) OVER ()
  ) * 100, 1) AS share_of_increase_pct
FROM by_country
ORDER BY revenue_last_12m DESC
LIMIT 10;

/* ==========================================================
   Query 4: Revenue growth by product category
   Findings: Most categories grew +65% to +80%. Laggards:
            Suits & Sport Coats (+54.1%, 6th-largest category)
            and Suits (+32.3%), so formalwear is underperforming.
            Fast growers: Active (+90.6%, $125K), Maternity,
            Plus, Pants & Capris (+87% to +96%). Small categories
            (<$15K) excluded from conclusions due to volatility.
  ============================================================ */
WITH by_country AS (
  SELECT
    p.category AS category,
    SUM(CASE WHEN oi.created_at <  '2025-11-01' THEN oi.sale_price ELSE 0 END) AS revenue_prior_12m,
    SUM(CASE WHEN oi.created_at >= '2025-11-01' THEN oi.sale_price ELSE 0 END) AS revenue_last_12m
  FROM `bigquery-public-data.thelook_ecommerce.order_items` oi
  JOIN `bigquery-public-data.thelook_ecommerce.products` p
    ON oi.product_id = p.id
  WHERE oi.status IN ('Shipped', 'Complete', 'Processing')
    AND oi.created_at >= '2024-11-01'
    AND oi.created_at <  '2026-11-01'
  GROUP BY category
)

SELECT
  category,
  ROUND(revenue_prior_12m, 2) AS revenue_prior_12m,
  ROUND(revenue_last_12m, 2)  AS revenue_last_12m,
  ROUND(SAFE_DIVIDE(revenue_last_12m - revenue_prior_12m, revenue_prior_12m) * 100, 1) AS growth_pct,
  ROUND(SAFE_DIVIDE(
    revenue_last_12m - revenue_prior_12m,
    SUM(revenue_last_12m - revenue_prior_12m) OVER ()
  ) * 100, 1) AS share_of_increase_pct
FROM by_country
ORDER BY revenue_last_12m DESC;
