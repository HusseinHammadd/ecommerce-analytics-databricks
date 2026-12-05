-- Q3: Do customers come back, and does a late first order reduce repeat purchases?
-- Source: gold.fact_order_items + dim_customer + dim_order
-- Note: customer_id is new for every order in Olist; customer_unique_id is the real person.

-- Q3a: Orders per customer
-- Finding: 96.95% of customers ordered only once; repeat rate is ~3%.
WITH customer_orders AS (
  SELECT c.customer_unique_id,
         COUNT(DISTINCT f.order_id) AS orders
  FROM workspace.gold.fact_order_items f
  JOIN workspace.gold.dim_customer c
    ON f.customer_id = c.customer_id
  GROUP BY c.customer_unique_id
)
SELECT orders                                              AS orders_per_customer,
       COUNT(*)                                            AS customers,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2)  AS pct_customers
FROM customer_orders
GROUP BY orders
ORDER BY orders;

-- Q3b: Repeat rate by whether the first order was late
-- Finding: 3.08% repeat after an on-time first order vs 2.54% after a late one
--          (~18% relative drop; z ≈ 2.4, p ≈ 0.02). Correlation, not proven causation.
WITH orders_by_customer AS (
  SELECT DISTINCT c.customer_unique_id, o.order_id, o.order_purchase_ts, o.is_late
  FROM workspace.gold.fact_order_items f
  JOIN workspace.gold.dim_customer c ON f.customer_id = c.customer_id
  JOIN workspace.gold.dim_order    o ON f.order_id    = o.order_id
),
ranked AS (
  SELECT *,
         ROW_NUMBER() OVER (PARTITION BY customer_unique_id ORDER BY order_purchase_ts) AS order_rank,
         COUNT(*)     OVER (PARTITION BY customer_unique_id)                            AS total_orders
  FROM orders_by_customer
)
SELECT is_late                                                            AS first_order_late,
       COUNT(*)                                                           AS customers,
       ROUND(100.0 * AVG(CASE WHEN total_orders > 1 THEN 1 ELSE 0 END), 2) AS pct_repeat
FROM ranked
WHERE order_rank = 1
  AND is_late IS NOT NULL
GROUP BY is_late;
