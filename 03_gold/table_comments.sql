-- Gold: table and column descriptions shown in Catalog Explorer
-- Run this AFTER all gold tables are built: CREATE OR REPLACE TABLE drops
-- existing comments, so this file must re-run after every rebuild.

-- ============================================================
-- fact_order_items
-- ============================================================
COMMENT ON TABLE workspace.gold.fact_order_items IS
  'Fact table. Grain: one row per item in an order. Joins to dim_order, dim_customer, dim_product, dim_seller and dim_date.';

ALTER TABLE workspace.gold.fact_order_items ALTER COLUMN order_id      COMMENT 'Order the item belongs to. Joins to dim_order.';
ALTER TABLE workspace.gold.fact_order_items ALTER COLUMN order_item_id COMMENT 'Item number within the order (1, 2, 3...).';
ALTER TABLE workspace.gold.fact_order_items ALTER COLUMN customer_id   COMMENT 'Order-level customer key. Joins to dim_customer. Not the real person: use dim_customer.customer_unique_id.';
ALTER TABLE workspace.gold.fact_order_items ALTER COLUMN product_id    COMMENT 'Joins to dim_product.';
ALTER TABLE workspace.gold.fact_order_items ALTER COLUMN seller_id     COMMENT 'Joins to dim_seller.';
ALTER TABLE workspace.gold.fact_order_items ALTER COLUMN date_key      COMMENT 'Purchase date of the order. Joins to dim_date.';
ALTER TABLE workspace.gold.fact_order_items ALTER COLUMN price         COMMENT 'Item price in BRL, excluding freight. Use this for product revenue.';
ALTER TABLE workspace.gold.fact_order_items ALTER COLUMN freight_value COMMENT 'Shipping cost for the item in BRL.';
ALTER TABLE workspace.gold.fact_order_items ALTER COLUMN total_value   COMMENT 'price + freight_value in BRL.';

-- ============================================================
-- dim_order
-- ============================================================
COMMENT ON TABLE workspace.gold.dim_order IS
  'Order dimension. Grain: one row per order. Includes delivery metrics, the latest review and payments rolled up per order.';

ALTER TABLE workspace.gold.dim_order ALTER COLUMN order_id            COMMENT 'Unique order ID.';
ALTER TABLE workspace.gold.dim_order ALTER COLUMN order_status        COMMENT 'Lower-case order status (delivered, shipped, canceled, unavailable, ...).';
ALTER TABLE workspace.gold.dim_order ALTER COLUMN order_purchase_ts   COMMENT 'When the customer placed the order.';
ALTER TABLE workspace.gold.dim_order ALTER COLUMN is_delivered        COMMENT 'True if the order has a delivered-to-customer date.';
ALTER TABLE workspace.gold.dim_order ALTER COLUMN is_late             COMMENT 'True if delivered at least 1 calendar day after the estimated date (delivery_delay_days > 0). Same-day deliveries count as on time. NULL if not delivered.';
ALTER TABLE workspace.gold.dim_order ALTER COLUMN delivery_days       COMMENT 'Calendar days from purchase to delivery. NULL if not delivered.';
ALTER TABLE workspace.gold.dim_order ALTER COLUMN delivery_delay_days COMMENT 'Calendar days between delivery and the estimated date. Negative = early, 0 = on the due date, positive = late.';
ALTER TABLE workspace.gold.dim_order ALTER COLUMN review_score        COMMENT 'Review score 1-5. Latest review per order (MAX_BY review_created_ts). NULL if no review.';
ALTER TABLE workspace.gold.dim_order ALTER COLUMN total_paid          COMMENT 'Total paid by the customer in BRL across all payment methods (product + freight).';
ALTER TABLE workspace.gold.dim_order ALTER COLUMN main_payment_type   COMMENT 'Payment method that covered the largest share of the order (credit_card, boleto, voucher, debit_card).';
ALTER TABLE workspace.gold.dim_order ALTER COLUMN installments        COMMENT 'Highest number of installments used in the order. Only credit cards can have more than 1.';

-- ============================================================
-- dim_customer
-- ============================================================
COMMENT ON TABLE workspace.gold.dim_customer IS
  'Customer dimension. Grain: one row per customer_id (Olist creates a new customer_id for every order). Use customer_unique_id to count real people.';

ALTER TABLE workspace.gold.dim_customer ALTER COLUMN customer_id        COMMENT 'Order-level customer key. Joins to fact_order_items.';
ALTER TABLE workspace.gold.dim_customer ALTER COLUMN customer_unique_id COMMENT 'The real person. Use this for customer counts, retention and RFM.';
ALTER TABLE workspace.gold.dim_customer ALTER COLUMN zip_code_prefix    COMMENT 'First 5 digits of the customer zip code, zero-padded.';
ALTER TABLE workspace.gold.dim_customer ALTER COLUMN city               COMMENT 'Customer city.';
ALTER TABLE workspace.gold.dim_customer ALTER COLUMN state              COMMENT 'Customer state (2-letter code, e.g. SP, RJ).';
ALTER TABLE workspace.gold.dim_customer ALTER COLUMN latitude           COMMENT 'Latitude of the zip code prefix (one point per zip).';
ALTER TABLE workspace.gold.dim_customer ALTER COLUMN longitude          COMMENT 'Longitude of the zip code prefix (one point per zip).';

-- ============================================================
-- dim_seller
-- ============================================================
COMMENT ON TABLE workspace.gold.dim_seller IS
  'Seller dimension. Grain: one row per seller.';

ALTER TABLE workspace.gold.dim_seller ALTER COLUMN seller_id       COMMENT 'Unique seller ID.';
ALTER TABLE workspace.gold.dim_seller ALTER COLUMN zip_code_prefix COMMENT 'First 5 digits of the seller zip code, zero-padded.';
ALTER TABLE workspace.gold.dim_seller ALTER COLUMN city            COMMENT 'Seller city.';
ALTER TABLE workspace.gold.dim_seller ALTER COLUMN state           COMMENT 'Seller state (2-letter code, e.g. SP, RJ).';
ALTER TABLE workspace.gold.dim_seller ALTER COLUMN latitude        COMMENT 'Latitude of the zip code prefix (one point per zip).';
ALTER TABLE workspace.gold.dim_seller ALTER COLUMN longitude       COMMENT 'Longitude of the zip code prefix (one point per zip).';

-- ============================================================
-- dim_product
-- ============================================================
COMMENT ON TABLE workspace.gold.dim_product IS
  'Product dimension. Grain: one row per product, with the English category name.';

ALTER TABLE workspace.gold.dim_product ALTER COLUMN product_id         COMMENT 'Unique product ID.';
ALTER TABLE workspace.gold.dim_product ALTER COLUMN category           COMMENT 'English category name. Missing translations added and misspellings fixed in silver. "unknown" if the product has no category.';
ALTER TABLE workspace.gold.dim_product ALTER COLUMN category_pt        COMMENT 'Original Portuguese category name.';
ALTER TABLE workspace.gold.dim_product ALTER COLUMN weight_g           COMMENT 'Product weight in grams.';
ALTER TABLE workspace.gold.dim_product ALTER COLUMN volume_cm3         COMMENT 'Package volume in cm3 (length x height x width).';
ALTER TABLE workspace.gold.dim_product ALTER COLUMN photos_qty         COMMENT 'Number of photos in the product listing.';
ALTER TABLE workspace.gold.dim_product ALTER COLUMN name_length        COMMENT 'Number of characters in the product name.';
ALTER TABLE workspace.gold.dim_product ALTER COLUMN description_length COMMENT 'Number of characters in the product description.';

-- ============================================================
-- dim_date
-- ============================================================
COMMENT ON TABLE workspace.gold.dim_date IS
  'Date dimension. Grain: one row per calendar day from the first to the last purchase date.';

ALTER TABLE workspace.gold.dim_date ALTER COLUMN date_key   COMMENT 'Calendar date. Joins to fact_order_items.date_key.';
ALTER TABLE workspace.gold.dim_date ALTER COLUMN year       COMMENT 'Year, e.g. 2017.';
ALTER TABLE workspace.gold.dim_date ALTER COLUMN quarter    COMMENT 'Quarter 1-4.';
ALTER TABLE workspace.gold.dim_date ALTER COLUMN month      COMMENT 'Month number 1-12.';
ALTER TABLE workspace.gold.dim_date ALTER COLUMN month_name COMMENT 'Month name, e.g. January.';
ALTER TABLE workspace.gold.dim_date ALTER COLUMN year_month COMMENT 'Year and month as yyyy-MM, for monthly trends.';
ALTER TABLE workspace.gold.dim_date ALTER COLUMN day        COMMENT 'Day of the month 1-31.';
ALTER TABLE workspace.gold.dim_date ALTER COLUMN day_name   COMMENT 'Day of the week, e.g. Monday.';
ALTER TABLE workspace.gold.dim_date ALTER COLUMN is_weekend COMMENT 'True on Saturday and Sunday.';

-- ============================================================
-- customer_rfm
-- ============================================================
COMMENT ON TABLE workspace.gold.customer_rfm IS
  'RFM segmentation. Grain: one row per real customer (customer_unique_id). Excludes canceled and unavailable orders.';

ALTER TABLE workspace.gold.customer_rfm ALTER COLUMN customer_unique_id COMMENT 'The real person. Joins to dim_customer.customer_unique_id.';
ALTER TABLE workspace.gold.customer_rfm ALTER COLUMN last_order_date    COMMENT 'Date of the most recent order.';
ALTER TABLE workspace.gold.customer_rfm ALTER COLUMN recency_days       COMMENT 'Days from the last order to the last purchase date in the data (not today).';
ALTER TABLE workspace.gold.customer_rfm ALTER COLUMN frequency          COMMENT 'Number of orders.';
ALTER TABLE workspace.gold.customer_rfm ALTER COLUMN monetary           COMMENT 'Total paid across all orders in BRL (product + freight).';
ALTER TABLE workspace.gold.customer_rfm ALTER COLUMN r_score            COMMENT 'Recency score 1-5 (NTILE). 5 = most recent.';
ALTER TABLE workspace.gold.customer_rfm ALTER COLUMN m_score            COMMENT 'Monetary score 1-5 (NTILE). 5 = highest spend.';
ALTER TABLE workspace.gold.customer_rfm ALTER COLUMN segment            COMMENT 'Champions, Loyal slipping, New big/small spenders, At-risk big spenders, Hibernating or Lost. Repeat customers are segmented first; one-time customers by r_score and m_score.';
