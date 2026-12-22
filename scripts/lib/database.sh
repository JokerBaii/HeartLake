#!/usr/bin/env bash
# 调用方负责选择环境文件，库本身不连接数据库。
heartlake_load_database() {
  local env_file="$1"
  if [[ ! -f "${env_file}" ]]; then
    echo "FATAL: env file not found: ${env_file}" >&2
    return 1
  fi
  set -a
  source "${env_file}"
  set +a
  : "${DB_HOST:?DB_HOST is required}"
  : "${DB_PORT:?DB_PORT is required}"
  : "${DB_NAME:?DB_NAME is required}"
  : "${DB_USER:?DB_USER is required}"
  : "${DB_PASSWORD:?DB_PASSWORD is required}"
  if ! command -v psql >/dev/null 2>&1; then
    echo "FATAL: psql is required" >&2
    return 1
  fi
}

heartlake_psql() {
  local database="$1"
  shift
  PGPASSWORD="${DB_PASSWORD}" psql -h "${DB_HOST}" -p "${DB_PORT}" -U "${DB_USER}" \
    -d "${database}" -v ON_ERROR_STOP=1 "$@"
}
