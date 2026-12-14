#!/usr/bin/env bash
# Build strata-q4-lite specifically for AMD Radeon RX 7900 XT (gfx1100, 20 GB)
# + AMD Ryzen 7 9800X3D (Zen 5, 8C/16T, native 512-bit AVX-512, 96 MB L3).
#
# Usage:
#   ./tools/build_rx7900xt_9800x3d.sh [build_dir]
#
# Optional env vars:
#   ROCM_PATH=/opt/rocm          Path to ROCm installation (auto-detected)
#   JOBS=16                      Parallel build jobs (default: nproc)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="${1:-$ROOT/build-q4lite-rx7900xt-9800x3d}"
JOBS="${JOBS:-$(nproc 2>/dev/null || echo 8)}"

if [ -z "${ROCM_PATH:-}" ]; then
  if [ -d /opt/rocm ]; then
    ROCM_PATH=/opt/rocm
  else
    ROCM_PATH="$(dirname "$(dirname "$(command -v hipcc)")")"
  fi
fi

HIP_CXX="${HIP_CXX:-$ROCM_PATH/llvm/bin/clang++}"
if [ ! -x "$HIP_CXX" ]; then
  HIP_CXX="$(command -v hipcc)"
fi

echo "==> Configuring strata-q4-lite (gfx1100 + Zen 5 9800X3D)"
echo "    ROCM_PATH : $ROCM_PATH"
echo "    HIP_CXX   : $HIP_CXX"
echo "    BUILD_DIR : $BUILD_DIR"

cmake -G Ninja \
  -S "$ROOT/engine/src/q4lite" \
  -B "$BUILD_DIR" \
  -DCMAKE_BUILD_TYPE=Release \
  -DQ4LITE_TARGET_RX7900XT_9800X3D=ON \
  -DCMAKE_PREFIX_PATH="$ROCM_PATH" \
  -DCMAKE_HIP_COMPILER="$HIP_CXX" \
  -DCMAKE_HIP_FLAGS="--rocm-path=$ROCM_PATH"

echo "==> Building strata-q4-lite (-j $JOBS)"
cmake --build "$BUILD_DIR" --target strata-q4-lite -j "$JOBS"

echo "==> Running AVX-512 CPU MoE bit-exact self-test"
"$BUILD_DIR/strata-q4-lite" --rdna23-selftest

echo "==> Done: $BUILD_DIR/strata-q4-lite"
echo "    Version: $("$BUILD_DIR/strata-q4-lite" --version)"
