#!/usr/bin/env bash
# Launch qemu-system-aarch64 for qemu-arm64-linux-full.
# Works from Git Bash on Windows and from bash on Linux.
#
# Usage:
#   ./scripts/run_full_qemu.sh [--images-dir DIR] [--qemu BIN] [--vnc ADDR]
#                              [--monitor ADDR] [--log FILE] [--dry-run]
#
# Defaults:
#   images dir: <repo>/images
#   qemu:       $QEMU_SYSTEM_AARCH64 or qemu-system-aarch64 (or QEMU install path on Windows)
#   vnc:        127.0.0.1:1 (VNC port 5901)
#   monitor:    127.0.0.1:14444
#   log:        <images dir>/qemu_full_boot.log
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IMAGES_DIR="$ROOT/images"
QEMU_BIN="${QEMU_SYSTEM_AARCH64:-}"
VNC="${QEMU_VNC:-127.0.0.1:1}"
MONITOR="${QEMU_MONITOR:-127.0.0.1:14444}"
LOG="${QEMU_LOG:-}"
DRY_RUN=0

usage() {
  cat <<'EOF'
Usage: run_full_qemu.sh [options]
  -i, --images-dir DIR   images directory (default: <repo>/images)
  -q, --qemu BIN         qemu-system-aarch64 executable
  -v, --vnc ADDR         VNC display (default: 127.0.0.1:1 -> port 5901)
  -m, --monitor ADDR     QMP/HMP monitor endpoint (default: 127.0.0.1:14444)
  -l, --log FILE         serial log file (default: <images>/qemu_full_boot.log)
  -n, --dry-run          print the QEMU command without starting it
  -h, --help             show this help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -i|--images-dir) IMAGES_DIR="${2:?missing value for $1}"; shift 2 ;;
    -q|--qemu)      QEMU_BIN="${2:?missing value for $1}"; shift 2 ;;
    -v|--vnc)       VNC="${2:?missing value for $1}"; shift 2 ;;
    -m|--monitor)   MONITOR="${2:?missing value for $1}"; shift 2 ;;
    -l|--log)       LOG="${2:?missing value for $1}"; shift 2 ;;
    -n|--dry-run)   DRY_RUN=1; shift ;;
    -h|--help)      usage; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

if [[ ! -d "$IMAGES_DIR" ]]; then
  echo "images directory not found: $IMAGES_DIR" >&2
  exit 1
fi
IMAGES_DIR="$(cd "$IMAGES_DIR" && pwd)"

for f in Image ramdisk.img system.img vendor.img userdata.img updater.img; do
  if [[ ! -f "$IMAGES_DIR/$f" ]]; then
    echo "missing image: $IMAGES_DIR/$f" >&2
    exit 1
  fi
done
if [[ -z "$LOG" ]]; then
  LOG="$IMAGES_DIR/qemu_full_boot.log"
fi

if [[ -z "$QEMU_BIN" ]]; then
  for candidate in qemu-system-aarch64 qemu-system-aarch64.exe; do
    if command -v "$candidate" >/dev/null 2>&1; then
      QEMU_BIN="$(command -v "$candidate")"
      break
    fi
  done
  if [[ -z "$QEMU_BIN" ]]; then
    PROGRAM_FILES="${PROGRAMFILES:-${ProgramFiles:-}}"
    if [[ -n "${PROGRAM_FILES:-}" ]]; then
      PROGRAM_FILES_UNIX="$(cygpath -u "$PROGRAM_FILES" 2>/dev/null || printf '%s' "$PROGRAM_FILES")"
      candidate="${PROGRAM_FILES_UNIX%/}/qemu/qemu-system-aarch64.exe"
      if [[ -x "$candidate" ]]; then
        QEMU_BIN="$candidate"
      fi
    fi
  fi
  if [[ -z "$QEMU_BIN" ]]; then
    echo "qemu-system-aarch64 not found; set QEMU_SYSTEM_AARCH64 or pass --qemu" >&2
    exit 1
  fi
elif [[ ( "$QEMU_BIN" == */* || "$QEMU_BIN" == *\\* ) && ! -x "$QEMU_BIN" ]]; then
  echo "qemu executable not found: $QEMU_BIN" >&2
  exit 1
fi

# QEMU accepts forward-slash paths with a drive prefix on Windows.
to_qemu_path() {
  local p="$1"
  if command -v cygpath >/dev/null 2>&1; then
    cygpath -m "$p"
  else
    printf '%s\n' "$p"
  fi
}
IMG_QEMU="$(to_qemu_path "$IMAGES_DIR")"
LOG_QEMU="$(to_qemu_path "$LOG")"

QEMU_ARGS=(
  -M virt
  -smp 4
  -m 4096
  -cpu cortex-a57
  -global virtio-mmio.force-legacy=false
  -device virtio-gpu-device,xres=1280,yres=800
  -device virtio-tablet-device
  -device virtio-keyboard-device
  -netdev user,id=net0,hostfwd=tcp:127.0.0.1:5555-:5555
  -device virtio-net-device,netdev=net0
  -drive "if=none,file=${IMG_QEMU}/userdata.img,format=raw,id=userdata,index=3"
  -device virtio-blk-device,drive=userdata
  -drive "if=none,file=${IMG_QEMU}/vendor.img,format=raw,id=vendor,index=2"
  -device virtio-blk-device,drive=vendor
  -drive "if=none,file=${IMG_QEMU}/system.img,format=raw,id=system,index=1"
  -device virtio-blk-device,drive=system
  -drive "if=none,file=${IMG_QEMU}/updater.img,format=raw,id=updater,index=0"
  -device virtio-blk-device,drive=updater
  -kernel "${IMG_QEMU}/Image"
  -initrd "${IMG_QEMU}/ramdisk.img"
  -append "console=ttyAMA0 init=/bin/init hardware=qemu.arm.linux root=/dev/ram0 rw ip=dhcp ohos.required_mount.system=/dev/block/vdb@/usr@ext4@ro,barrier=1@wait,required ohos.required_mount.vendor=/dev/block/vdc@/vendor@ext4@ro,barrier=1@wait,required sn=0023456789"
  -display none
  -vnc "$VNC"
  -serial "file:${LOG_QEMU}"
  -monitor "tcp:${MONITOR},server,nowait"
)

if [[ "$DRY_RUN" == "1" ]]; then
  printf '%q ' "$QEMU_BIN" "${QEMU_ARGS[@]}"
  printf '\n'
  exit 0
fi

# Stop any previous QEMU instance before starting a new one.
if command -v taskkill.exe >/dev/null 2>&1; then
  MSYS_NO_PATHCONV=1 taskkill.exe /F /IM qemu-system-aarch64.exe >/dev/null 2>&1 || true
else
  pkill -x qemu-system-aarch64 >/dev/null 2>&1 || true
fi
sleep 1

rm -f "$LOG" "$IMAGES_DIR/qemu_full_stdout.log" "$IMAGES_DIR/qemu_full_stderr.log" "$IMAGES_DIR/qemu_full.pid"
nohup "$QEMU_BIN" "${QEMU_ARGS[@]}" \
  >"$IMAGES_DIR/qemu_full_stdout.log" \
  2>"$IMAGES_DIR/qemu_full_stderr.log" &
pid=$!
echo "$pid" > "$IMAGES_DIR/qemu_full.pid"
disown "$pid" 2>/dev/null || true
echo "Started QEMU PID=$pid (images: $IMAGES_DIR)"
