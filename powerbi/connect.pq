// Power BI Desktop > Get data > PostgreSQL database (Import). Server localhost:5433, database olist,
// đăng nhập kiểu Database: copilot_ro / RO_PASSWORD. Chọn các mục dưới đây trong schema marts,
// rồi ĐỔI TÊN query trong Power Query như cột "Tên trong Power BI" để measure DAX chạy đúng.
//
//   Mục trong Postgres        | Tên trong Power BI
//   --------------------------+--------------------
//   vw_orders_bi              | fct_orders
//   fct_order_items           | fct_order_items
//   dim_customers             | dim_customers
//   dim_sellers               | dim_sellers
//   dim_date                  | dim_date
//   vw_cohort_retention       | cohort_retention
//
// Ví dụ một query (Advanced editor):
let
    Source = PostgreSQL.Database("localhost:5433", "olist"),
    Data   = Source{[Schema = "marts", Item = "vw_orders_bi"]}[Data]
in
    Data
