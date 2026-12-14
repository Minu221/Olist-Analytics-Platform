-- 04_bi.sql: bảng/view phục vụ Power BI (chạy sau marts, trước khi cấp quyền ở 05_readonly.sh)

-- 1) Bảng ngày: để Power BI dùng time intelligence (YoY, MoM). Phủ 2017-2018.
drop table if exists marts.dim_date;
create table marts.dim_date as
select
    d::date                              as date,
    date_trunc('month', d)::date         as month_start,
    extract(year  from d)::int           as year,
    extract(month from d)::int           as month_num,
    to_char(d, 'YYYY-MM')                as year_month,
    extract(isodow from d)::int          as iso_weekday,
    to_char(d, 'Dy')                     as weekday_name
from generate_series('2017-01-01'::date, '2018-12-31'::date, interval '1 day') as d;

-- 2) fct_orders + cột phục vụ báo cáo. Trong Power BI import view này rồi đặt tên bảng là fct_orders.
--    Cách chia delay_bucket giống cell 25 của 04_analysis.ipynb.
drop view if exists marts.vw_orders_bi;
create view marts.vw_orders_bi as
select
    o.*,
    o.purchased_at::date as purchase_date,
    case when o.is_late
         then round((extract(epoch from (o.delivered_at - o.estimated_delivery_at)) / 86400.0)::numeric, 2)
    end as days_late,
    case when o.is_delivered_valid then
        case when not o.is_late                                                   then '0 on time'
             when o.delivered_at - o.estimated_delivery_at <= interval '3 days'   then '1 late 1-3 days'
             when o.delivered_at - o.estimated_delivery_at <= interval '7 days'   then '2 late 4-7 days'
             when o.delivered_at - o.estimated_delivery_at <= interval '14 days'  then '3 late 8-14 days'
             else '4 late 15+ days'
        end
    end as delay_bucket
from marts.fct_orders o;

-- 3) Ma trận giữ chân khách theo cohort (giống cell 10-11 của 04_analysis.ipynb).
--    Chỉ gồm các ô đã quan sát được (months_since <= số tháng từ cohort đến 2018-08); ô không có ai quay lại = 0.
drop view if exists marts.vw_cohort_retention;
create view marts.vw_cohort_retention as
with real_orders as (
    select customer_unique_id, purchase_month
    from marts.fct_orders
    where has_items and not is_canceled
      and purchase_month <= '2018-08-01'
),
counts as (
    select d.cohort_month,
           (extract(year  from age(o.purchase_month, d.cohort_month)) * 12
          + extract(month from age(o.purchase_month, d.cohort_month)))::int as months_since,
           count(distinct o.customer_unique_id) as customers
    from real_orders o
    join marts.dim_customers d using (customer_unique_id)
    where d.cohort_month between '2017-01-01' and '2018-08-01'
    group by 1, 2
),
cohorts as (
    select cohort_month,
           (extract(year  from age('2018-08-01'::date, cohort_month)) * 12
          + extract(month from age('2018-08-01'::date, cohort_month)))::int as observed_months
    from (select distinct cohort_month from counts) c
),
grid as (
    select c.cohort_month, k as months_since
    from cohorts c, generate_series(0, c.observed_months) as k
)
select
    g.cohort_month,
    g.months_since,
    coalesce(n.customers, 0)                                          as customers,
    max(n.customers) filter (where g.months_since = 0)
        over (partition by g.cohort_month)                            as cohort_size
from grid g
left join counts n using (cohort_month, months_since);
