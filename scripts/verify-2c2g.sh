#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${ROOT_DIR}"

export BACKEND_BUILD_DIR="${BACKEND_BUILD_DIR:-build-2c2g}"
export BACKEND_CMAKE_BUILD_TYPE="${BACKEND_CMAKE_BUILD_TYPE:-Release}"
export BACKEND_BUILD_JOBS="${BACKEND_BUILD_JOBS:-2}"
export ADMIN_BUILD_MAX_OLD_SPACE_MB="${ADMIN_BUILD_MAX_OLD_SPACE_MB:-512}"
export VERIFY_ONNX_SMOKE="${VERIFY_ONNX_SMOKE:-0}"

echo "[2c2g] Backend: ${BACKEND_CMAKE_BUILD_TYPE}, build jobs=${BACKEND_BUILD_JOBS}"
echo "[2c2g] Admin:   node memory=${ADMIN_BUILD_MAX_OLD_SPACE_MB}MB"
echo "[2c2g] Frontend: flutter analyze"
echo "[2c2g] ONNX smoke: ${VERIFY_ONNX_SMOKE}"

cmake -S "${ROOT_DIR}/backend" -B "${ROOT_DIR}/backend/${BACKEND_BUILD_DIR}" \
  -DHEARTLAKE_BUILD_TESTS=ON -DCMAKE_BUILD_TYPE="${BACKEND_CMAKE_BUILD_TYPE}" >/dev/null
cmake --build "${ROOT_DIR}/backend/${BACKEND_BUILD_DIR}" -j"${BACKEND_BUILD_JOBS}"

(
  cd "${ROOT_DIR}/admin"
  export CI="${CI:-1}"
  export NODE_OPTIONS="${NODE_OPTIONS:-} --max-old-space-size=${ADMIN_BUILD_MAX_OLD_SPACE_MB}"
  npm run lint
  npm run typecheck
  npm test
  npm run build
)

(
  cd "${ROOT_DIR}/frontend"
  flutter analyze
  flutter test --no-pub
)

ctest --test-dir "${ROOT_DIR}/backend/${BACKEND_BUILD_DIR}" --output-on-failure --no-tests=error
cargo test --locked --manifest-path backend/quic_gateway/Cargo.toml -j "${BACKEND_BUILD_JOBS}"
python3 -m unittest discover -s scripts -p 'test_*.py'

if [[ "${VERIFY_ONNX_SMOKE}" == "1" ]]; then
  ./scripts/verify-onnx-smoke.sh
fi
