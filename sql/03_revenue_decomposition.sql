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
