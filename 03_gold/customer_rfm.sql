-- Gold: RFM segmentation, one row per customer (customer_unique_id)
-- Recency is measured from the last purchase date in the data, not today.
-- R and M use NTILE(5); F is one-time vs repeat because 97% of customers ordered once.

CREATE OR REPLACE TABLE workspace.gold.customer_rfm AS
WITH customer_orders AS (
  SELECT DISTINCT c.customer_unique_id, o.order_id, o.order_purchase_ts, o.total_paid
  FROM workspace.gold.fact_order_items f
  JOIN workspace.gold.dim_customer c ON f.customer_id = c.customer_id
  JOIN workspace.gold.dim_order    o ON f.order_id    = o.order_id
  WHERE o.order_status NOT IN ('canceled', 'unavailable')
),
rfm AS (
  SELECT customer_unique_id,
         CAST(MAX(order_purchase_ts) AS DATE)          AS last_order_date,
         DATEDIFF((SELECT MAX(order_purchase_ts) FROM customer_orders),
                  MAX(order_purchase_ts))              AS recency_days,
         COUNT(*)                                      AS frequency,
         ROUND(SUM(total_paid), 2)                     AS monetary
  FROM customer_orders
  GROUP BY customer_unique_id
),
scored AS (
  SELECT *,
         NTILE(5) OVER (ORDER BY recency_days DESC) AS r_score,
         NTILE(5) OVER (ORDER BY monetary)          AS m_score
  FROM rfm
)
SELECT *,
       CASE
         WHEN frequency > 1 AND r_score >= 4 THEN 'Champions'
         WHEN frequency > 1                  THEN 'Loyal, slipping'
         WHEN r_score >= 4 AND m_score >= 4  THEN 'New big spenders'
         WHEN r_score >= 4                   THEN 'New small spenders'
         WHEN r_score >= 2 AND m_score >= 4  THEN 'At-risk big spenders'
         WHEN r_score >= 2                   THEN 'Hibernating'
         ELSE                                     'Lost'
       END AS segment
FROM scored;
