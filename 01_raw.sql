-- 01_raw.sql: bản sao nguyên trạng của 9 file CSV (tương ứng cell 3-4 của 02_warehouse.ipynb)
-- CSV được mount vào container tại /data (xem docker-compose.yml).
-- COPY đọc theo VỊ TRÍ cột, nên thứ tự cột dưới đây phải khớp thứ tự cột trong file CSV.
-- Cột thời gian giữ dạng text, staging sẽ ép kiểu (giống notebook, vì pandas đọc chúng là chuỗi).

create schema if not exists raw;

drop table if exists raw.orders;
create table raw.orders (
    order_id text, customer_id text, order_status text,
    order_purchase_timestamp text, order_approved_at text,
    order_delivered_carrier_date text, order_delivered_customer_date text,
    order_estimated_delivery_date text
);

drop table if exists raw.order_items;
create table raw.order_items (
    order_id text, order_item_id integer, product_id text, seller_id text,
    shipping_limit_date text, price numeric, freight_value numeric
);

drop table if exists raw.order_payments;
create table raw.order_payments (
    order_id text, payment_sequential integer, payment_type text,
    payment_installments integer, payment_value numeric
);

drop table if exists raw.order_reviews;
create table raw.order_reviews (
    review_id text, order_id text, review_score integer,
    review_comment_title text, review_comment_message text,
    review_creation_date text, review_answer_timestamp text
);

drop table if exists raw.customers;
create table raw.customers (
    customer_id text, customer_unique_id text, customer_zip_code_prefix text,
    customer_city text, customer_state text
);

drop table if exists raw.sellers;
create table raw.sellers (
    seller_id text, seller_zip_code_prefix text, seller_city text, seller_state text
);

drop table if exists raw.products;
create table raw.products (
    product_id text, product_category_name text,
    product_name_lenght numeric, product_description_lenght numeric,   -- "lenght" là lỗi chính tả của nguồn
    product_photos_qty numeric, product_weight_g numeric,
    product_length_cm numeric, product_height_cm numeric, product_width_cm numeric
);

drop table if exists raw.geolocation;
create table raw.geolocation (
    geolocation_zip_code_prefix text, geolocation_lat double precision,
    geolocation_lng double precision, geolocation_city text, geolocation_state text
);

drop table if exists raw.product_category_name_translation;
create table raw.product_category_name_translation (
    product_category_name text, product_category_name_english text
);

-- CSV mode xử lý đúng xuống dòng nằm trong ô (comment của order_reviews).
copy raw.orders                            from '/data/olist_orders_dataset.csv'               with (format csv, header true, encoding 'UTF8');
copy raw.order_items                       from '/data/olist_order_items_dataset.csv'          with (format csv, header true, encoding 'UTF8');
copy raw.order_payments                    from '/data/olist_order_payments_dataset.csv'       with (format csv, header true, encoding 'UTF8');
copy raw.order_reviews                     from '/data/olist_order_reviews_dataset.csv'        with (format csv, header true, encoding 'UTF8');
copy raw.customers                         from '/data/olist_customers_dataset.csv'            with (format csv, header true, encoding 'UTF8');
copy raw.sellers                           from '/data/olist_sellers_dataset.csv'              with (format csv, header true, encoding 'UTF8');
copy raw.products                          from '/data/olist_products_dataset.csv'             with (format csv, header true, encoding 'UTF8');
copy raw.geolocation                       from '/data/olist_geolocation_dataset.csv'          with (format csv, header true, encoding 'UTF8');
copy raw.product_category_name_translation from '/data/product_category_name_translation.csv'  with (format csv, header true, encoding 'UTF8');
