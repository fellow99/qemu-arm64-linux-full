#!/usr/bin/env bash
# Build Mesa 25.0.1 softpipe EGL/GLES libraries from the OpenHarmony source tree.
# Usage: scripts/build_mesa.sh <OpenHarmony-6.1-LTS-DIR> [OUT_DIR]
# Prereq: source tree has patches applied; meson 1.3.2 + mako are installed
#         (script can install them with pip if missing; container has python3).
# Env: MESA_BUILD_DIR=<dir> CLEAN=1 JOBS=20
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TARGET="${1:-}"
OUT_DIR="${2:-$ROOT/vendor/ohemu/qemu_arm64_full/prebuilts/mesa}"
if [[ -z "$TARGET" || ! -d "$TARGET" ]]; then
  echo "usage: $0 <OpenHarmony-6.1-LTS-DIR> [OUT_DIR]" >&2
  exit 2
fi
TARGET="$(cd "$TARGET" && pwd)"
LOADER_SCHEMA="$TARGET/third_party/mesa3d/src/egl/drivers/dri2/platform_ohos.c"
if [[ ! -f "$LOADER_SCHEMA" ]]; then
  echo "mesa3d source not found: $LOADER_SCHEMA" >&2
  exit 2
fi
if ! grep -q 'swrast_not_kms\|OH_NativeWindow' "$LOADER_SCHEMA"; then
  echo "warning: platform_ohos.c does not look patched; apply patches first" >&2
fi

JOBS="${JOBS:-20}"
BUILD_DIR="${MESA_BUILD_DIR:-$TARGET/out/mesa_softpipe_build}"
PYTHON="${PYTHON:-python3}"
if ! command -v "$PYTHON" >/dev/null 2>&1; then
  echo "python3 not found" >&2
  exit 1
fi
USER_BASE="$("$PYTHON" -m site --user-base 2>/dev/null || true)"
USER_BIN="${USER_BASE:+${USER_BASE%/}/bin}"
if [[ -n "$USER_BIN" && -d "$USER_BIN" ]]; then
  export PATH="$USER_BIN:$TARGET/prebuilts/build-tools/linux-x86/bin:$PATH"
else
  export PATH="$TARGET/prebuilts/build-tools/linux-x86/bin:$PATH"
fi

if ! command -v meson >/dev/null 2>&1; then
  echo "[mesa] installing meson==1.3.2 mako ..."
  "$PYTHON" -m pip install --user meson==1.3.2 mako
  USER_BASE="$("$PYTHON" -m site --user-base 2>/dev/null || true)"
  USER_BIN="${USER_BASE:+${USER_BASE%/}/bin}"
  if [[ -n "$USER_BIN" && -d "$USER_BIN" ]]; then
    export PATH="$USER_BIN:$PATH"
  fi
fi
if ! "$PYTHON" -c 'import mako' >/dev/null 2>&1; then
  "$PYTHON" -m pip install --user mako
fi

PKG_CONFIG_BIN="$(command -v pkg-config || true)"
if [[ -z "$PKG_CONFIG_BIN" ]]; then
  echo "pkg-config not found in PATH" >&2
  exit 2
fi
CLANG_DIR="$TARGET/prebuilts/clang/ohos/linux-x86_64/llvm/bin"
SYSROOT="$TARGET/out/qemu-arm-linux/obj/third_party/musl"
if [[ ! -x "$CLANG_DIR/clang" || ! -d "$SYSROOT" ]]; then
  echo "missing target toolchain/sysroot (build the product once first)" >&2
  exit 2
fi

mkdir -p "$BUILD_DIR/pkgconfig" "$OUT_DIR"
cat > "$BUILD_DIR/cross.ini" <<EOF
[binaries]
c = ['$CLANG_DIR/clang', '--target=aarch64-linux-ohosmusl', '--sysroot=$SYSROOT', '-fPIC', '-O2', '-fno-emulated-tls']
cpp = ['$CLANG_DIR/clang++', '--target=aarch64-linux-ohosmusl', '--sysroot=$SYSROOT', '-fPIC', '-O2', '-fno-emulated-tls']
ar = '$CLANG_DIR/llvm-ar'
strip = '$CLANG_DIR/llvm-strip'
pkgconfig = '$PKG_CONFIG_BIN'

[host_machine]
system = 'linux'
cpu_family = 'aarch64'
cpu = 'aarch64'
endian = 'little'
EOF

cat > "$BUILD_DIR/pkgconfig/libqos.pc" <<EOF
ohos_project_dir=$TARGET
libdir=$TARGET/out/qemu-arm-linux/resourceschedule/qos_manager
includedir=\${ohos_project_dir}/foundation/resourceschedule/qos_manager/interfaces/kits/c

Name: libqos
Version: 1.0.0
Description: libqos
Libs: -L\${libdir} -lqos
Cflags: -I\${includedir}
EOF
export PKG_CONFIG_PATH="$BUILD_DIR/pkgconfig"
export PATH="$BUILD_DIR:$PATH"

if [[ "${CLEAN:-0}" == "1" ]]; then
  rm -rf "$BUILD_DIR/build"
fi
if [[ ! -d "$BUILD_DIR/build" ]]; then
  echo "[mesa] meson setup ..."
  (cd "$BUILD_DIR" && meson setup build "$TARGET/third_party/mesa3d" \
    --cross-file="$BUILD_DIR/cross.ini" \
    -Dplatforms=ohos \
    -Degl-native-platform=ohos \
    -Dgallium-drivers=softpipe \
    -Dvulkan-drivers= \
    -Dgbm=disabled \
    -Dglx=disabled \
    -Dexpat=disabled \
    -Dxmlconfig=disabled \
    -Dllvm=disabled \
    -Degl=enabled \
    -Dgles2=enabled \
    -Dgles1=disabled \
    -Dopengl=false \
    -Dglvnd=disabled \
    -Degl-lib-suffix=_impl \
    -Dgles-lib-suffix=_impl \
    -Dbuildtype=release)
fi
echo "[mesa] meson compile ..."
meson compile -C "$BUILD_DIR/build" -j"$JOBS"

EGL="$BUILD_DIR/build/src/egl/libEGL_impl.so"
GLES2="$BUILD_DIR/build/src/mapi/es2api/libGLESv2_impl.so"
GALLIUM="$BUILD_DIR/build/src/gallium/targets/dri/libgallium-25.0.1.so"
for f in "$EGL" "$GLES2" "$GALLIUM"; do
  [[ -f "$f" ]] || { echo "missing mesa output: $f" >&2; exit 1; }
done
cp -f "$EGL" "$OUT_DIR/libEGL_impl.so"
cp -f "$GALLIUM" "$OUT_DIR/libgallium-25.0.1.so"
cp -f "$GLES2" "$OUT_DIR/libGLESv2_impl.so"
cp -f "$GLES2" "$OUT_DIR/libGLESv3_impl.so"
cp -f "$GLES2" "$OUT_DIR/libGLESv1_impl.so"
(cd "$OUT_DIR" && sha256sum libEGL_impl.so libgallium-25.0.1.so libGLESv1_impl.so libGLESv2_impl.so libGLESv3_impl.so > SHA256SUMS)
echo "[mesa] built: $OUT_DIR"
