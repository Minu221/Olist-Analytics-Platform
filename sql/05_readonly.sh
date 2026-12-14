#!/bin/bash
# Tạo user chỉ đọc cho copilot. Chạy sau khi marts đã có.
set -e
psql -v ON_ERROR_STOP=1 -v ro_pw="${RO_PASSWORD:-ro}" \
     --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<'SQL'
create role copilot_ro login password :'ro_pw';
grant usage on schema marts to copilot_ro;
grant select on all tables in schema marts to copilot_ro;
alter role copilot_ro set statement_timeout = '10s';
alter role copilot_ro set default_transaction_read_only = on;
SQL
