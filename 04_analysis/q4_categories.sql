-- Q4: Which categories drive revenue, and how do they perform on reviews and delivery?
-- Source: gold.fact_order_items + dim_product + dim_order

-- Q4a: Revenue by category with cumulative share (Pareto)
-- Finding: 18 of 74 categories (24%) generate 81% of revenue; top 7 generate 50%.
--          computers has only 181 orders but avg item price R$1,098.

-- (WITH category_revenue AS (
  SELECT COALESCE(p.category, 'unknown')  AS category,
         COUNT(DISTINCT f.order_id)       AS orders,
         COUNT(*)                         AS items,
         ROUND(SUM(f.price), 0)           AS revenue,
         ROUND(AVG(f.price), 2)           AS avg_item_price
  FROM workspace.gold.fact_order_items f
  JOIN workspace.gold.dim_product p
    ON f.product_id = p.product_id
  GROUP BY 1
)
SELECT *,
       ROUND(100.0 * revenue / SUM(revenue) OVER (), 2)                            AS pct_revenue,
       ROUND(100.0 * SUM(revenue) OVER (ORDER BY revenue DESC) / SUM(revenue) OVER (), 2) AS cum_pct_revenue
FROM category_revenue
ORDER BY revenue DESC;)

-- Q4b: Review score, one-star share and late rate by category (>= 500 orders)
-- Finding: office_furniture is the outlier (3.64 avg, 17.2% one-star) without
--          unusual lateness, which points to product issues. bed_bath_table has the most orders
--          but the 2nd-lowest rating (4.00), the biggest improvement opportunity.
--          Across categories, late rate vs avg review correlation is -0.60.

-- (WITH order_category AS (
  SELECT DISTINCT f.order_id,
         COALESCE(p.category, 'unknown') AS category
  FROM workspace.gold.fact_order_items f
  JOIN workspace.gold.dim_product p
    ON f.product_id = p.product_id
)
SELECT oc.category,
       COUNT(*)                                                           AS orders,
       ROUND(AVG(o.review_score), 2)                                      AS avg_review,
       ROUND(100.0 * AVG(CASE WHEN o.review_score = 1 THEN 1 ELSE 0 END), 1) AS pct_one_star,
       ROUND(100.0 * AVG(CASE WHEN o.is_late THEN 1 ELSE 0 END), 1)       AS pct_late
FROM order_category oc
JOIN workspace.gold.dim_order o
  ON oc.order_id = o.order_id
WHERE o.is_delivered
  AND o.review_score IS NOT NULL
GROUP BY oc.category
HAVING COUNT(*) >= 500
ORDER BY avg_review;)
