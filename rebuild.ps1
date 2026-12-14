# Dựng lại raw -> staging -> marts khi bạn thay CSV hoặc sửa SQL, KHÔNG xóa volume.
# Chạy trong thư mục dự án:  powershell -ExecutionPolicy Bypass -File scripts\rebuild.ps1
$ErrorActionPreference = "Stop"
foreach ($f in "01_raw.sql", "02_staging.sql", "03_marts.sql", "04_bi.sql") {
    Write-Host "== $f =="
    docker compose exec -T db psql -v ON_ERROR_STOP=1 -U olist -d olist -f "/docker-entrypoint-initdb.d/$f"
    if ($LASTEXITCODE -ne 0) { throw "Lỗi ở $f" }
}
# Bảng marts vừa được tạo lại nên quyền SELECT của copilot_ro bị mất, cấp lại:
docker compose exec -T db psql -U olist -d olist -c "grant usage on schema marts to copilot_ro; grant select on all tables in schema marts to copilot_ro;"
Write-Host "Xong. Trong Power BI bấm Refresh để lấy dữ liệu mới."
