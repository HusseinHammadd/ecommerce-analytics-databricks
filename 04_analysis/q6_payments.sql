-- Q6: How do customers pay, and do installments enable bigger orders?
-- Source: gold.dim_order (total_paid = product + freight)

-- Q6a: Share of orders and money by payment type
-- Finding: credit card = 75.4% of orders and 78.3% of money (avg R$167);
--          boleto (cash payment slip) = 19.9% of orders, smaller orders (avg R$145).

SELECT main_payment_type,
       COUNT(*)                                                       AS orders,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)             AS pct_orders,
       ROUND(SUM(total_paid), 0)                                      AS total_paid,
       ROUND(100.0 * SUM(total_paid) / SUM(SUM(total_paid)) OVER (), 1) AS pct_paid,
       ROUND(AVG(total_paid), 2)                                      AS avg_order_value,
       ROUND(AVG(installments), 1)                                    AS avg_installments
FROM workspace.gold.dim_order
WHERE main_payment_type IS NOT NULL
GROUP BY main_payment_type
ORDER BY orders DESC;

-- Q6b: Credit card orders by number of installments
-- Finding: 68% of card orders use installments. Avg order value rises ~4x from
--          1 installment (R$101) to 10 (R$419), while the monthly payment stays
--          around R$34-57: customers budget by monthly amount, not total price.
--          10 installments = 7% of card orders but ~18% of card money.

SELECT
  CASE
    WHEN installments <= 1 THEN '1. 1 (paid in full)'
    WHEN installments <= 3 THEN '2. 2-3'
    WHEN installments <= 6 THEN '3. 4-6'
    WHEN installments <= 9 THEN '4. 7-9'
    WHEN installments = 10 THEN '5. 10'
    ELSE '6. 11+'
  END                                                        AS installment_bucket,
  COUNT(*)                                                   AS orders,
  ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)         AS pct_orders,
  ROUND(AVG(total_paid), 2)                                  AS avg_order_value,
  ROUND(AVG(total_paid / GREATEST(installments, 1)), 2)      AS avg_monthly_payment
FROM workspace.gold.dim_order
WHERE main_payment_type = 'credit_card'
GROUP BY 1
ORDER BY 1;
