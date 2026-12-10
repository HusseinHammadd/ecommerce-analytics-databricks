# Olist e-commerce lakehouse on Databricks

I built this to learn data engineering on Databricks end to end, using a real, messy dataset instead of a tutorial one. It takes the [Olist Brazilian E-Commerce](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) data (about 99k orders from 2016-2018, spread over 9 CSV files) and turns it into a star schema, a scheduled job and a dashboard. An LLM step inside the pipeline reads the customers' complaints, and a Genie agent answers questions about the data in plain English.

Everything is SQL, running on Databricks Free Edition with Unity Catalog.

![Overview page of the dashboard](docs/images/01_overview.png)

## What's in here

```mermaid
flowchart LR
    csv[9 CSVs in a UC volume] --> bronze[bronze: 9 raw tables]
    bronze --> silver[silver: 9 cleaned tables]
    silver --> gold[gold: star schema + customer_rfm]
    silver --> llm[gold.review_reasons: ai_query reads review text]
    gold --> dash[AI/BI dashboard]
    llm --> dash
    gold --> sql[analysis queries Q1-Q8]
    gold --> genie[Genie agent]
    llm --> genie
```

| Folder | Contents |
|--------|----------|
| `00_setup/` | Creates the `bronze`, `silver`, `gold` schemas and the `raw_files` volume |
| `01_bronze/` | One table per CSV, loaded with `read_files()`, plus `source_file` and `ingested_at` |
| `02_silver/` | Typing, trimming, deduplication, and delivery metrics on orders |
| `03_gold/` | Fact and dimension tables, an RFM table, the LLM complaint table, and table/column comments |
| `04_analysis/` | Eight business questions. Each file starts with the answer I got |
| `resources/` | The job definition (27 tasks) |
| `databricks.yml` | Bundle config used to deploy the job |
| `Olist E-commerce Analytics.lvdash.json` | The dashboard |

## Data model

The fact table is one row per item in an order (112,650 rows). Orders, customers, products, sellers and dates hang off it.

```mermaid
erDiagram
    fact_order_items }o--|| dim_order    : order_id
    fact_order_items }o--|| dim_customer : customer_id
    fact_order_items }o--|| dim_product  : product_id
    fact_order_items }o--|| dim_seller   : seller_id
    fact_order_items }o--|| dim_date     : date_key

    fact_order_items {
        string order_id
        int order_item_id
        string customer_id
        string product_id
        string seller_id
        date date_key
        double price
        double freight_value
    }
    dim_order {
        string order_id PK
        string order_status
        boolean is_late
        int delivery_delay_days
        int review_score
        double total_paid
        string main_payment_type
        int installments
    }
    dim_customer {
        string customer_id PK
        string customer_unique_id
        string state
    }
    dim_product {
        string product_id PK
        string category
    }
    dim_seller {
        string seller_id PK
        string state
    }
    dim_date {
        date date_key PK
        string year_month
        boolean is_weekend
    }
```

`dim_order` holds one review and one payment summary per order, so most dashboard questions don't need to touch the item level at all. `customer_rfm` sits beside the star: one row per real customer with recency, frequency, monetary value and a segment. `review_reasons` also sits beside it: one row per unhappy review with the complaint reason (more on that below).

All gold tables and columns have comments in Unity Catalog, so the descriptions show up in Catalog Explorer.

## Things the data got wrong (and what I did)

The Olist data looks clean until you join it. These are the issues that actually changed numbers:

- **One review, many orders.** The same `review_id` is attached to several orders, and some rows are exact duplicates. Silver keeps the latest answered version of each review per order; `dim_order` takes the latest review per order.
- **Geolocation multiplies rows.** There are about 1M points for about 19k zip prefixes. Joining customers to that directly would blow up every count. Silver collapses it to one row per prefix (average lat/long inside Brazil's bounding box, most common city spelling).
- **Zip codes lost their leading zeros** when the CSV was read as numbers. Padded back to 5 digits.
- **`customer_id` is per order, not per person.** Olist issues a new one on every order. Anything about returning customers uses `customer_unique_id`.
- **Category translation was incomplete.** Two Portuguese categories had no English name, and a few English names were misspelled (`home_confort`, `fashio_female_clothing`). Fixed in silver.
- **My own bug: `is_late`.** I first compared timestamps, so an order delivered on the due date at 3pm counted as late against an estimate of midnight. I only noticed because on-due-date orders were rating 4.03, almost the same as early ones. Switching to a date comparison moved late orders from 7,827 to 6,535.

## The job

The pipeline is a Lakeflow job defined in [`resources/olist_pipeline.job.yml`](resources/olist_pipeline.job.yml) and deployed as a bundle. Each SQL file is a task, and `depends_on` only waits for what a task actually reads. Here is a real run:

![Timeline of a full job run](docs/images/job_run_timeline.png)

A few things this shows:

- The 9 bronze loads run in parallel and take most of the time (20-60s each).
- Silver and gold tasks take 3-6 seconds each, and each one starts as soon as its own inputs are ready.
- `gold_review_reasons` only waits for the reviews, so it runs early. It takes 12 seconds because there were no new reviews to send to the model (see the next section).
- `gold_table_comments` runs last because `CREATE OR REPLACE TABLE` drops comments. It's slow (about 45s) because it's 65 separate `ALTER`/`COMMENT` statements.
- The whole rebuild takes about 2 minutes.

The warehouse is looked up by name instead of hard-coding its ID, and the job emails me on failure.

## Reading the complaints with an LLM

Stars tell you a customer is unhappy, not why. The why is in the text: 10,759 comments on 1-2 star reviews, in Portuguese, about 68 characters each. Nobody is going to read those by hand.

[`03_gold/review_reasons.sql`](03_gold/review_reasons.sql) sends each comment to Llama 3.3 70B with `ai_query`, from plain SQL. The model returns one reason from a fixed list of eight, plus an English translation. A fixed list matters: it turns free text into a column I can `GROUP BY` and chart.

How I checked it:

- **Wrote the prompt on 50 reviews.** I read every English translation and marked the label right or wrong. The first version got 47 of 50. Two of the misses were the same pattern: the customer complained about the product *and* the support, and the model picked support. The third mixed up "late" with "never arrived". Priority rules and sharper definitions fixed those.
- **Fixed temperature at 0**, so the same review always gets the same label, and any difference between two prompt versions comes from the prompt, not from chance.
- **Froze the prompt and tested it on 50 reviews it had never seen: 46 of 50 (92%).** The misses were rare or vague ("very bad!", "no longer interested"). With only 50 reviews the real accuracy is somewhere around 81-97%, so I treat the labels as estimates.
- **Checked the labels against the order data**, which the model never saw. Product complaints (wrong item, defective, not as described) were late only 3-4% of the time, below the platform's ~7%. Reviews labeled `late_delivery` were actually late 61% of the time. The labels line up with what happened.

I had also asked the model whether each review mentioned a delay, then dropped it. `dim_order` already knows which orders were late, and the model got confused by sentences like "my daughter was late". I don't ask the model for anything the data already knows.

Unlike every other table, this one is **incremental**: `CREATE TABLE IF NOT EXISTS` plus a `MERGE` that only sends reviews the table doesn't have yet. The first run took about 10 minutes, in batches. Every run since takes 12 seconds and calls the model zero times. Each row stores the model name and a `prompt_version`, so if the prompt changes I know exactly which rows to redo.

## What the data says

| Question | Answer |
|----------|--------|
| Do late deliveries hurt reviews? | A lot. On-time orders average 4.29 stars (6.6% one-star). Late ones average 2.27 (53.8% one-star). |
| How quickly? | The one-star share goes from 8.5% on the due date to 25.1% at 1-3 days late, and 69.8% at 8+ days. |
| Do customers come back? | Almost never: 97% ordered once. After a late first order the repeat rate is 2.54% vs 3.08% (z ≈ 2.4). That's a correlation; I can't show the delay caused it. |
| Which categories matter? | 18 of 74 make 81% of revenue. `office_furniture` has the worst reviews (3.64) without being unusually late, so the problem is probably the product. |
| How concentrated are sellers? | The top 10% of sellers bring 67.6% of revenue; the bottom half brings 3.2%. Big sellers aren't better or worse rated than small ones. |
| How do people pay? | Credit card on 75% of orders. With 10 installments, the average order is about 4x bigger (R$419 vs R$101), but the monthly payment stays around R$35-57. |
| Who are the valuable customers? | New and at-risk big spenders are 30% of customers and 55% of the money. Getting them to a second order is the obvious lever. |
| What do unhappy customers complain about? | Half (49%) is the product or the order itself: wrong or missing item 24%, defective 15%, not as described 11%. Delivery is 40%: never arrived 32%, late 8%. One complaint in four is a wrong or missing item, which is the seller's packing, not the courier. |
| Do "not received" complaints match the data? | Of 3,452 such orders, 954 were never delivered and 1,909 were reviewed before or around the delivery date. But 589 customers wrote "not received" 2+ days *after* the order was marked delivered. Those are candidates for lost parcels or false delivery scans: worth an audit, not proof. |

The queries are in [`04_analysis/`](04_analysis).

## Dashboard

Five pages with a shared date filter: overview, delivery and satisfaction, products and sellers, customers and payments, and why customers complain.

![Delivery and satisfaction page](docs/images/02_delivery_satisfaction.png)
![Products and sellers page](docs/images/03_products_sellers.png)
![Customers and payments page](docs/images/04_customers_payments.png)
![Why customers complain page](docs/images/05_why_customers_complain.png)

The last page also has a table of every unhappy review with its label, the English translation and the original Portuguese, so anyone can read the reviews and judge the model for themselves.

## Asking questions in plain English (Genie)

I set up a Genie agent on the gold tables, plus `silver.order_reviews` (the only link from `review_reasons` to orders). It has:

- **Instructions for the traps in this data:** count people with `customer_unique_id`, revenue is `SUM(price)` without freight, late rates only over delivered orders, and complaint reasons are LLM estimates.
- **Four example queries** for the calculations that are easy to get wrong.

Then I tested it with six questions I already knew the answers to. Five were right the first time. The sixth (lowest-rated category) named the right category but said 3.49 instead of 3.64: it averaged over review rows instead of once per order, so some orders counted more than once. One instruction and one example fixed it.

I saved the six questions as a benchmark, each with its ground-truth SQL, so any future change to the agent can be re-tested in one click. The latest run is 6 of 6:

![Genie benchmark run, 6 of 6 correct](docs/images/06_genie_benchmark.png)

## Running it yourself

1. Create a [Databricks Free Edition](https://docs.databricks.com/aws/en/getting-started/free-edition) workspace.
2. Run `00_setup/schemas_and_volume.sql` in the SQL editor.
3. Download the CSVs from [Kaggle](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) and upload them to `/Volumes/workspace/bronze/raw_files/`.
4. Add this repo as a Git folder (*Create → Git folder*).
5. In `databricks.yml`, change `workspace.host` to your own workspace URL. Then click **Deploy**, then run `olist_lakehouse_pipeline`. From a terminal:
   ```bash
   databricks bundle deploy -t dev
   databricks bundle run olist_pipeline -t dev
   ```
6. Open the `.lvdash.json` file and publish the dashboard.

The first run classifies about 10.8k reviews with the LLM and takes around 10 minutes longer. After that, runs take about 2 minutes. The Genie agent isn't in the repo yet, so it has to be set up by hand.

## What I'd change next

- **Incremental loads everywhere.** Apart from `review_reasons`, every run rebuilds every table with `CREATE OR REPLACE`. That's fine for a static dataset; with daily data I'd switch bronze to Auto Loader and silver/gold to `MERGE`.
- **Data quality checks in the job.** The issues above were found by me poking at the data. They should be assertions that fail the run (row counts, unique keys, no orphan foreign keys).
- **Batch the comments.** Putting them in the table DDL instead of 65 separate statements would remove most of that 45s step.
- **A bigger labeled sample for the LLM.** 50 holdout reviews leave a wide range on the accuracy. A few hundred labeled reviews would also show which reasons the model confuses with each other.
- **Keep the Genie agent in the repo.** Right now it's configured by hand. It can be exported as JSON and deployed with the bundle, like the job.
