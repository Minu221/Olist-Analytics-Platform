# Power BI cho Olist

## 0. Cập nhật database đang chạy (làm một lần)
Trong thư mục `sql/` của bạn: **xóa `04_readonly.sh`**, thêm `04_bi.sql` và `05_readonly.sh` (file mới). Nếu để lại cả hai
script tạo user thì lần dựng sạch sau sẽ lỗi vì tạo `copilot_ro` hai lần. Rồi áp dụng cho database hiện tại (không mất dữ liệu):
```
docker compose exec -T db psql -v ON_ERROR_STOP=1 -U olist -d olist -f /docker-entrypoint-initdb.d/04_bi.sql
docker compose exec -T db psql -U olist -d olist -c "grant select on all tables in schema marts to copilot_ro;"
```
Lệnh đầu tạo `marts.dim_date`, view `vw_orders_bi` và `vw_cohort_retention`. Lệnh sau cấp quyền đọc cho user của Power BI.

## 1. Kết nối
Power BI Desktop > Get data > PostgreSQL database: server `localhost:5433`, database `olist`, chế độ **Import**,
đăng nhập tab **Database** (user `copilot_ro`, mật khẩu `ro` hoặc RO_PASSWORD của bạn). Chọn 6 mục trong schema `marts`
rồi **đổi tên** trong Power Query đúng như bảng ở `connect.pq` (quan trọng nhất: `vw_orders_bi` đổi thành `fct_orders`).
- Báo thiếu Npgsql: cài theo hướng dẫn trên màn hình rồi mở lại. Báo lỗi SSL: bỏ chọn "Encrypt connections".

## 2. Mô hình (Model view)
Quan hệ nhiều-một, một chiều:
| Từ (nhiều) | Đến (một) |
|---|---|
| fct_orders[purchase_date] | dim_date[date] |
| fct_orders[customer_unique_id] | dim_customers[customer_unique_id] |
| fct_order_items[order_id] | fct_orders[order_id] |
| fct_order_items[seller_id] | dim_sellers[seller_id] |

Đặt `dim_date` là **Mark as date table** (cột `date`). `cohort_retention` đứng riêng, không cần quan hệ.
Sắp xếp `dim_date[year_month]` không cần vì chuỗi `YYYY-MM` đã tự đúng thứ tự.

## 3. Measure
Dán toàn bộ `measures.dax` (Modeling > New measure, hoặc dùng Tabular Editor nếu bạn có). Định dạng phần trăm cho
Late Rate, Cancel Rate, Repeat Rate, Freight Ratio, Retention %, GMV YoY %, GMV MoM %, Late 4+ Days Share.

## 4. Đối chiếu trước khi dựng biểu đồ
Tạo thẻ (card) và so với bảng này; lệch thì sai ở quan hệ hoặc tên bảng, không phải do dữ liệu.
| Thẻ | Mong đợi |
|---|---|
| GMV | ~13.59M |
| Orders | 98,666 |
| AOV | ~137.75 |
| Late Rate | ~8.1% (7,826 / 96,470) |
| Repeat Rate | ~3.04% |
| Avg Review Score theo delay_bucket | 4.29 / 3.77 / 2.32 / 1.75 / 1.71 |
| Retention % tháng 1 (tổng các cohort quan sát được) | ~0.48% |

## 5. Bố cục báo cáo gợi ý (4 trang, bám theo INSIGHTS.md)
1. **Tổng quan**: thẻ GMV, Orders, AOV, Late Rate, Repeat Rate, Avg Review Score; đường GMV theo `dim_date[year_month]`
   (thấy rõ đỉnh Black Friday 11/2017 và đi ngang từ 1/2018); cột GMV YoY %; cột GMV theo `category` (top 18, bộ lọc Top N);
   slicer năm và `customer_state`.
2. **Giao hàng**: cột Late Rate theo `customer_state` (sắp giảm dần: AL, MA, PI, CE đứng đầu); đường Late Rate theo tháng
   (nhô ở 11/2017, 2/2018, 3/2018); bảng seller từ `dim_sellers` lọc `n_delivered >= 30`, sắp theo `late_rate_pct`.
3. **Trải nghiệm**: cột Avg Review Score theo `delay_bucket` (đây là hình quan trọng nhất của câu chuyện); thẻ Late 4+ Days Share;
   cột Avg Review Score theo `category` (lọc đơn >= 200).
4. **Khách hàng**: Matrix `cohort_month` x `months_since` với Retention % (tắt tổng cột, tô màu theo giá trị);
   thẻ Buyers, Repeat Rate; cột Repeat Rate theo `customer_state` từ `dim_customers`.

## 6. Tự động hóa
- **Dữ liệu nguồn đổi** (thay CSV trong `data/raw`, hoặc sửa SQL): chạy `scripts\rebuild.ps1` (dựng lại raw → staging → marts → bi,
  rồi cấp lại quyền). Sau đó bấm Refresh trong Power BI.
- **Làm mới theo lịch** cần đăng báo cáo lên Power BI Service cùng On-premises data gateway cài trên máy này (vì Postgres chỉ ở localhost).
  Giấy phép cần thiết tùy tài khoản của bạn; bản Desktop chỉ làm mới bằng tay.
