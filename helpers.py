"""Shared helpers for all notebooks: database access, semantic layer, display formatting.

Put this file next to metrics.yml. Notebooks do:
    from helpers import engine, run_sql, query, compile_metrics, fmt, semantic
"""
import os
import re
from pathlib import Path

import pandas as pd
import yaml
from sqlalchemy import create_engine, text

# Override with the OLIST_DB_URL environment variable instead of editing this file.
DB_URL = os.getenv("OLIST_DB_URL", "postgresql+psycopg2://olist:olist@localhost:5433/olist")
engine = create_engine(DB_URL)

RAW_FILES = {
    "orders":      "olist_orders_dataset.csv",
    "items":       "olist_order_items_dataset.csv",
    "payments":    "olist_order_payments_dataset.csv",
    "reviews":     "olist_order_reviews_dataset.csv",
    "customers":   "olist_customers_dataset.csv",
    "sellers":     "olist_sellers_dataset.csv",
    "products":    "olist_products_dataset.csv",
    "geo":         "olist_geolocation_dataset.csv",
    "translation": "product_category_name_translation.csv",
}

semantic = yaml.safe_load((Path(__file__).parent / "metrics.yml").read_text(encoding="utf-8"))


def run_sql(sql: str):
    """Run a statement that changes the database (create / drop)."""
    with engine.begin() as conn:
        conn.execute(text(sql))


def query(sql: str) -> pd.DataFrame:
    """Run a SELECT and return a DataFrame."""
    return pd.read_sql(text(sql), engine)


def available_dimensions(model_name):
    """Dimensions a model can be sliced by: its own, plus those of the models listed under `joins`.
    Returns {dimension: {"expr": sql, "source": model, "on": join key column or None}}. Own dimensions win name clashes."""
    models = semantic["models"]
    model = models[model_name]
    dims = {k: {"expr": v, "source": model_name, "on": None} for k, v in model["dimensions"].items()}
    for other, spec in (model.get("joins") or {}).items():
        for k, expr in models[other]["dimensions"].items():
            if k not in dims:
                dims[k] = {"expr": expr, "source": other, "on": spec["key"]}
    return dims


def compile_metrics(metric_names, group_by=None, date_from=None, date_to=None,
                    order_by=None, limit=None):
    """Turn (metrics, dimensions, filters) into a SQL string using metrics.yml."""
    group_by = group_by or []
    metrics = semantic["metrics"]

    unknown = [m for m in metric_names if m not in metrics]
    if unknown:
        raise KeyError(f"Unknown metric(s): {unknown}. Available: {sorted(metrics)}")

    # all metrics in one query must come from the same table
    models = {metrics[m]["model"] for m in metric_names}
    if len(models) != 1:
        raise ValueError(f"Metrics come from different models {models}; query them separately.")
    model_name = models.pop()
    model = semantic["models"][model_name]
    dims = available_dimensions(model_name)

    for d in group_by:
        if d not in dims:
            raise KeyError(f"Dimension '{d}' is not available on {model_name}. "
                           f"Available: {sorted(dims)}")

    weight_keys = {metrics[m]["weight_key"] for m in metric_names if metrics[m].get("weight_key")}
    if len(weight_keys) > 1:
        raise ValueError(f"Metrics need different weight keys {weight_keys}; query them separately.")
    weight_key = weight_keys.pop() if weight_keys else None
    joined = [d for d in group_by if dims[d]["source"] != model_name]

    time_col = model.get("time_column")
    for value in (date_from, date_to):
        if value and not re.fullmatch(r"\d{4}-\d{2}-\d{2}", value):
            raise ValueError("Dates must look like YYYY-MM-DD")
    if (date_from or date_to) and not time_col:
        raise ValueError(f"{model_name} has no time column, so it cannot be filtered by date.")

    if not joined and not weight_key:
        # simple path: one table, no joins, no weights
        select_parts = [f"{dims[d]['expr']} as {d}" for d in group_by]
        select_parts += [f"{metrics[m]['sql']} as {m}" for m in metric_names]
        sql = f"select {', '.join(select_parts)}\nfrom {model['schema']}.{model_name}"
        where = []
        for op, value in ((">=", date_from), ("<", date_to)):
            if value:
                where.append(f"{time_col} {op} '{value}'")
        if where:
            sql += "\nwhere " + " and ".join(where)
    else:
        # joined path: borrow dimensions from many-to-one parents and/or weight rows so each order counts once.
        # Joined sides expose only a key and the requested dimensions (names start with __), so metric SQL never
        # becomes ambiguous.
        sources = {}
        for d in joined:
            sources.setdefault(dims[d]["source"], f"j{len(sources) + 1}")
        joins_sql, inner_cols, ref = [], ["t.*"], {}
        for src, alias in sources.items():
            on = dims[next(d for d in joined if dims[d]["source"] == src)]["on"]
            src_dims = [d for d in joined if dims[d]["source"] == src]
            cols = ", ".join(f"{dims[d]['expr']} as __d_{d}" for d in src_dims)
            sub = f"(select {on} as __k, {cols} from {semantic['models'][src]['schema']}.{src})"
            joins_sql.append(f"left join {sub} {alias} on t.{on} = {alias}.__k")
            for d in src_dims:
                inner_cols.append(f"{alias}.__d_{d}")
                ref[d] = f"__d_{d}"
        dim_refs = [ref.get(d, dims[d]["expr"]) for d in group_by]
        if weight_key:
            # partition by the order key and the group-by expressions as seen in the inner query
            inner_dims = []
            for d in group_by:
                if d in ref:
                    inner_dims.append(f"{sources[dims[d]['source']]}.{ref[d]}")
                else:
                    inner_dims.append(dims[d]["expr"])
            inner_cols.append(f"1.0 / count(*) over (partition by {', '.join([f't.{weight_key}'] + inner_dims)}) as w")
        inner = f"select {', '.join(inner_cols)}\nfrom {model['schema']}.{model_name} t\n" + "\n".join(joins_sql)
        where = []
        for op, value in ((">=", date_from), ("<", date_to)):
            if value:
                where.append(f"t.{time_col} {op} '{value}'")
        if where:
            inner += "\nwhere " + " and ".join(where)
        select_parts = [f"{r} as {d}" for r, d in zip(dim_refs, group_by)]
        select_parts += [f"{metrics[m]['sql']} as {m}" for m in metric_names]
        sql = f"with base as (\n{inner}\n)\nselect {', '.join(select_parts)}\nfrom base"

    if group_by:
        sql += "\ngroup by " + ", ".join(str(i + 1) for i in range(len(group_by)))
        sql += f"\norder by {order_by or '1'}"
    if limit:
        sql += f"\nlimit {int(limit)}"
    return sql


def fmt(metric, value):
    """Format a metric value for display only. Keep raw numbers for calculations."""
    kind = semantic["metrics"][metric].get("format", "number")
    if value is None or pd.isna(value):
        return "-"
    if kind == "currency":
        return f"$ {value:,.0f}"
    if kind == "currency2":
        return f"$ {value:,.2f}"
    if kind == "integer":
        return f"{int(round(value)):,}"
    if kind == "percent":
        return f"{value * 100:.2f}%"
    return f"{value:,.2f}"
