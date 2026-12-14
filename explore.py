import pandas as pd
from pathlib import Path

RAW = Path("data/raw")
files = sorted(RAW.glob("*.csv"))

for f in files:
    df = pd.read_csv(f)
    print("=" * 40)
    print(f.name, "->", df.shape[0], "rows,", df.shape[1], "columns")
    print(df.head(5).to_string())
    nulls = df.isnull().sum()
    print("\nColumns with null values:\n", nulls[nulls > 0].to_string() or "None")

orders    = pd.read_csv(RAW/"olist_orders_dataset.csv")
customers = pd.read_csv(RAW/"olist_customers_dataset.csv")
reviews   = pd.read_csv(RAW/"olist_order_reviews_dataset.csv")
items     = pd.read_csv(RAW/"olist_order_items_dataset.csv")

print("Have any duplicate customer_ids?", orders.order_id.duplicated().sum())
print("customer_id unique:", customers.customer_id.nunique())
print("customer_unique_id unique:", customers.customer_unique_id.nunique())
print(orders.order_status.value_counts())
print("review_id duplicates:", reviews.review_id.duplicated().sum())
print("Orders with >1 review:", (reviews.order_id.value_counts() > 1).sum())
print("Orders without items:", (~orders.order_id.isin(items.order_id)).sum())