#!/usr/bin/env bash
# Build qemu-arm64-linux-full from a prepared OpenHarmony-6.1-LTS tree.
# Usage: scripts/build.sh <OpenHarmony-6.1-LTS-DIR> [extra hb build args...]
# Env:   JOBS=20 CORE_RANGE=0-19 COPY_TO=<dir> BUILD_LOG=<file> NINJA_LOG=<file>
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TARGET="${1:-}"
if [[ -z "$TARGET" || ! -d "$TARGET" ]]; then
  echo "usage: $0 <OpenHarmony-6.1-LTS-DIR> [extra hb args...]" >&2
  exit 2
fi
shift || true
TARGET="$(cd "$TARGET" && pwd)"

if [[ ! -f "$TARGET/vendor/ohemu/qemu_arm64_full/BUILD.gn" ]] ||
   ! grep -q '"start-mode" : "boot"' "$TARGET/base/startup/appspawn/nwebspawn.cfg"; then
  echo "target is not prepared; run $ROOT/scripts/prepare.sh $TARGET first" >&2
  exit 1
fi

JOBS="${JOBS:-20}"
CORE_RANGE="${CORE_RANGE:-0-19}"
HB_LOG="${BUILD_LOG:-$TARGET/out/qemu_arm64_full_hb.log}"
NINJA_LOG="${NINJA_LOG:-$TARGET/out/qemu_arm64_full_ninja.log}"
mkdir -p "$TARGET/out"

PY="/home/openharmony/prebuilts/python/linux-x86/3.11.4/bin/python3"
if [[ ! -x "$PY" && -x "$TARGET/prebuilts/python/linux-x86/3.11.4/bin/python3" ]]; then
  PY="$TARGET/prebuilts/python/linux-x86/3.11.4/bin/python3"
elif [[ ! -x "$PY" ]]; then
  PY="$(command -v python3)"
fi
export PATH="$TARGET/prebuilts/python/linux-x86/3.11.4/bin:$TARGET/prebuilts/build-tools/linux-x86/bin:$PATH"
export HB_REUSE_SUBSYSTEM_SCAN=1
export USE_CCACHE="${USE_CCACHE:-1}"
export CCACHE_EXEC="${CCACHE_EXEC:-/usr/bin/ccache}"

cd "$TARGET"
echo "[build] hb preloader + gn gen ..."
"$PY" build/hb/main.py build \
  --product-name qemu-arm64-linux-full \
  --no-prebuilt-sdk=true \
  --prebuilt-sdk=true \
  --load-test-config=false \
  --skip-partlist-check=true \
  --deps-guard=false \
  --ninja-args="-j$JOBS" \
  --gn-args 'linux_kernel_version="linux-5.10"' \
  --build-only-gn=true "$@" > "$HB_LOG" 2>&1 || {
  echo "[build] hb preloader/gn failed, log: $HB_LOG" >&2
  tail -60 "$HB_LOG" >&2
  exit 1
}

# Link pool depth=1 makes TCG/LTO builds extremely slow; force parallel links.
if [[ -f out/qemu-arm-linux/build.ninja ]]; then
  sed -i '/pool build_toolchain_link_pool/,/depth/{s/depth = 1/depth = 4/}' out/qemu-arm-linux/build.ninja
fi

echo "[build] ninja images (jobs=$JOBS, cores=$CORE_RANGE) ..."
NINJA_ARGS=(-w dupbuild=warn -C out/qemu-arm-linux images -j"$JOBS")
if command -v taskset >/dev/null 2>&1; then
  taskset -c "$CORE_RANGE" ninja "${NINJA_ARGS[@]}" > "$NINJA_LOG" 2>&1 || {
    echo "[build] ninja failed, log: $NINJA_LOG" >&2
    tail -80 "$NINJA_LOG" >&2
    exit 1
  }
else
  ninja "${NINJA_ARGS[@]}" > "$NINJA_LOG" 2>&1 || {
    echo "[build] ninja failed, log: $NINJA_LOG" >&2
    tail -80 "$NINJA_LOG" >&2
    exit 1
  }
fi
tail -20 "$NINJA_LOG"

IMAGES_DIR="$TARGET/out/qemu-arm-linux/packages/phone/images"
for f in Image ramdisk.img system.img vendor.img userdata.img updater.img; do
  if [[ ! -f "$IMAGES_DIR/$f" ]]; then
    echo "[build] missing image: $IMAGES_DIR/$f" >&2
    exit 1
  fi
done
echo "[build] images ready: $IMAGES_DIR"
if [[ -n "${COPY_TO:-}" ]]; then
  mkdir -p "$COPY_TO"
  cp -a "$IMAGES_DIR"/. "$COPY_TO"/
  echo "[build] images copied to: $COPY_TO"
fi
