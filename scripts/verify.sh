#!/usr/bin/env bash
# Verify a running qemu-arm64-linux-full QEMU instance through hdc.
# Usage: scripts/verify.sh
# Env: HDC_BIN=<hdc executable> (default: hdc/hdc.exe from PATH, or workspace command-line-tools)
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HDC="${HDC_BIN:-}"
if [[ -z "$HDC" ]]; then
  for candidate in hdc hdc.exe; do
    if command -v "$candidate" >/dev/null 2>&1; then
      HDC="$(command -v "$candidate")"
      break
    fi
  done
fi
if [[ -z "$HDC" ]]; then
  for candidate in \
    "$ROOT"/../command-line-tools*/sdk/default/openharmony/toolchains/hdc.exe \
    "$ROOT"/../command-line-tools*/sdk/default/openharmony/toolchains/hdc; do
    if [[ -x "$candidate" ]]; then
      HDC="$candidate"
      break
    fi
  done
fi
if [[ -z "$HDC" || ! -x "$HDC" ]]; then
  echo "hdc not found; set HDC_BIN or add hdc/hdc.exe to PATH" >&2
  exit 2
fi
export MSYS_NO_PATHCONV=1

PASS=0
FAIL=0
pass() { PASS=$((PASS + 1)); echo "PASS  $1"; }
fail() { FAIL=$((FAIL + 1)); echo "FAIL  $1"; }
shell_out() { "$HDC" shell "$1" 2>&1 || true; }
check_contains() {
  local name="$1" needle="$2" out
  out="$(shell_out "$3")"
  if printf '%s\n' "$out" | grep -q -- "$needle"; then pass "$name"; else
    fail "$name (missing: $needle)"; printf '%s\n' "$out" | tail -5 >&2
  fi
}
check_not_contains() {
  local name="$1" needle="$2" out
  out="$(shell_out "$3")"
  if printf '%s\n' "$out" | grep -q -- "$needle"; then
    fail "$name (unexpected: $needle)"; printf '%s\n' "$out" | tail -5 >&2
  else pass "$name"; fi
}

echo "[verify] connecting hdc 127.0.0.1:5555 ..."
"$HDC" kill >/dev/null 2>&1 || true
sleep 1
CONNECTED=0
for _ in $(seq 1 30); do
  if "$HDC" tconn 127.0.0.1:5555 2>&1 | grep -q 'Connect OK'; then
    CONNECTED=1; break
  fi
  sleep 2
done
if [[ "$CONNECTED" != 1 ]]; then
  echo "cannot connect to 127.0.0.1:5555" >&2
  exit 1
fi

check_contains "hdc shell works" "HDC_OK" 'echo HDC_OK'
check_contains "/system/bin/sh exists" "/system/bin/sh" 'ls -l /system/bin/sh'
check_contains "product etc files installed" "zz_unlock_exec.sh" \
  'ls /system/etc/zz/zz_unlock_exec.sh /system/etc/init/zz_unlock_exec.cfg /system/etc/init/zz_dbg.cfg /system/etc/param/zz_dev.para'
check_contains "zz unlock service is running" "zz_unlock_exec.sh" 'ps -ef'
check_contains "nwebspawn is running" "nwebspawn" 'ps -ef'
check_contains "systemui is running" "com.ohos.systemui" 'ps -ef'
check_contains "launcher is running" "com.ohos.launcher" 'ps -ef'
check_contains "screenlock state apply=ok" "apply=ok" 'cat /data/local/tmp/zz_screenlock.state'
check_contains "screenlock no-timeout mode" "mode=no-timeout-lock" 'cat /data/local/tmp/zz_screenlock.state'
check_contains "zz_unlocked.ts exists" "zz_unlocked.ts" 'ls /data/local/tmp/zz_unlocked.ts /data/local/tmp/zz_proc.tsv'
check_contains "no ScreenLock HAP" "SCREENLOCK_ABSENT" \
  'test -e /system/app/com.ohos.systemui/SystemUI-ScreenLock.hap && echo SCREENLOCK_EXISTS || echo SCREENLOCK_ABSENT'
check_contains "nwebspawn start-mode boot" '"start-mode" : "boot"' \
  'cat /system/etc/init/nwebspawn.cfg'
check_contains "zz_dev.para hdc 5555" 'persist.hdc.port = "5555"' \
  'cat /system/etc/param/zz_dev.para'
check_not_contains "no Pi Desktop bundle" "bundleName" \
  'bm dump -n top.fellow99.pi.PiDesktopArk'
check_contains "no legacy pci etc dir" "PCI_ABSENT" \
  'test -e /system/etc/pci && echo PCI_EXISTS || echo PCI_ABSENT'
check_not_contains "zz script has no pci naming" "pci" \
  'cat /system/etc/zz/zz_unlock_exec.sh /system/etc/init/zz_unlock_exec.cfg'
check_contains "fake VDI log exists" "fake_vdi.log" \
  'ls -l /data/log/sanitizer/fake_vdi.log'

TEST_EGL="$ROOT/tests/mesa/test_egl"
if [[ -f "$TEST_EGL" ]]; then
  (cd "$ROOT/tests/mesa" && "$HDC" file send test_egl /data/local/tmp/test_egl >/dev/null 2>&1) || true
  check_contains "Mesa EGL initializes" "eglInitialize ok=1" \
    'chmod +x /data/local/tmp/test_egl; cd /system/lib64 && LD_LIBRARY_PATH=/system/lib64 /data/local/tmp/test_egl'
  check_contains "Mesa vendor is present" "vendor=Mesa Project" \
    'cd /system/lib64 && LD_LIBRARY_PATH=/system/lib64 /data/local/tmp/test_egl'
else
  fail "tests/mesa/test_egl missing (run scripts/build_stubs.sh)"
fi

echo "[verify] PASS=$PASS FAIL=$FAIL"
[[ "$FAIL" -eq 0 ]]
