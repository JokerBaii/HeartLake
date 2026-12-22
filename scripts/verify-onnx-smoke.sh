#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BACKEND_DIR="${ROOT_DIR}/backend"

resolve_compiler() {
  local preferred="${1:-}"
  local fallback="${2:-}"
  local resolved=""

  if [[ -n "${preferred}" ]]; then
    resolved="$(command -v "${preferred}" 2>/dev/null || printf '%s' "${preferred}")"
    if [[ "${resolved}" == *openharmony* ]]; then
      resolved=""
    fi
  fi

  if [[ -z "${resolved}" && -n "${fallback}" ]]; then
    resolved="$(command -v "${fallback}" 2>/dev/null || true)"
  fi

  printf '%s' "${resolved}"
}

BUILD_DIR="${BACKEND_ONNX_BUILD_DIR:-build-onnx-2c2g}"
BUILD_JOBS="${BACKEND_ONNX_BUILD_JOBS:-2}"
MODEL_ROOT="${EDGE_AI_MODEL_PATH:-${BACKEND_DIR}/models}"
VOCAB_PATH="${EDGE_AI_VOCAB_PATH:-${BACKEND_DIR}/models/vocab.txt}"
ONNX_ROOT="${BACKEND_ONNX_ROOT:-${OnnxRuntime_ROOT:-${ONNXRUNTIME_ROOT:-${BACKEND_DIR}/third_party/onnxruntime-linux-x64-1.22.0}}}"
CXX_BIN="$(resolve_compiler "${BACKEND_CXX:-${CXX:-}}" g++)"

for path in "${MODEL_ROOT}/sentiment_zh.onnx" "${VOCAB_PATH}" "${ONNX_ROOT}/lib"; do
  if [[ ! -e "${path}" ]]; then
    echo "[onnx-smoke] missing ${path}" >&2
    exit 1
  fi
done

echo "[onnx-smoke] configure ${BUILD_DIR} with OnnxRuntime_ROOT=${ONNX_ROOT}"
cmake -S "${BACKEND_DIR}" -B "${BACKEND_DIR}/${BUILD_DIR}" \
  ${CXX_BIN:+-DCMAKE_CXX_COMPILER="${CXX_BIN}"} \
  -DHEARTLAKE_BUILD_TESTS=ON \
  -DCMAKE_BUILD_TYPE=Release \
  -DHEARTLAKE_USE_ONNX=ON \
  -DOnnxRuntime_ROOT="${ONNX_ROOT}" >/dev/null

echo "[onnx-smoke] build onnx_smoke (-j${BUILD_JOBS})"
cmake --build "${BACKEND_DIR}/${BUILD_DIR}" -j"${BUILD_JOBS}" --target onnx_smoke >/dev/null

export EDGE_AI_ONNX_SESSION_POOL="${EDGE_AI_ONNX_SESSION_POOL:-1}"
"${BACKEND_DIR}/${BUILD_DIR}/onnx_smoke" "${MODEL_ROOT}/sentiment_zh.onnx" "${VOCAB_PATH}"
