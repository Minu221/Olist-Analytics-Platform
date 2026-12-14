"""Olist Metrics Explorer: chế độ thủ công, không cần LLM hay API key.
Mọi công thức nằm trong metrics.yml; app chỉ chọn metric/dimension/bộ lọc rồi nhờ compile_metrics() sinh SQL.
"""
from datetime import timedelta

import pandas as pd
import streamlit as st

from helpers import semantic, compile_metrics, query, fmt, available_dimensions

st.set_page_config(page_title="Olist Metrics Explorer", layout="wide")
st.title("Olist Metrics Explorer")
st.caption("Chọn metric và cách nhóm ở thanh bên. Công thức được định nghĩa một lần trong metrics.yml; có thể nhóm theo cả chiều của bảng liên kết (ví dụ danh mục, bang người bán).")

metrics = semantic["metrics"]
models = semantic["models"]

MODEL_LABELS = {
    "fct_orders": "Đơn hàng (fct_orders)",
    "fct_order_items": "Sản phẩm trong đơn (fct_order_items)",
    "dim_customers": "Khách hàng (dim_customers)",
    "dim_sellers": "Người bán (dim_sellers)",
}


@st.cache_data(ttl=600, show_spinner=False)
def run(sql: str) -> pd.DataFrame:
    return query(sql)


# ---------------- Thanh bên: điều khiển ----------------
with st.sidebar:
    st.header("Truy vấn")

    model_name = st.radio(
        "Nguồn dữ liệu", list(models), format_func=lambda m: MODEL_LABELS.get(m, m),
        help="Các metric trong một truy vấn phải cùng một nguồn.",
    )
    model_metrics = [k for k, v in metrics.items() if v["model"] == model_name]
    chosen_metrics = st.multiselect(
        "Metric", model_metrics, default=model_metrics[:1],
        format_func=lambda k: metrics[k]["label"],
    )

    dim_info = available_dimensions(model_name)
    group_by = st.multiselect(
        "Nhóm theo", list(dim_info),
        format_func=lambda d: d if dim_info[d]["source"] == model_name else f"{d}  (từ {dim_info[d]['source']})",
        help="Chiều lấy từ bảng khác được nối nhiều-một nên không làm nhân đôi số liệu.")

    has_time = bool(models[model_name].get("time_column"))
    use_dates = st.checkbox("Lọc theo ngày", value=False, disabled=not has_time)
    date_from = date_to = None
    if use_dates:
        c1, c2 = st.columns(2)
        d1 = c1.date_input("Từ", value=pd.Timestamp("2017-01-01"))
        d2 = c2.date_input("Đến (gồm)", value=pd.Timestamp("2018-08-31"))
        date_from = d1.isoformat()
        date_to = (d2 + timedelta(days=1)).isoformat()   # compile_metrics dùng "<" nên cộng thêm 1 ngày
        st.caption(f"Cột thời gian: `{models[model_name]['time_column']}`")

    order_by = None
    if group_by:
        order_cols = group_by + chosen_metrics
        oc1, oc2 = st.columns([2, 1])
        order_col = oc1.selectbox("Sắp xếp theo", order_cols)
        order_dir = oc2.selectbox("Chiều", ["asc", "desc"])
        order_by = f"{order_col} {order_dir}"

    limit = st.number_input("Số dòng tối đa", min_value=1, max_value=5000, value=100, step=50) if group_by else None

# ---------------- Kết quả ----------------
if not chosen_metrics:
    st.info("Chọn ít nhất một metric ở thanh bên.")
    st.stop()

with st.expander("Định nghĩa metric đang chọn", expanded=False):
    for m in chosen_metrics:
        st.markdown(f"**{metrics[m]['label']}**: {metrics[m]['description']}")
        st.code(metrics[m]["sql"], language="sql")

try:
    sql = compile_metrics(chosen_metrics, group_by=group_by, date_from=date_from,
                          date_to=date_to, order_by=order_by, limit=limit)
    df = run(sql)
except Exception as e:
    st.error(f"Không chạy được truy vấn: {e}")
    st.stop()

if df.empty:
    st.warning("Truy vấn không trả về dòng nào. Thử mở rộng khoảng ngày.")
    st.stop()

# Không nhóm: hiện thẻ KPI
if not group_by:
    cols = st.columns(len(chosen_metrics))
    for col, m in zip(cols, chosen_metrics):
        col.metric(metrics[m]["label"], fmt(m, df[m].iloc[0]))
else:
    # Biểu đồ: chỉ vẽ khi nhóm theo đúng 1 dimension
    if len(group_by) == 1:
        plot_metric = chosen_metrics[0]
        if len(chosen_metrics) > 1:
            plot_metric = st.selectbox("Metric để vẽ biểu đồ", chosen_metrics,
                                       format_func=lambda k: metrics[k]["label"])
        chart_df = df[[group_by[0], plot_metric]].set_index(group_by[0])
        if group_by[0] in ("month", "cohort_month"):
            st.line_chart(chart_df)
        else:
            st.bar_chart(chart_df)
    else:
        st.caption("Nhóm theo 2 dimension trở lên: chỉ hiện bảng.")

    # Bảng hiển thị đã định dạng (giữ df gốc cho tải CSV)
    shown = df.copy()
    for m in chosen_metrics:
        shown[m] = df[m].map(lambda v, m=m: fmt(m, v))
    shown = shown.rename(columns={m: metrics[m]["label"] for m in chosen_metrics})
    st.dataframe(shown, width="stretch", hide_index=True)

    st.download_button("Tải CSV", df.to_csv(index=False).encode("utf-8"),
                       file_name="olist_query.csv", mime="text/csv")

with st.expander("SQL đã sinh"):
    st.code(sql, language="sql")
