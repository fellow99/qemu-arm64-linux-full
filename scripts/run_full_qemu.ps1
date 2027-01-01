param(
  [string]$ImagesDir = 'D:\oh-workspace\qemu-arm64-linux-full-images\images'
)
Get-Process qemu-system-aarch64 -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Seconds 1
$ErrorActionPreference = 'Stop'
$qemu = if ($env:QEMU_SYSTEM_AARCH64) { $env:QEMU_SYSTEM_AARCH64 } else { 'C:\Program Files\qemu\qemu-system-aarch64.exe' }
$img = $ImagesDir
$argv = @(
  '-M','virt',
  '-smp','4',
  '-m','4096',
  '-cpu','cortex-a57',
  '-global','virtio-mmio.force-legacy=false',
  '-device','virtio-gpu-device,xres=1280,yres=800',
  '-device','virtio-tablet-device',
  '-device','virtio-keyboard-device',
  '-netdev','user,id=net0,hostfwd=tcp:127.0.0.1:5555-:5555',
  '-device','virtio-net-device,netdev=net0',
  '-drive',"if=none,file=$img\userdata.img,format=raw,id=userdata,index=3",
  '-device','virtio-blk-device,drive=userdata',
  '-drive',"if=none,file=$img\vendor.img,format=raw,id=vendor,index=2",
  '-device','virtio-blk-device,drive=vendor',
  '-drive',"if=none,file=$img\system.img,format=raw,id=system,index=1",
  '-device','virtio-blk-device,drive=system',
  '-drive',"if=none,file=$img\updater.img,format=raw,id=updater,index=0",
  '-device','virtio-blk-device,drive=updater',
  '-kernel',"$img\Image",
  '-initrd',"$img\ramdisk.img",
  '-append','"console=ttyAMA0 init=/bin/init hardware=qemu.arm.linux root=/dev/ram0 rw ip=dhcp ohos.required_mount.system=/dev/block/vdb@/usr@ext4@ro,barrier=1@wait,required ohos.required_mount.vendor=/dev/block/vdc@/vendor@ext4@ro,barrier=1@wait,required sn=0023456789"',
  '-display','none',
  '-vnc','127.0.0.1:1',
  '-serial',"file:$img\qemu_full_boot.log",
  '-monitor','tcp:127.0.0.1:14444,server,nowait'
)
Remove-Item -ErrorAction SilentlyContinue "$img\qemu_full_boot.log","$img\qemu_full_stdout.log","$img\qemu_full_stderr.log","$img\qemu_full.pid"
$p = Start-Process -FilePath $qemu -ArgumentList $argv -RedirectStandardOutput "$img\qemu_full_stdout.log" -RedirectStandardError "$img\qemu_full_stderr.log" -PassThru -WindowStyle Hidden
$p.Id | Out-File -FilePath "$img\qemu_full.pid" -Encoding ascii
Write-Host "Started QEMU PID=$($p.Id)"
