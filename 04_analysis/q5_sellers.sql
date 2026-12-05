-- Q5: How concentrated is seller revenue, and which sellers hurt customer experience?
-- Source: gold.fact_order_items + dim_order + dim_seller

-- Q5a: Revenue by seller decile (NTILE)
-- Finding: top 10% of sellers (310) generate 67.6% of revenue; top 20% generate 82.7%.
--          Bottom 50% generate only 3.2%, most with 1-7 sales in total.

WITH seller_revenue AS (
  SELECT seller_id,
         COUNT(DISTINCT order_id) AS orders,
         SUM(price)               AS revenue
  FROM workspace.gold.fact_order_items
  GROUP BY seller_id
),
ranked AS (
  SELECT *,
         NTILE(10) OVER (ORDER BY revenue DESC) AS decile
  FROM seller_revenue
)
SELECT decile,
       COUNT(*)                                                                     AS sellers,
       ROUND(AVG(orders), 0)                                                        AS avg_orders_per_seller,
       ROUND(SUM(revenue), 0)                                                       AS revenue,
       ROUND(100.0 * SUM(revenue) / SUM(SUM(revenue)) OVER (), 1)                   AS pct_revenue,
       ROUND(100.0 * SUM(SUM(revenue)) OVER (ORDER BY decile) / SUM(SUM(revenue)) OVER (), 1) AS cum_pct_revenue
FROM ranked
GROUP BY decile
ORDER BY decile;

-- Q5b: Seller review score, one-star share and late rate (>= 30 reviewed orders)
-- Finding: 623 sellers; median avg review 4.19. 22 sellers average below 3.5.
--          Size does not predict quality (corr -0.06). The 3 large sellers with the
--          most one-star reviews (~639) cause more than the 22 worst-rated combined (~539).

WITH order_seller AS (
  SELECT seller_id,
         order_id,
         SUM(price) AS revenue
  FROM workspace.gold.fact_order_items
  GROUP BY seller_id, order_id
)
SELECT os.seller_id,
       s.state                                                            AS seller_state,
       COUNT(*)                                                           AS orders,
       ROUND(SUM(os.revenue), 0)                                          AS revenue,
       ROUND(AVG(o.review_score), 2)                                      AS avg_review,
       ROUND(100.0 * AVG(CASE WHEN o.review_score = 1 THEN 1 ELSE 0 END), 1) AS pct_one_star,
       ROUND(100.0 * AVG(CASE WHEN o.is_late THEN 1 ELSE 0 END), 1)       AS pct_late
FROM order_seller os
JOIN workspace.gold.dim_order  o ON os.order_id  = o.order_id
JOIN workspace.gold.dim_seller s ON os.seller_id = s.seller_id
WHERE o.is_delivered
  AND o.review_score IS NOT NULL
GROUP BY os.seller_id, s.state
HAVING COUNT(*) >= 30
ORDER BY avg_review;
