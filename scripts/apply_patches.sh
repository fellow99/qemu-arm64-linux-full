#!/usr/bin/env bash
# Apply qemu-arm64-linux-full source patches to an OpenHarmony-6.1-LTS tree.
# Usage: scripts/apply_patches.sh <OpenHarmony-6.1-LTS-DIR> [--check]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TARGET="${1:-}"
MODE="${2:-}"
if [[ -z "$TARGET" || ! -d "$TARGET" ]]; then
  echo "usage: $0 <OpenHarmony-6.1-LTS-DIR> [--check]" >&2
  exit 2
fi
TARGET="$(cd "$TARGET" && pwd)"
SERIES="$ROOT/patches/series"
if [[ ! -f "$SERIES" ]]; then
  echo "missing $SERIES" >&2
  exit 2
fi

APPLY_ARGS=(--ignore-whitespace --whitespace=nowarn)
count=0
while IFS= read -r patch; do
  [[ -z "$patch" || "$patch" == \#* ]] && continue
  file="$ROOT/patches/$patch"
  if [[ ! -f "$file" ]]; then
    echo "missing patch: $file" >&2
    exit 1
  fi
  if [[ "$MODE" == "--check" ]]; then
    git -C "$TARGET" -c core.filemode=false apply --check "${APPLY_ARGS[@]}" "$file"
  else
    git -C "$TARGET" -c core.filemode=false apply "${APPLY_ARGS[@]}" "$file"
  fi
  count=$((count + 1))
done < "$SERIES"
echo "applied $count patch(es) to $TARGET${MODE:+ ($MODE)}"
