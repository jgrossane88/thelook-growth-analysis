/* ------------------------------------------------------------
   Query 1: Revenue from new vs. returning customers
   Why:     Shows whether growth comes from acquiring new
            customers or from existing customers buying again.
   Method:  1) first_orders: each customer's first purchase month
            2) items: label each sale New (same month as first
               purchase) or Returning (any later month)
            3) Sum revenue by label
   Finding: [in progress] 61,376 paying customers before cutoff.

   Rules:    Cutoff: created_at < '2026-11-01'
             Revenue: status IN ('Shipped','Complete','Processing')
             (both defined in 01_data_validation.sql)
   ------------------------------------------------------------ */

/*------------------------------------------------------------
WITH first_orders AS (
  SELECT
    user_id,                                        
    DATE_TRUNC(DATE(MIN(created_at)), MONTH) AS first_order_month
  FROM `bigquery-public-data.thelook_ecommerce.order_items`
  WHERE status IN ('Shipped', 'Complete', 'Processing')                          
    AND created_at < '2026-11-01'                                   
  GROUP BY user_id
)
SELECT COUNT(*) AS paying_customers
FROM first_orders;;
-----------------------------------------------------------*/
