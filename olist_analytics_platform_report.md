# Project Report: Olist Analytics Platform

**Author:** [Your Name] &nbsp;|&nbsp; **Course / Organization:** [Fill in] &nbsp;|&nbsp; **Date:** [Fill in]

> An end-to-end e-commerce analytics platform built on the Olist dataset (Brazil, Jan 2017 – Aug 2018): featuring a PostgreSQL data warehouse, a shared semantic layer, an interactive Streamlit metric explorer, and a Power BI reporting setup—all containerized with Docker.

## Table of Contents

1. [Executive Summary](#1-executive-summary)
2. [Problem Statement & Objectives](#2-problem-statement--objectives)
3. [Dataset](#3-dataset)
4. [System Architecture](#4-system-architecture)
5. [Data Warehouse Design](#5-data-warehouse-design)
6. [Semantic Layer](#6-semantic-layer)
7. [Metric Explorer Application](#7-metric-explorer-application)
8. [Power BI Reporting](#8-power-bi-reporting)
9. [Key Analytical Findings](#9-key-analytical-findings)
10. [Validation & Testing](#10-validation--testing)
11. [Limitations](#11-limitations)
12. [Future Work](#12-future-work)
13. [Quickstart Guide](#13-quickstart-guide)
14. [Repository Structure](#14-repository-structure)

---

## 1. Executive Summary

This project transforms 9 raw, disconnected Olist CSV files into a reproducible analytics system that can be spun up with just three commands:

- **Three-Layer Data Warehouse** (`raw → staging → marts`) on PostgreSQL, built entirely in SQL.
- **Semantic Layer** (`metrics.yml`): 21 business metrics, each defined **once** and shared across all tools so numbers stay consistent across notebooks, the web app, and Power BI.
- **Streamlit Application**: Allows users to select metrics, group by dimensions (including dimensions from joined tables), filter by date range, view formatted tables and charts, inspect generated SQL, and export CSVs.
- **Power BI Integration**: Includes DAX measures, data modeling instructions, and a 4-page report layout.
- **Docker Compose**: Deploys both the database and the web application in a single command.

**Key Findings:** Business growth was driven by order volume and plateaued in early 2018; 97% of customers are one-time buyers; late deliveries are heavily concentrated by region and time period; and customer review scores drop sharply when orders arrive more than 3 days late (Section 9).

## 2. Problem Statement & Objectives

In many e-commerce companies, data is scattered across different tables and every report calculates metrics differently—for example, two teams might both report "revenue," while one includes canceled orders and the other excludes them. This project addresses three core goals:

1. **Standardize Data:** Transform raw files into clean analytical tables with clear primary keys and well-defined granularity (grain).
2. **Centralize Metric Definitions:** Maintain a single source of truth for formulas so every downstream tool reads the exact same business logic.
3. **Answer Core Business Questions:** Analyze revenue growth, customer retention, delivery performance, and customer satisfaction.

## 3. Dataset

The project uses the public *Brazilian E-Commerce Public Dataset by Olist* (from Kaggle), consisting of 9 CSV tables covering roughly 99,000 orders from 2016 to 2018. The analysis focuses on **January 2017 – August 2018**; records from 2016 and late 2018 are excluded due to sparse data.

| Source Table | Description |
|---|---|
| `orders` | Order details, status, key timestamps, and estimated delivery dates |
| `order_items` | Line-item details: product price, freight cost, and seller ID |
| `order_payments` | Payment methods and installment values per order |
| `order_reviews` | Customer review scores (1–5) and written comments |
| `customers` | Customer records (`customer_id` per order vs. `customer_unique_id` per person) |
| `sellers`, `products` | Seller profiles, product attributes, and product categories |
| `geolocation` | Latitude and longitude coordinates mapped by ZIP code prefix |
| `product_category_name_translation` | Portuguese-to-English translations for product categories |

> **Note:** Raw data is not committed to the repository. Download the dataset from Kaggle and place the files in `data/raw/`. Please check Kaggle's licensing terms before redistributing the data.

## 4. System Architecture

```mermaid
flowchart LR
    CSV[9 CSV Files<br/>data/raw] --> RAW
    subgraph PG[Postgres - Docker]
        RAW[raw] --> STG[staging] --> MARTS[marts] --> BI[bi: dim_date, views]
    end
    YML[metrics.yml<br/>semantic layer] --> APP
    MARTS --> APP[Streamlit<br/>Metric Explorer]
    YML -. matching definitions .-> PBI
    MARTS --> PBI[Power BI]
    BI --> PBI
```

Docker Compose orchestrates two services: `db` (PostgreSQL 16, which automatically builds the warehouse on first startup) and `app` (Streamlit). The Streamlit app connects using a restricted `copilot_ro` account with **read-only permissions** on the `marts` schema and a 10-second query timeout.

## 5. Data Warehouse Design

The warehouse is written in pure SQL inside the `sql/` directory and executes sequentially by filename when PostgreSQL initializes for the first time.

| File | Purpose |
|---|---|
| `01_raw.sql` | Exact structural replica of the 9 CSVs, loaded via `COPY` |
| `02_staging.sql` | Data type casting, text standardization, and business flags |
| `03_marts.sql` | Four core analytical fact and dimension tables |
| `04_bi.sql` | Date dimension table and two views tailored for Power BI |
| `05_readonly.sh` | Creates the read-only database user for the Streamlit app |

**Key Data Modeling Decisions**

- **Delivery Flags:** `is_delivered_valid` is true only when an order has a *delivered* status and a valid delivery timestamp. `is_late` is evaluated only for these valid orders (all other orders are set to `NULL` so `AVG()` naturally excludes invalid denominators).
- **GMV vs. Net Revenue:** Gross Merchandise Value (GMV) includes all orders containing items (even if later canceled), whereas Net Revenue excludes canceled orders. Both are modeled as separate columns and separate metrics.
- **Customer Identity:** Uses `customer_unique_id` (actual individuals) rather than `customer_id` (which generates a new ID per order), preventing inaccurate repeat-purchase calculations.
- **Product Categories:** Missing English translations were manually added for two categories, while remaining unmapped items are labeled `unknown` (accounting for 1.4% of order line items).
- **Reviews:** Aggregated to one row per order (averaging scores) because a single order can receive multiple reviews.
- **Geolocation:** Averaged by ZIP code prefix, as the source table maps multiple coordinate points to the same prefix.

**Analytical Tables (`marts`)**

| Table | Granularity (1 row =) | Notes |
|---|---|---|
| `fct_orders` | One order | Revenue, freight cost, payments, review score, delivery flags |
| `fct_order_items` | One item within an order | Product category, seller state, and customer state |
| `dim_customers` | One unique customer | Order count, acquisition cohort, repeat-buyer flag |
| `dim_sellers` | One seller | Order count, late delivery rate, average review score |
| `dim_date` | One calendar day | Supports time-intelligence comparisons in Power BI |

## 6. Semantic Layer

`metrics.yml` serves as the single source of truth for metric logic. The `compile_metrics()` function in `helpers.py` takes user inputs (selected metrics, grouping dimensions, and date range) and dynamically compiles valid SQL queries.

**21 Metrics by Model**

| Model | Metrics |
|---|---|
| Orders (`fct_orders`) | GMV, Net Revenue, Total Orders, Net Orders, AOV (Average Order Value), Freight Ratio, Cancellation Rate, Late Delivery Rate, Delivered Orders, Avg. Delivery Days, Avg. Review Score |
| Order Items (`fct_order_items`) | Item GMV, Items Sold, plus 4 order-level metrics: Orders, Delivered Orders, Late Delivery Rate, Avg. Review Score |
| Customers (`dim_customers`) | Total Buyers, Repeat Purchase Rate |
| Sellers (`dim_sellers`) | Total Sellers, Seller Late Rate |

**Cross-Model Joins:** Models can *borrow dimensions* from related models via `joins` configurations. Only **many-to-one** joins are permitted (ensuring the joined table has at most one matching row per key), which guarantees that joins never duplicate rows or inflate totals. This enables queries like GMV by customer acquisition cohort or item revenue by seller city.

**Order-Level Metrics on Item Tables:** Review scores are recorded at the order level, while product categories live at the item level—and one order can contain multiple items. Taking a simple average across item rows would overcount multi-item orders. Metrics tagged with `weight_key: order_id` assign each row a weight of `1 / (number of rows sharing that order_id within the group)` so every order is counted **exactly once** per group. For example, in unit testing an order with two items in the same category, a naive item-level average yielded 2.80, whereas the weighted calculation yielded 2.75—matching the true manual calculation.

## 7. Metric Explorer Application

The Streamlit web app (`app.py`) reads directly from `metrics.yml`, meaning any newly added metric or dimension automatically appears in the UI. Users can:

- Choose a base data model (Orders, Order Items, Customers, or Sellers).
- Select one or more metrics and group by one or more dimensions (joined dimensions are clearly labeled with their source table).
- Filter by date range, customize sorting, and limit row counts.
- View KPI summary cards, formatted data tables, interactive charts (line charts for monthly trends, bar charts for categorical dimensions), metric definitions, the **generated SQL query** for transparency, and a CSV download button.

<!-- Uncomment once images are added to docs/images/
![Overview](images/app_overview.png)
![Category Join](images/app_category_join.png)
-->

## 8. Power BI Reporting

The `powerbi/` folder contains PostgreSQL connection queries, a DAX measures file mapped 1-to-1 with `metrics.yml` (plus YoY, MoM, and cohort retention measures), relationship setup instructions, a reference validation table, and a 4-page report blueprint aligned with the analysis: **Overview, Delivery Performance, Customer Experience, and Customer Retention**. The repository **does not include a `.pbix` file**; users build the report following the guide and verify four headline KPI cards (GMV, Late Rate, AOV, Repeat Rate) against the reference table.

## 9. Key Analytical Findings

The figures below are sourced from `INSIGHTS.md` (generated via analytical notebooks; currency is Brazilian Real, BRL). Overall baseline: **13.59M GMV, 98,666 orders with items, and 137.75 AOV**.

### 9.1 Growth Was Volume-Driven and Plateaued in Early 2018
- Year-over-year comparisons (Jan–Aug) show GMV and order volume both grew by ~137%, while AOV remained flat (~137 BRL)—proving growth came from **more orders**, not larger basket sizes.
- Monthly orders grew from 789 (Jan 2017) to 6,452 (Aug 2018). Starting in Jan 2018, monthly GMV leveled off between 0.85M and 1.0M BRL.
- Black Friday (Nov 24, 2017) generated 1,176 orders and 152,654 BRL in GMV in a single day (~5.7x a normal day and 15% of November's total GMV), followed by a 26.4% drop in December. Consequently, **November 2017 should not be used as a standard baseline**.
- 18 out of 74 categories drive 80% of GMV, with the largest category (`health_beauty`) accounting for just 9.3%—indicating healthy revenue diversification across categories.

### 9.2 Customer Retention Is Very Low
- 97% of buyers purchased only once (3.04% repeat purchase rate); 94.4% of net revenue comes from one-time buyers.
- Month-1 retention sits at just 0.48%, hovering between 0.2% and 0.35% in subsequent months.
- Repeat buyers (2,887 customers) spend ~260 BRL on average compared to ~138 BRL for one-time buyers, yet represent only 5.6% of total revenue. The top 10% of customers generate 41.1% of net revenue.

### 9.3 Late Deliveries Are Concentrated by Time and Region
- The overall late delivery rate is 8.1%, but just three months (Nov 2017, Feb 2018, and Mar 2018) account for ~46% of all late orders.
- Late rates vary widely by state: SP (5.9%), MG (5.6%), and PR (5.0%) perform well compared to AL (23.9%), MA (19.7%), PI (16.0%), and CE (15.3%). RJ recorded 12,350 orders with a 13.5% late rate; combined, SP and RJ account for ~52% of all late deliveries.
- Late rates are partly an **estimation accuracy issue**: Amazonas (AM) has the longest average shipping time (26.4 days) yet only a 4.1% late rate because delivery estimates are padded accordingly.

### 9.4 Customers Heavily Penalize Delays Beyond 3 Days

| Delivery Timeliness | Avg. Review Score |
|---|---|
| On Time | 4.29 |
| 1–3 Days Late | 3.77 |
| 4–7 Days Late | 2.32 |
| 8–14 Days Late | 1.75 |
| 15+ Days Late | 1.71 |

Overall, on-time orders average **4.29** stars versus **2.57** for late orders. Notably, 65.6% of reviewed late orders were delayed by 4 or more days—making this the highest-leverage area for intervention. The lowest-rated categories are `office_furniture` (3.49) and `fixed_telephony` (3.71).

### 9.5 Actionable Recommendations
1. **Target Delays Over 3 Days:** Proactively notify customers and offer compensation or vouchers once an order passes 3 days overdue.
2. **Calibrate Regional Delivery Estimates:** Adjust estimated delivery windows for North/Northeast states and RJ to set realistic expectations, and scale logistics capacity ahead of major sales events.
3. **Time Second-Purchase Incentives:** Trigger retention campaigns within the first few weeks post-delivery, excluding customers whose first order arrived late.
4. **Enforce Seller SLAs:** Audit underperforming sellers using strict shipping-time Service Level Agreements (SLAs).

## 10. Validation & Testing

- **End-to-End Reconciliation:** After building via Docker, `checks.sql` confirms that warehouse totals match notebook outputs (order counts, GMV, late rate, repeat rate, and AOV).
- **Semantic Layer Regression Testing:** Verified across five test cases that adding cross-model join capabilities produces **identical SQL** for legacy single-table queries.
- **Join & Weighting Unit Tests:** Tested on a synthetic mini-database against manual SQL queries to confirm that order-level metrics, many-to-one joins, and post-join GMV sums match exact expected values without row duplication. Two bugs were caught and fixed during testing: YAML parsing the `on` keyword as a boolean (`True`), and table rebuilds failing due to dependent BI views.
- **Untested Scope:** DAX measures have not been automatically executed (must be manually verified against the reference table in `powerbi/README.md`), and weighted order-level metrics have only been validated on the test database rather than reconciled across the full Olist dataset.

## 11. Limitations

- **Correlation vs. Causation:** The link between late deliveries and poor reviews is strong, but observational rather than experimental; reviews also only capture customers who chose to respond.
- **Single-Model Metric Queries:** Each query can only pull metrics from one base model at a time, supporting single-hop, many-to-one joins.
- **Postgres-Specific SQL & Manual DAX Sync:** Metric formulas use PostgreSQL syntax and would require translation for other warehouses; Power BI DAX formulas are manually mirrored rather than auto-generated.
- **Static Time Boundaries:** `dim_date` and cohort matrices are hardcoded to Olist's historical window (ending in August 2018).
- **Small Sample Sizes in Sub-Analyses:** Month-12 retention relies on only 8 small cohorts, and seller rankings evaluate sellers with 30–96 orders.
- **Governance:** Lacks role-based access control (RBAC) per user and metric version history outside of Git commits.

## 12. Future Work

- **Late Delivery Prediction:** Train a LightGBM classifier using time-based train/test splits to flag high-risk orders at checkout for proactive customer communication.
- **Review Text NLP:** Analyze Portuguese review comments to separate logistics complaints from product quality issues.
- **Natural Language Querying:** Add an LLM interface on top of the semantic layer where the model selects metrics and dimensions while `metrics.yml` continues to compile safe, deterministic SQL.
- **Open Analytical Questions:** Investigate whether customers who experience a late first delivery have lower repeat purchase rates, and pinpoint the exact states and sellers driving the Feb–Mar 2018 delay spike.
- **Pipeline Automation:** Schedule automated warehouse rebuilds, Power BI dataset refreshes, and automated data quality checks.

## 13. Quickstart Guide

**Prerequisites:** Docker Desktop installed and the 9 Olist CSV files placed in `data/raw/`.

```bash
cp .env.example .env            # Windows: copy .env.example .env
docker compose up -d --build
```

- **Open the Web App:** Navigate to `http://localhost:8501`.
- **Verify Warehouse Data:** Run `docker compose exec db psql -U olist -d olist -f /checks.sql` (expected output: 99,441 orders, GMV ≈ 13.59M, late rate ≈ 8.1%, repeat rate ≈ 3.04%).
- **Rebuild Warehouse (Keep Volume):** `powershell -ExecutionPolicy Bypass -File scripts\rebuild.ps1`
- **Full Reset (Wipe Data & Reinitialize):** `docker compose down -v && docker compose up -d`

## 14. Repository Structure

```
├── docker-compose.yml  Dockerfile  requirements.txt  .env.example
├── app.py              Streamlit web application
├── helpers.py          Database connection, compile_metrics, number formatting
├── metrics.yml         Semantic layer (single source of truth for metrics)
├── sql/                01_raw  02_staging  03_marts  04_bi  05_readonly
├── scripts/            rebuild.ps1
├── powerbi/            measures.dax  connect.pq  README.md
├── notebook/           01_explore_raw  02_warehouse  03_semantic_layer  04_analysis
├── docs/               REPORT.md (this report)
├── INSIGHTS.md         Summary of analytical findings
└── checks.sql          Data validation queries
```