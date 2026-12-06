-- Q7: RFM customer segmentation
-- Source: gold.fact_order_items + dim_customer + dim_order (excl. canceled/unavailable)
-- Method: R and M scored with NTILE(5). F split into one-time vs repeat, because
--         97% of customers ordered once, so NTILE would split identical customers.
--         Recency is measured from the last purchase date in the data, not today.
-- Finding: repeat customers (Champions + Loyal) are only 3% of customers.
--          Big spenders (new + at-risk) are 30% of customers but 55% of money.
--          Priorities: convert New big spenders (15.5%, 28.3% of money) to a
--          second order; win back At-risk big spenders (14.9%, 26.5% of money).

WITH customer_orders AS (
  SELECT DISTINCT c.customer_unique_id, o.order_id, o.order_purchase_ts, o.total_paid
  FROM workspace.gold.fact_order_items f
  JOIN workspace.gold.dim_customer c ON f.customer_id = c.customer_id
  JOIN workspace.gold.dim_order    o ON f.order_id    = o.order_id
  WHERE o.order_status NOT IN ('canceled', 'unavailable')
),
rfm AS (
  SELECT customer_unique_id,
         DATEDIFF((SELECT MAX(order_purchase_ts) FROM customer_orders),
                  MAX(order_purchase_ts))  AS recency_days,
         COUNT(*)                          AS frequency,
         SUM(total_paid)                   AS monetary
  FROM customer_orders
  GROUP BY customer_unique_id
),
scored AS (
  SELECT *,
         NTILE(5) OVER (ORDER BY recency_days DESC) AS r_score,
         NTILE(5) OVER (ORDER BY monetary)          AS m_score
  FROM rfm
),
segmented AS (
  SELECT *,
         CASE
           WHEN frequency > 1 AND r_score >= 4 THEN '1. Champions'
           WHEN frequency > 1                  THEN '2. Loyal, slipping'
           WHEN r_score >= 4 AND m_score >= 4  THEN '3. New big spenders'
           WHEN r_score >= 4                   THEN '4. New small spenders'
           WHEN r_score >= 2 AND m_score >= 4  THEN '5. At-risk big spenders'
           WHEN r_score >= 2                   THEN '6. Hibernating'
           ELSE                                     '7. Lost'
         END AS segment
  FROM scored
)
SELECT segment,
       COUNT(*)                                                     AS customers,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)           AS pct_customers,
       ROUND(AVG(recency_days), 0)                                  AS avg_recency_days,
       ROUND(AVG(monetary), 2)                                      AS avg_monetary,
       ROUND(100.0 * SUM(monetary) / SUM(SUM(monetary)) OVER (), 1) AS pct_monetary
FROM segmented
GROUP BY segment
ORDER BY segment; 
