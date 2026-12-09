-- Q8: Why do unhappy customers complain? (LLM-classified review text)
-- Source: gold.review_reasons (10,759 reviews with 1-2 stars and a comment)
--         + silver.order_reviews + gold.dim_order / silver.orders
-- Method: ai_query classifies each comment into one of 8 reasons (see 03_gold/review_reasons.sql).
--         92% accurate on a 50-review holdout. Then the reasons are checked against
--         what the order data says actually happened.
--
-- Finding 1: about half of the complaints are about the product or the order itself,
--            not delivery: wrong/missing item 23.8%, defective 14.6%, not as described 11.0%.
--            Delivery complaints are 40% (not received 31.8%, late 8.2%).
--            Wrong or missing items alone are 1 in 4 complaints: a seller fulfilment problem.
-- Finding 2: the labels agree with the data. Product complaints were late only 3-4% of the
--            time (below the platform's ~7%), while late_delivery complaints were late 61%.
-- Finding 3: of 3,452 "not received" orders, 954 were never delivered and 1,909 were answered
--            before or around the delivery date. But 589 customers wrote "not received"
--            2+ days AFTER the system marked the order delivered. Those are candidates for
--            lost parcels or false delivery scans: worth an audit, not proof on their own.
-- Also: 317 reviews (2.9%) have 1-2 stars but positive or neutral text, likely misclicks.


-- 8a. Share of each complaint reason
SELECT
  reason,
  COUNT(*)                                          AS reviews,
  ROUND(COUNT(*) / SUM(COUNT(*)) OVER () * 100, 1)  AS pct
FROM workspace.gold.review_reasons
GROUP BY reason
ORDER BY reviews DESC;


-- 8b. Do the labels match what the order data says?
SELECT
  rr.reason,
  COUNT(DISTINCT o.order_id)                                              AS orders,
  ROUND(AVG(CASE WHEN o.is_delivered THEN 1 ELSE 0 END) * 100, 1)         AS pct_status_delivered,
  ROUND(AVG(CASE WHEN o.is_delivered THEN CAST(o.is_late AS INT) END) * 100, 1)
                                                                          AS pct_late_if_delivered
FROM workspace.gold.review_reasons rr
JOIN workspace.silver.order_reviews r ON rr.review_id = r.review_id
JOIN workspace.gold.dim_order       o ON r.order_id   = o.order_id
GROUP BY rr.reason
ORDER BY orders DESC;


-- 8c. "Not received": when did the customer write it, compared to the delivery date?
--     Dates, not timestamps, plus a 1-day margin for same-day or next-day answers.
SELECT
  CASE
    WHEN o.delivered_to_customer_ts IS NULL THEN '1. never delivered'
    WHEN CAST(r.review_answered_ts AS DATE)
         <= DATE_ADD(CAST(o.delivered_to_customer_ts AS DATE), 1)
                                             THEN '2. answered before or around arrival'
    ELSE                                          '3. answered 2+ days after marked delivered'
  END                         AS situation,
  COUNT(DISTINCT o.order_id)  AS orders
FROM workspace.gold.review_reasons rr
JOIN workspace.silver.order_reviews r ON rr.review_id = r.review_id
JOIN workspace.silver.orders        o ON r.order_id   = o.order_id
WHERE rr.reason = 'not_received'
GROUP BY 1
ORDER BY 1;
