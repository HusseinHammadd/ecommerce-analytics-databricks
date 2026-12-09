-- Gold: complaint reason for every low-score review with a comment, classified by an LLM
-- Source: silver.order_reviews (review_score <= 2, comment not null)
-- Model:  databricks-meta-llama-3-3-70b-instruct via ai_query, temperature 0,
--         structured output (reason + English translation)
-- Prompt: v3, written on a 50-review sample and frozen before the holdout test.
-- Accuracy: 46/50 (92%) on a separate holdout sample of 50 reviews.
--           Errors were in rare or vague cases (seller issues, one-word reviews).
--
-- Incremental on purpose: unlike the other gold tables this is NOT
-- CREATE OR REPLACE. Each run only classifies reviews that are not in the
-- table yet, so the model is never called twice for the same review.
-- If the prompt changes, bump prompt_version and reclassify the old rows.

CREATE TABLE IF NOT EXISTS workspace.gold.review_reasons (
  review_id       STRING,
  review_score    INT,
  comment_pt      STRING,
  reason          STRING,
  comment_en      STRING,
  model           STRING,
  prompt_version  STRING,
  classified_at   TIMESTAMP
);

MERGE INTO workspace.gold.review_reasons AS t
USING (
  WITH new_reviews AS (
    SELECT
      r.review_id,
      ANY_VALUE(r.review_score)           AS review_score,
      ANY_VALUE(r.review_comment_message) AS comment_pt
    FROM workspace.silver.order_reviews r
    LEFT ANTI JOIN workspace.gold.review_reasons x
      ON r.review_id = x.review_id
    WHERE r.review_comment_message IS NOT NULL
      AND r.review_score <= 2
    GROUP BY r.review_id
    LIMIT 5000                               -- safety cap per run
  ),
  scored AS (
    SELECT
      *,
      ai_query(
        'databricks-meta-llama-3-3-70b-instruct',
        CONCAT(
          'You read Brazilian e-commerce reviews written in Portuguese. ',
          'Return the primary complaint reason and a short English translation. ',
          'Reasons (pick exactly one): ',
          'late_delivery = arrived, but later than promised; ',
          'not_received = nothing from the order has arrived; ',
          'defective_or_poor_quality = broken, damaged, does not work, bad quality; ',
          'wrong_or_missing_item = a different product was sent, or only part of the order arrived; ',
          'not_as_described = right product but differs from the listing (size, color, specs, not original); ',
          'seller_or_support = no reply, cancellation, refund or exchange problems; ',
          'no_complaint = the text is positive or neutral; ',
          'other = anything else. ',
          'Rules: if nothing has arrived, use not_received, even if the customer also wants to cancel or complains about support. ',
          'If several problems are mentioned, prefer the problem with the product or the delivery. ',
          'Use seller_or_support only when the complaint is only about the service. ',
          'Write the translation without contractions (write "have not", not "haven''t"). ',
          'Review: ', comment_pt
        ),
        responseFormat  => 'STRUCT<result: STRUCT<reason: STRING, english: STRING>>',
        modelParameters => named_struct('temperature', 0.0)
      ) AS ai
    FROM new_reviews
  )
  SELECT
    review_id,
    review_score,
    comment_pt,
    from_json(ai, 'reason STRING, english STRING').reason  AS reason,
    from_json(ai, 'reason STRING, english STRING').english AS comment_en
  FROM scored
) AS s
ON t.review_id = s.review_id
WHEN NOT MATCHED THEN INSERT (
  review_id, review_score, comment_pt, reason, comment_en, model, prompt_version, classified_at
) VALUES (
  s.review_id, s.review_score, s.comment_pt, s.reason, s.comment_en,
  'databricks-meta-llama-3-3-70b-instruct', 'v3', current_timestamp()
);

-- Descriptions (cheap and idempotent, so they simply re-run every time)
COMMENT ON TABLE workspace.gold.review_reasons IS
  'One row per review with score 1-2 and a comment. Complaint reason classified by an LLM (ai_query). Grain: review_id. Join to silver.order_reviews on review_id to get order_id. Incremental: rows are never rebuilt.';

ALTER TABLE workspace.gold.review_reasons ALTER COLUMN review_id      COMMENT 'Review key. One review can belong to several orders: join through silver.order_reviews.';
ALTER TABLE workspace.gold.review_reasons ALTER COLUMN review_score   COMMENT 'Stars given by the customer (1 or 2 in this table).';
ALTER TABLE workspace.gold.review_reasons ALTER COLUMN comment_pt     COMMENT 'Original review text in Portuguese.';
ALTER TABLE workspace.gold.review_reasons ALTER COLUMN reason         COMMENT 'Primary complaint: late_delivery, not_received, defective_or_poor_quality, wrong_or_missing_item, not_as_described, seller_or_support, no_complaint, other. 92% accurate on a 50-review holdout.';
ALTER TABLE workspace.gold.review_reasons ALTER COLUMN comment_en     COMMENT 'English translation written by the same model.';
ALTER TABLE workspace.gold.review_reasons ALTER COLUMN model          COMMENT 'Model endpoint that produced the row.';
ALTER TABLE workspace.gold.review_reasons ALTER COLUMN prompt_version COMMENT 'Prompt version that produced the row. Reclassify rows with an old version after a prompt change.';
ALTER TABLE workspace.gold.review_reasons ALTER COLUMN classified_at  COMMENT 'When the row was classified.';
