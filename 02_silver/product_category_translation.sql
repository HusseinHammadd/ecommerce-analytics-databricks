-- Silver: category translation (Portuguese -> English)
-- Run this BEFORE products.sql, which joins to it.
-- Fixes: adds categories missing from the source file and corrects
-- misspelled English names from the source.

CREATE OR REPLACE TABLE workspace.silver.product_category_translation AS
WITH source AS (
  SELECT DISTINCT
    TRIM(product_category_name)          AS category_name_pt,
    TRIM(product_category_name_english)  AS category_name_en
  FROM workspace.bronze.product_category_translation
),
missing AS (
  SELECT * FROM VALUES
    ('pc_gamer',                                       'pc_gamer'),
    ('portateis_cozinha_e_preparadores_de_alimentos',  'portable_kitchen_food_processors')
  AS t(category_name_pt, category_name_en)
),
all_rows AS (
  SELECT * FROM source
  UNION ALL
  SELECT m.*
  FROM missing m
  LEFT ANTI JOIN source s
    ON m.category_name_pt = s.category_name_pt
)
SELECT
  category_name_pt,
  CASE category_name_en
    WHEN 'costruction_tools_garden' THEN 'construction_tools_garden'
    WHEN 'costruction_tools_tools'  THEN 'construction_tools_tools'
    WHEN 'fashio_female_clothing'   THEN 'fashion_female_clothing'
    WHEN 'home_confort'             THEN 'home_comfort'
    ELSE category_name_en
  END AS category_name_en
FROM all_rows;
