-- Q2: How does review score change with delivery delay?
-- Source: gold.dim_order (delivered orders with a review)
-- Finding: one-star share triples from on-due-date (8.5%) to 1-3 days late (25.1%),
--          and reaches 69.8% at 8+ days late. On-due-date orders (4.03) rate like
--          early orders, which led to fixing is_late to compare dates, not timestamps.

SELECT
  CASE
    WHEN delivery_delay_days <= -7 THEN '1. Early 7+ days'
    WHEN delivery_delay_days <= -1 THEN '2. Early 1-6 days'
    WHEN delivery_delay_days = 0  THEN '3. On due date'
    WHEN delivery_delay_days <= 3 THEN '4. Late 1-3 days'
    WHEN delivery_delay_days <= 7 THEN '5. Late 4-7 days'
    ELSE '6. Late 8+ days'
  END                                                         AS delay_bucket,
  COUNT(*)                                                    AS orders,
  ROUND(AVG(review_score), 2)                                 AS avg_review,
  ROUND(100.0 * AVG(CASE WHEN review_score = 1 THEN 1 ELSE 0 END), 1) AS pct_one_star
FROM workspace.gold.dim_order
WHERE is_delivered
  AND delivery_delay_days IS NOT NULL
  AND review_score IS NOT NULL
GROUP BY 1
ORDER BY 1;
