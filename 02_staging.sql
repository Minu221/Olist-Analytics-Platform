-- 02_staging.sql: ép kiểu và làm sạch, mỗi bảng nguồn một bảng staging (cell 8-25 của notebook)
create schema if not exists staging;

drop table if exists staging.stg_orders;
create table staging.stg_orders as
with typed as (
    select
        order_id,
        customer_id,
        order_status,
        order_purchase_timestamp::timestamp          as purchased_at,
        order_approved_at::timestamp                 as approved_at,
        order_delivered_carrier_date::timestamp      as shipped_at,
        order_delivered_customer_date::timestamp     as delivered_at,
        order_estimated_delivery_date::timestamp     as estimated_delivery_at
    from raw.orders
)
select
    t.*,
    exists (select 1 from raw.order_items i where i.order_id = t.order_id) as has_items,
    (t.order_status = 'canceled')                                          as is_canceled,
    (t.order_status = 'delivered' and t.delivered_at is not null)          as is_delivered_valid,
    case when t.order_status = 'delivered' and t.delivered_at is not null
         then t.delivered_at > t.estimated_delivery_at end                 as is_late,
    case when t.order_status = 'delivered' and t.delivered_at is not null
         then round(extract(epoch from (t.delivered_at - t.purchased_at)) / 86400.0, 1) end as delivery_days
from typed t;

drop table if exists staging.stg_order_reviews;
create table staging.stg_order_reviews as
select
    order_id,
    round(avg(review_score), 2)                  as review_score,
    count(*)                                     as n_reviews,
    bool_or(review_comment_message is not null)  as has_comment
from raw.order_reviews
group by order_id;

drop table if exists staging.stg_customers;
create table staging.stg_customers as
select
    customer_id,
    customer_unique_id,
    customer_zip_code_prefix::int   as zip_prefix,
    initcap(customer_city)          as city,
    upper(customer_state)           as state
from raw.customers;

drop table if exists staging.stg_order_items;
create table staging.stg_order_items as
select
    order_id,
    order_item_id::int               as order_item_id,
    product_id,
    seller_id,
    shipping_limit_date::timestamp   as shipping_limit_at,
    price::numeric(12,2)             as price,
    freight_value::numeric(12,2)     as freight_value
from raw.order_items;

drop table if exists staging.stg_products;
create table staging.stg_products as
with translation as (
    select product_category_name, product_category_name_english
    from raw.product_category_name_translation
    union all
    select 'pc_gamer', 'pc_gamer'
    union all
    select 'portateis_cozinha_e_preparadores_de_alimentos', 'portable_kitchen_food_preparers'
)
select
    p.product_id,
    p.product_category_name                              as category_pt,
    coalesce(t.product_category_name_english, 'unknown') as category,
    p.product_name_lenght::int                           as name_length,
    p.product_description_lenght::int                    as description_length,
    p.product_photos_qty::int                            as photos_qty,
    p.product_weight_g::numeric                          as weight_g,
    p.product_length_cm::numeric                         as length_cm,
    p.product_height_cm::numeric                         as height_cm,
    p.product_width_cm::numeric                          as width_cm
from raw.products p
left join translation t on t.product_category_name = p.product_category_name;

drop table if exists staging.stg_geolocation;
create table staging.stg_geolocation as
select
    geolocation_zip_code_prefix::int   as zip_prefix,
    avg(geolocation_lat)               as lat,
    avg(geolocation_lng)               as lng
from raw.geolocation
group by geolocation_zip_code_prefix;

drop table if exists staging.stg_order_payments;
create table staging.stg_order_payments as
select
    order_id,
    payment_sequential::int        as payment_sequential,
    payment_type,
    payment_installments::int      as payment_installments,
    payment_value::numeric(12,2)   as payment_value
from raw.order_payments;

drop table if exists staging.stg_sellers;
create table staging.stg_sellers as
select
    seller_id,
    seller_zip_code_prefix::int   as zip_prefix,
    initcap(seller_city)          as city,
    upper(seller_state)           as state
from raw.sellers;
