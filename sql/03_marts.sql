-- 03_marts.sql: bảng phân tích, thứ tự phải giữ nguyên vì bảng sau đọc bảng trước (cell 28-41 của notebook)
create schema if not exists marts;

-- 1) fct_orders: một dòng một đơn hàng
drop table if exists marts.fct_orders cascade;
create table marts.fct_orders as
with items as (
    select order_id,
           sum(price)          as item_revenue,
           sum(freight_value)  as freight,
           count(*)            as n_items
    from staging.stg_order_items
    group by order_id
),
pay as (
    select order_id,
           sum(payment_value)          as payment_value,
           max(payment_installments)   as installments
    from staging.stg_order_payments
    group by order_id
)
select
    o.order_id,
    c.customer_unique_id,
    c.state                                   as customer_state,
    o.order_status,
    o.purchased_at,
    date_trunc('month', o.purchased_at)::date as purchase_month,
    o.delivered_at,
    o.estimated_delivery_at,
    o.has_items,
    o.is_canceled,
    o.is_delivered_valid,
    o.is_late,
    o.delivery_days,
    coalesce(i.item_revenue, 0)               as item_revenue,
    coalesce(i.freight, 0)                    as freight,
    coalesce(i.n_items, 0)                    as n_items,
    -- GMV tính mọi đơn có item, kể cả đơn hủy
    coalesce(i.item_revenue, 0)               as gmv,
    -- net revenue loại đơn hủy
    case when o.is_canceled then 0 else coalesce(i.item_revenue, 0) end as net_revenue,
    p.payment_value,
    p.installments,
    r.review_score,
    r.has_comment
from staging.stg_orders o
join staging.stg_customers c      on c.customer_id = o.customer_id
left join items i                 on i.order_id = o.order_id
left join pay p                   on p.order_id = o.order_id
left join staging.stg_order_reviews r on r.order_id = o.order_id;

-- 2) dim_customers: một dòng một khách thật (customer_unique_id), đọc từ fct_orders
drop table if exists marts.dim_customers cascade;
create table marts.dim_customers as
with agg as (
    select
        customer_unique_id,
        count(*)                                              as n_orders_all,
        count(*) filter (where has_items and not is_canceled) as n_orders,
        coalesce(sum(gmv), 0)                                 as gmv,
        coalesce(sum(net_revenue), 0)                         as net_revenue,
        min(purchased_at) filter (where has_items and not is_canceled) as first_order_at,
        max(purchased_at) filter (where has_items and not is_canceled) as last_order_at,
        round(avg(review_score), 2)                           as avg_review_score
    from marts.fct_orders
    group by customer_unique_id
),
latest_state as (
    select distinct on (customer_unique_id) customer_unique_id, customer_state
    from marts.fct_orders
    order by customer_unique_id, purchased_at desc
)
select
    a.*,
    (a.n_orders >= 1)                                   as is_buyer,
    l.customer_state,
    (a.n_orders >= 2)                                   as is_repeat_customer,
    date_trunc('month', a.first_order_at)::date         as cohort_month
from agg a
join latest_state l using (customer_unique_id);

-- 3) fct_order_items: một dòng một item, đọc từ fct_orders
drop table if exists marts.fct_order_items cascade;
create table marts.fct_order_items as
select
    i.order_id,
    i.order_item_id,
    i.product_id,
    i.seller_id,
    o.customer_unique_id,
    o.customer_state,
    s.state                                   as seller_state,
    coalesce(p.category, 'unknown')           as category,
    o.order_status,
    o.purchased_at,
    o.purchase_month,
    o.is_canceled,
    o.is_delivered_valid,
    o.is_late,
    o.delivery_days,
    o.review_score,
    i.price,
    i.freight_value
from staging.stg_order_items i
join marts.fct_orders o            on o.order_id = i.order_id
left join staging.stg_products p   on p.product_id = i.product_id
left join staging.stg_sellers s    on s.seller_id = i.seller_id;

-- 4) dim_sellers: đọc từ fct_order_items nên phải tạo sau cùng
drop table if exists marts.dim_sellers cascade;
create table marts.dim_sellers as
with seller_orders as (
    select
        seller_id,
        order_id,
        sum(price)                  as gmv,
        bool_or(is_canceled)        as is_canceled,
        bool_or(is_delivered_valid) as is_delivered_valid,
        bool_or(is_late)            as is_late,
        max(delivery_days)          as delivery_days,
        max(review_score)           as review_score
    from marts.fct_order_items
    group by seller_id, order_id
)
select
    s.seller_id,
    s.city,
    s.state,
    count(so.order_id)                                              as n_orders,
    count(so.order_id) filter (where not so.is_canceled)            as n_orders_net,
    coalesce(sum(so.gmv), 0)                                        as gmv,
    coalesce(sum(so.gmv) filter (where not so.is_canceled), 0)      as net_revenue,
    count(so.order_id) filter (where so.is_delivered_valid)         as n_delivered,
    count(so.order_id) filter (where so.is_late)                    as n_late,
    round(100.0 * count(so.order_id) filter (where so.is_late)
          / nullif(count(so.order_id) filter (where so.is_delivered_valid), 0), 2) as late_rate_pct,
    round(avg(so.delivery_days), 1)                                 as avg_delivery_days,
    round(avg(so.review_score), 2)                                  as avg_review_score
from staging.stg_sellers s
left join seller_orders so using (seller_id)
group by s.seller_id, s.city, s.state;

analyze;
