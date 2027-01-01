#!/usr/bin/env bash
# Build qemu-arm64-linux-full helper prebuilts from source:
#   - fake display composer VDI
#   - 7 NAPI stubs (audio/media/telephony/nfc/wallpaper)
#   - device-side test_egl binary
# Usage: scripts/build_stubs.sh <OpenHarmony-6.1-LTS-DIR> [PRODUCT_DIR]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TARGET="${1:-}"
PRODUCT_DIR="${2:-$ROOT/vendor/ohemu/qemu_arm64_full}"
if [[ -z "$TARGET" || ! -d "$TARGET" ]]; then
  echo "usage: $0 <OpenHarmony-6.1-LTS-DIR> [PRODUCT_DIR]" >&2
  exit 2
fi
TARGET="$(cd "$TARGET" && pwd)"
PRODUCT_DIR="$(cd "$PRODUCT_DIR" && pwd)"
JOBS="${JOBS:-20}"

CLANG="$TARGET/prebuilts/clang/ohos/linux-x86_64/llvm/bin/clang++"
SYSROOT="$TARGET/out/qemu-arm-linux/obj/third_party/musl"
MUSL_LIB="$SYSROOT/usr/lib/aarch64-linux-ohos"
if [[ ! -x "$CLANG" || ! -d "$SYSROOT" ]]; then
  echo "missing clang/sysroot under $TARGET (build the product once first)" >&2
  exit 2
fi
COMMON_FLAGS=(--target=aarch64-linux-ohosmusl "--sysroot=$SYSROOT" -fPIC -O2 -fno-emulated-tls)

mkdir -p "$PRODUCT_DIR/prebuilts/fake_vdi" "$PRODUCT_DIR/prebuilts/napi_stubs" \
  "$ROOT/tests/mesa"

echo "[stubs] compiling fake display composer VDI ..."
"$CLANG" "${COMMON_FLAGS[@]}" -std=c++17 -shared \
  -I"$TARGET/out/qemu-arm-linux/gen/drivers/interface" \
  -I"$TARGET/out/qemu-arm-linux/gen/drivers/interface/display/composer" \
  -I"$TARGET/drivers/interface/display/composer/common/include" \
  -I"$TARGET/drivers/interface/display/composer/hdifd_parcelable" \
  -I"$TARGET/foundation/graphic/graphic_surface/interfaces/inner_api/buffer_handle" \
  -I"$TARGET/foundation/graphic/graphic_surface/interfaces/inner_api/utils" \
  -I"$TARGET/commonlibrary/c_utils/base/include" \
  -I"$TARGET/foundation/communication/ipc/interfaces/innerkits/ipc_core/include" \
  "$ROOT/scripts/fake_composer_vdi.cpp" \
  -L"$MUSL_LIB" -lc++ -lc \
  -o "$PRODUCT_DIR/prebuilts/fake_vdi/fake_vdi.z.so"

echo "[stubs] compiling NAPI stubs ..."
NAPI_INC=(-I"$TARGET/foundation/arkui/napi/interfaces/kits"
          -I"$TARGET/foundation/arkui/napi/interfaces/inner_api"
          -I"$TARGET/third_party/node/src")
compile_napi() {
  local out="$1" module="$2"
  "$CLANG" "${COMMON_FLAGS[@]}" -shared -Wno-writable-strings "${NAPI_INC[@]}" \
    -DSTUB_MODULE="\"$module\"" "$ROOT/scripts/stub_napi.cpp" \
    -L"$MUSL_LIB" -lc++ -lc \
    -o "$PRODUCT_DIR/prebuilts/napi_stubs/$out"
}
compile_napi stub_audio.z.so multimedia.audio
compile_napi stub_media.z.so multimedia.media
compile_napi stub_observer.z.so telephony.observer
compile_napi stub_radio.z.so telephony.radio
compile_napi stub_sim.z.so telephony.sim
compile_napi stub_controller.z.so nfc.controller
compile_napi stub_wallpaper.z.so wallpaper

echo "[stubs] compiling device-side test_egl ..."
"$CLANG" "${COMMON_FLAGS[@]}" "$ROOT/tests/mesa/test_egl.c" \
  -L"$MUSL_LIB" -lc -ldl -o "$ROOT/tests/mesa/test_egl"

echo "[stubs] updating prebuilts SHA256SUMS ..."
(
  cd "$PRODUCT_DIR/prebuilts"
  find . -type f ! -name SHA256SUMS ! -name '*.md' | LC_ALL=C sort | sed 's|^\./||' |
    xargs sha256sum > SHA256SUMS
)
echo "[stubs] done: $PRODUCT_DIR/prebuilts"
