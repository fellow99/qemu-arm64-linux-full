#!/usr/bin/env bash
# qemu-arm64-linux-full launcher
set -u

elf_file="out/qemu-arm-linux/packages/phone/images"
log_file="${QEMU_FULL_LOG:-$(pwd)/qemu_full_boot.log}"
vnc_display="127.0.0.1:1"
monitor_sock="${TMPDIR:-/tmp}/qemu_full_monitor.sock"

while [ $# -ne 0 ]; do
  case "$1" in
    -e|--exec)
      shift; elf_file="$1" ;;
    -l|--log)
      shift; log_file="$1" ;;
    -v|--vnc)
      shift; vnc_display="$1" ;;
    -m|--monitor)
      shift; monitor_sock="$1" ;;
    -h|--help)
      echo "Usage: $0 [-e image_dir] [-l serial_log] [-v vnc_display] [-m monitor_sock]"
      exit 0 ;;
    *)
      echo "Unknown arg: $1" >&2; exit 2 ;;
  esac
  shift
done

if [ ! -f "$elf_file/ramdisk.img" ]; then
  echo "ramdisk.img not found in $elf_file" >&2
  exit 1
fi

rm -f "$monitor_sock"

qemu_option="-M virt -smp 4 -m 4096 -cpu cortex-a57"
qemu_option+=" -device virtio-gpu-device,xres=1280,yres=800"
qemu_option+=" -device virtio-tablet-device -device virtio-keyboard-device"
qemu_option+=" -netdev user,id=net0,hostfwd=tcp:127.0.0.1:5555-:5555"
qemu_option+=" -device virtio-net-device,netdev=net0"
qemu_option+=" -drive if=none,file=$elf_file/userdata.img,format=raw,id=userdata,index=3 -device virtio-blk-device,drive=userdata"
qemu_option+=" -drive if=none,file=$elf_file/vendor.img,format=raw,id=vendor,index=2 -device virtio-blk-device,drive=vendor"
qemu_option+=" -drive if=none,file=$elf_file/system.img,format=raw,id=system,index=1 -device virtio-blk-device,drive=system"
qemu_option+=" -drive if=none,file=$elf_file/updater.img,format=raw,id=updater,index=0 -device virtio-blk-device,drive=updater"
qemu_option+=" -kernel $elf_file/Image -initrd $elf_file/ramdisk.img"
qemu_option+=" -append \"console=ttyAMA0 init=/bin/init hardware=qemu.arm.linux root=/dev/ram0 rw ip=dhcp ohos.required_mount.system=/dev/block/vdb@/usr@ext4@ro,barrier=1@wait,required ohos.required_mount.vendor=/dev/block/vdc@/vendor@ext4@ro,barrier=1@wait,required sn=0023456789\""
qemu_option+=" -display none -vnc $vnc_display"
qemu_option+=" -serial file:$log_file"
qemu_option+=" -monitor unix:$monitor_sock,server,nowait"

echo "qemu-system-aarch64 $qemu_option"
exec qemu-system-aarch64 $qemu_option
