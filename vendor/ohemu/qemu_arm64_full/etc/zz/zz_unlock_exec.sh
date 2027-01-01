#!/system/bin/sh
# OpenHarmony QEMU 真免锁屏 root 服务脚本（zz_ 命名空间）
# 主手段：power-shell timeout -o 2147483647（开机 + 每 5min 幂等复施）
# 辅助：开机 burst 6 轮 power-shell wakeup；维护 zz_unlocked.ts / zz_proc.tsv
# 不包含任何 uinput / 手势注入（真免锁屏 = 无锁屏界面 + 无超时熄屏 + 默认解锁态）

PATH=/system/bin:/usr/bin:/vendor/bin
POWER=/system/bin/power-shell
HIDUMPER=/system/bin/hidumper
PARAM=/system/bin/param
TOYBOX=/system/bin/toybox
DATE="$TOYBOX date"
SLEEP="$TOYBOX sleep"
MK="$TOYBOX mkdir"
MV="$TOYBOX mv"
CHMOD="$TOYBOX chmod"
PRINTF="$TOYBOX printf"
PIDOF="$TOYBOX pidof"
LOG=/data/local/tmp/zz_unlock.log
TS_FILE=/data/local/tmp/zz_unlocked.ts
PROC_FILE=/data/local/tmp/zz_proc.tsv
AUTOSTART_FILE=/data/local/tmp/zz_autostart.state
SL_STATE=/data/local/tmp/zz_screenlock.state
NO_TIMEOUT_MS=2147483647

log() {
  $PRINTF '%s %s\n' "$($DATE '+%Y-%m-%d %H:%M:%S')" "$1" >> "$LOG" 2>/dev/null
}

truncate_log() {
  size=$($TOYBOX stat -c %s "$LOG" 2>/dev/null)
  [ -n "$size" ] && [ "$size" -gt 131072 ] 2>/dev/null && : > "$LOG" 2>/dev/null
  return 0
}

write_ts() {
  now=$($DATE +%s)
  [ -n "$now" ] || now=0
  $PRINTF '%s000\n' "$now" > "$TS_FILE.tmp" 2>/dev/null &&
    $MV -f "$TS_FILE.tmp" "$TS_FILE" 2>/dev/null &&
    $CHMOD 0644 "$TS_FILE" 2>/dev/null
  return 0
}

disable_timeout_lock() {
  out=$($TOYBOX timeout 5 $POWER timeout -o "$NO_TIMEOUT_MS" 2>&1)
  case "$out" in
    *Override*|*override*) res=ok ;;
    *) res=fail ;;
  esac
  $PRINTF 'mode=no-timeout-lock timeout_ms=%s apply=%s ts=%s000\n' \
    "$NO_TIMEOUT_MS" "$res" "$($DATE +%s)" > "$SL_STATE.tmp" 2>/dev/null &&
    $MV -f "$SL_STATE.tmp" "$SL_STATE" 2>/dev/null &&
    $CHMOD 0644 "$SL_STATE" 2>/dev/null
  log "timeout-lock disabled apply=$res out=$out"
  return 0
}

lock_state() {
  out=$($TOYBOX timeout 3 $HIDUMPER -s ScreenlockService -a '-all' 2>/dev/null)
  [ -n "$out" ] || return 2
  case "$out" in
    *"deviceLocked"*"true"*) return 0 ;;
    *"deviceLocked"*"false"*) return 1 ;;
    *) return 2 ;;
  esac
}

kiosk_strict() {
  v=$($PARAM get persist.zz.kiosk.strict 2>/dev/null)
  [ "$v" = "1" ]
}

unlock_once() {
  $TOYBOX timeout 3 $POWER wakeup >/dev/null 2>&1
  log "wakeup only (no swipe)"
  write_ts
}

map_bundle() {
  case "$1" in
    home) echo zz_desktop ;;
    exec) echo zz_exec ;;
    console) echo zz_console ;;
    *) echo "$1" ;;
  esac
}

write_proc_table() {
  tmp="$PROC_FILE.tmp"
  : > "$tmp" 2>/dev/null
  if [ -f "$AUTOSTART_FILE" ]; then
    while IFS='|' read -r bundle ability rest; do
      [ -n "$bundle" ] || continue
      bundle=$(map_bundle "$bundle")
      pid=$($PIDOF "$bundle" 2>/dev/null)
      [ -n "$pid" ] || continue
      pid=${pid%% *}
      $PRINTF '%s|%s\n' "$bundle" "$pid" >> "$tmp" 2>/dev/null
    done < "$AUTOSTART_FILE"
  fi
  $MV -f "$tmp" "$PROC_FILE" 2>/dev/null &&
    $CHMOD 0644 "$PROC_FILE" 2>/dev/null
  return 0
}

# 阶段 0：幂等建目录 + 立即覆盖熄屏超时
$MK -p /data/local/tmp 2>/dev/null
$MK -p /data/service/el1/public 2>/dev/null
truncate_log
log "unlock-exec start (no-uinput build)"
disable_timeout_lock
write_ts
write_proc_table

# 阶段 1：开机 burst，最多 6 轮（仅 wakeup + 写时间戳，无手势）
if kiosk_strict; then
  log "kiosk strict=1: skip wakeup burst"
  write_ts
  write_proc_table
else
  i=0
  while [ "$i" -lt 6 ]; do
    ls=$(lock_state)
    if [ "$ls" = "1" ]; then
      write_ts
      log "burst round=$i lock_state=1 (unlocked)"
      break
    fi
    log "burst round=$i lock_state=$ls -> unlock_once"
    unlock_once
    write_proc_table
    i=$((i + 1))
    $SLEEP 2
  done
fi

# 阶段 2：常驻守护循环
START=$($DATE +%s)
LAST_TIMEOUT=$START
log "enter daemon loop start=$START"
while true; do
  NOW=$($DATE +%s)
  ELAPSED=$((NOW - START))
  if [ $((NOW - LAST_TIMEOUT)) -ge 300 ]; then
    disable_timeout_lock
    LAST_TIMEOUT=$NOW
  fi
  write_proc_table
  truncate_log
  if kiosk_strict; then
    write_ts
    $SLEEP 10
    continue
  fi
  if [ "$ELAPSED" -lt 1200 ]; then
    ls=$(lock_state)
    if [ "$ls" = "0" ]; then
      unlock_once
    else
      write_ts
    fi
    if [ "$ELAPSED" -lt 300 ]; then
      $SLEEP 10
    else
      $SLEEP 30
    fi
  else
    write_ts
    $SLEEP 30
  fi
done
