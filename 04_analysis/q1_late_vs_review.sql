-- Q1: Do late deliveries get worse reviews?
-- Source: gold.dim_order (delivered orders with a review)
-- Finding: on-time 4.29 avg (6.6% one-star) vs late 2.27 avg (53.8% one-star)

SELECT is_late,
       COUNT(*)                                                    AS orders,
       ROUND(AVG(review_score), 2)                                 AS avg_review,
       ROUND(100.0 * AVG(CASE WHEN review_score = 1 THEN 1 ELSE 0 END), 1) AS pct_one_star
FROM workspace.gold.dim_order
WHERE is_delivered
  AND review_score IS NOT NULL
GROUP BY is_late;
