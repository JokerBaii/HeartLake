#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BACKEND_DIR="${ROOT_DIR}/backend"
source "${ROOT_DIR}/scripts/lib/database.sh"
heartlake_load_database "${HEARTLAKE_ENV_PATH:-${BACKEND_DIR}/.env}"

WITH_SEED=true
if [[ "${1:-}" == "--schema-only" ]]; then
  WITH_SEED=false
fi

echo "[1/5] Drop & recreate database: ${DB_NAME}"
heartlake_psql postgres <<SQL
SELECT pg_terminate_backend(pid)
FROM pg_stat_activity
WHERE datname = '${DB_NAME}'
  AND pid <> pg_backend_pid();

DROP DATABASE IF EXISTS "${DB_NAME}";
CREATE DATABASE "${DB_NAME}";
SQL

echo "[2/5] Apply migrations"
for file in "${BACKEND_DIR}"/migrations/*.sql; do
  echo "  - $(basename "${file}")"
  heartlake_psql "${DB_NAME}" -f "${file}" >/dev/null
done

if [[ "${WITH_SEED}" == "true" ]]; then
  echo "[3/5] Seed showcase content"
  heartlake_psql "${DB_NAME}" -f "${ROOT_DIR}/scripts/seed_core_content_only.sql" >/dev/null
else
  echo "[3/5] Skip seed (--schema-only)"
fi

echo "[4/5] Create full access account"
"${ROOT_DIR}/scripts/create_full_access_account.sh" >/dev/null

echo "[5/5] Completed"
echo "Database reset done. Target DB: ${DB_NAME}"
