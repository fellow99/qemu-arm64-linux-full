#!/usr/bin/env bash
# Prepare a clean OpenHarmony-6.1-LTS checkout for the qemu-arm64-linux-full product.
# Usage: scripts/prepare.sh <OpenHarmony-6.1-LTS-DIR> [--force]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TARGET="${1:-}"
FORCE="${2:-}"
if [[ -z "$TARGET" || ! -d "$TARGET" ]]; then
  echo "usage: $0 <OpenHarmony-6.1-LTS-DIR> [--force]" >&2
  exit 2
fi
TARGET="$(cd "$TARGET" && pwd)"
if [[ ! -f "$TARGET/build.sh" || ! -d "$TARGET/build/hb" ]]; then
  echo "not an OpenHarmony source tree: $TARGET/build.sh or build/hb missing" >&2
  exit 2
fi

PRODUCT_SRC="$ROOT/vendor/ohemu/qemu_arm64_full"
PRODUCT_DST="$TARGET/vendor/ohemu/qemu_arm64_full"
if [[ ! -d "$PRODUCT_SRC" ]]; then
  echo "missing product source: $PRODUCT_SRC" >&2
  exit 2
fi

echo "[prepare] verifying prebuilt checksums ..."
if [[ ! -f "$PRODUCT_SRC/prebuilts/SHA256SUMS" ]]; then
  echo "missing $PRODUCT_SRC/prebuilts/SHA256SUMS" >&2
  exit 1
fi
(cd "$PRODUCT_SRC/prebuilts" && sha256sum -c SHA256SUMS)

if [[ -e "$PRODUCT_DST" && "$FORCE" != "--force" ]]; then
  echo "product dir already exists: $PRODUCT_DST (use --force to overwrite)" >&2
  exit 1
fi

echo "[prepare] checking patch series (dry-run) ..."
"$ROOT/scripts/apply_patches.sh" "$TARGET" --check

if [[ -e "$PRODUCT_DST" ]]; then
  rm -rf "$PRODUCT_DST"
fi
mkdir -p "$TARGET/vendor/ohemu"
cp -a "$PRODUCT_SRC" "$PRODUCT_DST"
# Keep the executable bit on the runtime shell helper regardless of checkout mode.
chmod 0755 "$PRODUCT_DST/etc/zz/zz_unlock_exec.sh"
echo "[prepare] product copied: $PRODUCT_DST"

"$ROOT/scripts/apply_patches.sh" "$TARGET"

grep -q 'product_assets' "$PRODUCT_DST/ohos.build"
grep -q '"start-mode" : "boot"' "$TARGET/base/startup/appspawn/nwebspawn.cfg"
echo "[prepare] complete. next: scripts/build.sh $TARGET"
