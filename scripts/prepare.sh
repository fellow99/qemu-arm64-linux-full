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
if [[ ! -x "$TARGET/build.sh" && ! -f "$TARGET/build.sh" ]]; then
  echo "not an OpenHarmony source tree: $TARGET/build.sh missing" >&2
  exit 2
fi

PRODUCT_SRC="$ROOT/vendor/ohemu/qemu_arm64_full"
PRODUCT_DST="$TARGET/vendor/ohemu/qemu_arm64_full"
if [[ ! -d "$PRODUCT_SRC" ]]; then
  echo "missing product source: $PRODUCT_SRC" >&2
  exit 2
fi

if [[ -e "$PRODUCT_DST" && "$FORCE" != "--force" ]]; then
  echo "product dir already exists: $PRODUCT_DST (use --force to overwrite)" >&2
  exit 1
fi
if [[ -e "$PRODUCT_DST" ]]; then
  rm -rf "$PRODUCT_DST"
fi
mkdir -p "$TARGET/vendor/ohemu"
cp -a "$PRODUCT_SRC" "$PRODUCT_DST"
echo "product copied: $PRODUCT_DST"

"$ROOT/scripts/apply_patches.sh" "$TARGET"
echo "prepare complete. next: run ./build.sh --product-name qemu-arm64-linux-full ... in $TARGET"
