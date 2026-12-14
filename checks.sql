-- docker compose exec db psql -U olist -d olist -f /checks.sql   (hoặc dán vào psql)
select 'raw.orders' t, count(*) from raw.orders
union all select 'raw.order_items', count(*) from raw.order_items
union all select 'raw.order_reviews (record thật, mong đợi 99224)', count(*) from raw.order_reviews
union all select 'marts.fct_orders (mong đợi 99441)', count(*) from marts.fct_orders
union all select 'marts.dim_customers (mong đợi 96096)', count(*) from marts.dim_customers
union all select 'marts.fct_order_items (mong đợi 112650)', count(*) from marts.fct_order_items
union all select 'marts.dim_sellers (mong đợi 3095)', count(*) from marts.dim_sellers;

select round(sum(gmv)) as gmv_mong_doi_13_59M,
       round(100.0*avg(is_late::int),2) as late_rate_mong_doi_8_1,
       round(sum(gmv)/count(*) filter (where has_items),2) as aov_mong_doi_137_75
from marts.fct_orders;

select round(100.0*avg(is_repeat_customer::int) filter (where is_buyer),2) as repeat_rate_mong_doi_3_04
from marts.dim_customers;
