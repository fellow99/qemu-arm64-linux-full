#!/usr/bin/env python3
"""Inject runtime stubs / fake display VDI / 真免锁屏 files / debug config into fresh images.

debugfs write/rm/mkdir MUST run after cd into the real target directory and use a
relative basename (absolute paths in debugfs write allocate an unlinked inode).
"""
import os, subprocess

INJECT = "/home/openharmony/inject"
IMG_DIR = "/home/openharmony/out/qemu-arm-linux/packages/phone/images"
SYS = os.path.join(IMG_DIR, "system.img")
VEN = os.path.join(IMG_DIR, "vendor.img")

def dbg(img, cmds, check=True):
    if isinstance(cmds, str):
        cmds = cmds.strip() + "\n"
    else:
        cmds = "".join(c + "\n" for c in cmds)
    p = subprocess.run(["debugfs", "-w", img], input=cmds, text=True,
                       stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    out = (p.stdout or "") + (p.stderr or "")
    if check and ("File not found" in out or "Unknown command" in out or p.returncode != 0):
        raise SystemExit(f"debugfs failed on {img}: {cmds}\n{out}")
    return out

def exists(img, path):
    p = subprocess.run(["debugfs", "-R", f"stat {path}", img], text=True,
                       stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    out = (p.stdout or "") + (p.stderr or "")
    return "File not found" not in out and "not found" not in out.lower()

def mkdir_if_missing(img, path):
    if exists(img, path):
        return
    parent, name = os.path.split(path)
    print("mkdir", path)
    out = dbg(img, [f"cd {parent}", f"mkdir {name}"], check=False)
    if not exists(img, path):
        raise SystemExit(f"mkdir failed {path}: {out}")

def write_file(img, src, dst, mode):
    print("write", dst, "<-", os.path.basename(src), oct(mode))
    parent, name = os.path.split(dst)
    cmds = [f"cd {parent}"]
    # remove existing entry if present
    if exists(img, dst):
        cmds.append(f"rm {name}")
    cmds += [f"write {src} {name}", f"set_inode_field {name} mode {mode:o}"]
    out = dbg(img, cmds, check=False)
    if not exists(img, dst):
        raise SystemExit(f"write failed {dst}: {out}")

def rm_if_exists(img, path):
    if exists(img, path):
        print("rm", path)
        parent, name = os.path.split(path)
        dbg(img, [f"cd {parent}", f"rm {name}"], check=False)

def main():
    for p in (SYS, VEN):
        if not os.path.exists(p):
            raise SystemExit(f"missing image {p}")

    for d in ("/system/lib64/module/telephony", "/system/lib64/module/nfc",
              "/system/lib64/module/multimedia", "/system/etc/zz"):
        mkdir_if_missing(SYS, d)

    stubs = [
        ("stub_audio.z.so", "/system/lib64/module/multimedia/libaudio.z.so"),
        ("stub_media.z.so", "/system/lib64/module/multimedia/libmedia.z.so"),
        ("stub_observer.z.so", "/system/lib64/module/telephony/libobserver.z.so"),
        ("stub_radio.z.so", "/system/lib64/module/telephony/libradio.z.so"),
        ("stub_sim.z.so", "/system/lib64/module/telephony/libsim.z.so"),
        ("stub_controller.z.so", "/system/lib64/module/nfc/libcontroller.z.so"),
        ("stub_wallpaper.z.so", "/system/lib64/module/libwallpaper.z.so"),
    ]
    for name, dst in stubs:
        write_file(SYS, os.path.join(INJECT, "stubs", name), dst, 0o100755)

    write_file(SYS, os.path.join(INJECT, "libuv.so"),
               "/system/lib64/libuv.so", 0o100755)
    write_file(SYS, "/home/openharmony/out/qemu-arm-linux/security/code_signature/libcode_sign_utils.z.so",
               "/system/lib64/libcode_sign_utils.z.so", 0o100755)
    write_file(SYS, "/home/openharmony/out/qemu-arm-linux/arkui/ace_engine/libace_compatible.z.so",
               "/system/lib64/platformsdk/libace_compatible.z.so", 0o100755)
    write_file(SYS, "/home/openharmony/out/qemu-arm-linux/arkui/ace_engine/libace.z.so",
               "/system/lib64/platformsdk/libace.z.so", 0o100755)

    write_file(SYS, os.path.join(INJECT, "zz_unlock_exec.sh"),
               "/system/etc/zz/zz_unlock_exec.sh", 0o100755)
    write_file(SYS, os.path.join(INJECT, "zz_unlock_exec.cfg"),
               "/system/etc/init/zz_unlock_exec.cfg", 0o100644)
    write_file(SYS, os.path.join(INJECT, "zz_dbg.cfg"),
               "/system/etc/init/zz_dbg.cfg", 0o100644)
    write_file(SYS, os.path.join(INJECT, "zz_dev.para"),
               "/system/etc/param/zz_dev.para", 0o100644)
    write_file(SYS, os.path.join(INJECT, "nwebspawn.cfg"),
               "/system/etc/init/nwebspawn.cfg", 0o100644)
    write_file(SYS, os.path.join(INJECT, "install_list.json"),
               "/system/etc/app/install_list.json", 0o100644)
    webcfg_src = "/home/openharmony/out/qemu-arm-linux/web/webview/libweb_configs.z.so"
    if os.path.exists(webcfg_src):
        write_file(SYS, webcfg_src, "/system/lib64/libweb_configs.z.so", 0o100755)
    webxml = os.path.join(INJECT, "web_config.xml")
    if os.path.exists(webxml):
        write_file(SYS, webxml, "/system/etc/web/web_config.xml", 0o100644)
    appkit_src = "/home/openharmony/out/qemu-arm-linux/ability/ability_runtime/libappkit_native.z.so"
    if os.path.exists(appkit_src):
        write_file(SYS, appkit_src,
                   "/system/lib64/platformsdk/libappkit_native.z.so", 0o100755)
    # Remove previously injected SDK stub shadowing the real chipset-sdk-sp lib
    rm_if_exists(SYS, "/system/lib64/libnative_window.so")
    sdk_lib_dir = os.path.join(INJECT, "sdk_libs")
    for name in sorted(os.listdir(sdk_lib_dir)):
        if name.endswith(".so") and name != "libnative_window.so":
            write_file(SYS, os.path.join(sdk_lib_dir, name),
                       "/system/lib64/" + name, 0o100755)
    mesa_dir = os.path.join(INJECT, "mesa")
    if os.path.isdir(mesa_dir):
        for name in sorted(os.listdir(mesa_dir)):
            if name.endswith(".so"):
                write_file(SYS, os.path.join(mesa_dir, name),
                           "/system/lib64/" + name, 0o100755)

    rm_if_exists(SYS, "/system/app/com.ohos.systemui/SystemUI-ScreenLock.hap")

    write_file(VEN, os.path.join(INJECT, "fake_vdi.z.so"),
               "/lib64/libdisplay_composer_vdi_impl_default.z.so", 0o100755)

    print("injection done")

if __name__ == "__main__":
    main()
