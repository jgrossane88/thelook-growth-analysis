/* ============================================================
 Query 1: Time between a customer's orders
   Why:     Shows when returning customers come back, to time
            retention and win-back efforts.
   Method:  1) orders: one row per order with its date
            2) order_gaps: previous order date per customer
               (LAG, PARTITION BY user_id ORDER BY order_date)
            3) gaps: days between consecutive orders
   Finding: 24,276 repeat orders. Median gap 272 days (~9 months);
            average 430.8 days, skewed by long gaps. Only 9.0%
            return within 30 days; 37.7% within 6 months; 41.8%
            take over a year. Retention efforts should target
            months 3-12, not only the first 30 days.
            Caveat: older customers have had more time to show
            long gaps, which inflates the over-1-year share.
   ============================================================ */
WITH orders AS (
  SELECT
    user_id,
    order_id,
    DATE(MIN(created_at)) AS order_date
  FROM `bigquery-public-data.thelook_ecommerce.order_items`
  WHERE status IN ('Shipped', 'Complete', 'Processing')
    AND created_at < '2026-11-01'
  GROUP BY order_id, user_id
),
-- orders has: user_id, order_id, order_date
order_gaps AS (
  SELECT
    user_id,
    order_date,
    LAG(order_date) OVER (PARTITION BY user_id ORDER BY order_date) AS prev_order_date
  FROM orders
),
-- order_gaps has: user_id, order_date, prev_order_date
gaps AS (
  SELECT
    DATE_DIFF(order_date, prev_order_date, DAY) AS days_since_prev
  FROM order_gaps
  WHERE prev_order_date IS NOT NULL
)
-- gaps has: days_since_prev
SELECT
  CASE
    WHEN days_since_prev <= 30  THEN '1) 0-30 days'
    WHEN days_since_prev <= 90  THEN '2) 31-90 days'
    WHEN days_since_prev <= 180 THEN '3) 91-180 days'
    WHEN days_since_prev <= 365 THEN '4) 181-365 days'
    ELSE '5) Over 1 year'
  END AS gap_bucket,
  COUNT(*) AS repeat_orders,
  ROUND(COUNT(*) * 100 / SUM(COUNT(*)) OVER (), 1) AS pct_of_repeat_orders
FROM gaps
GROUP BY gap_bucket
ORDER BY gap_bucket;
/* ------------------------------------------------------------
   Query 2: RFM-style customer segments
   Why:     Identifies which customers to reward, convert, and
            win back.
   Method:  1) customer_stats: recency, frequency, monetary
            2) scored: recency quartile via NTILE(4)
               (frequency kept as 1 vs. 2+ orders: most customers
               have 1 order, so quartiles would split ties randomly)
            3) segmented: 4 segments by repeat status x recency
   Finding: Repeat buyers are 29.4% of customers but 49.4% of
            revenue (~$200 vs. ~$87 per customer, about 2.3x).
            Largest opportunity: 19,140 recent one-time buyers;
            converting 10% to a second purchase is worth ~$228K
            (illustrative). 6,613 at-risk repeat buyers ($1.3M
            lifetime, ~927 days since last order) are a win-back
            target.
   ------------------------------------------------------------ */
WITH customer_stats AS (
  SELECT
    user_id,
    DATE_DIFF(DATE '2026-10-31', DATE(MAX(created_at)), DAY) AS recency_days,
    COUNT(DISTINCT order_id)                                     AS frequency,
    SUM(sale_price)                                                AS monetary
  FROM `bigquery-public-data.thelook_ecommerce.order_items`
  WHERE status IN ('Shipped', 'Complete', 'Processing')
    AND created_at < '2026-11-01'
  GROUP BY user_id
),
-- customer_stats has: user_id, recency_days, frequency, monetary
scored AS (
  SELECT
    *,
    NTILE(4) OVER (ORDER BY recency_days DESC) AS r_score
  FROM customer_stats
),
-- scored has: user_id, recency_days, frequency, monetary, r_score
segmented AS (
  SELECT
    *,
    CASE
      WHEN frequency >= 2 AND r_score >= 3   THEN '1) Champions'
      WHEN frequency >= 2 AND r_score <= 2   THEN '2) At-risk repeat buyers'
      WHEN frequency = 1  AND r_score >= 3 THEN '3) Recent one-time buyers'
      ELSE '4) Lapsed one-time buyers'
    END AS segment
  FROM scored
)
-- segmented has: everything above + segment
SELECT
  segment,
  COUNT(*)                                                    AS customers,
  ROUND(COUNT(*) * 100 / SUM(COUNT(*)) OVER (), 1)            AS pct_customers,
  ROUND(SUM(monetary), 2)                                     AS revenue,
  ROUND(SUM(monetary) * 100 / SUM(SUM(monetary)) OVER (), 1)  AS pct_revenue,
  ROUND(AVG(monetary), 2)                                     AS avg_revenue_per_customer,
  ROUND(AVG(recency_days), 0)                                 AS avg_days_since_last_order
FROM segmented
GROUP BY segment
ORDER BY segment;
