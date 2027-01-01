#!/usr/bin/env python3
import json, os, shutil, re, sys

ROOT = "/home/openharmony"
MIN_CFG = os.path.join(ROOT, "vendor/ohemu/qemu_arm64_linux_min/config.json")
FULL_DIR = os.path.join(ROOT, "vendor/ohemu/qemu_arm64_full")
FULL_CFG = os.path.join(FULL_DIR, "config.json")
PART = "product_qemu-arm64-linux-full"

os.makedirs(FULL_DIR, exist_ok=True)

cfg = json.load(open(MIN_CFG))
cfg["product_name"] = "qemu-arm64-linux-full"
cfg["support_jsapi"] = True
# keep board/device_build_path/kernel_version from min

def find_subsystem(name):
    for s in cfg["subsystems"]:
        if s["subsystem"] == name:
            return s
    s = {"subsystem": name, "components": []}
    cfg["subsystems"].append(s)
    return s

def set_component(subsystem, component, features=None, add=True):
    feats = [] if features is None else list(features)
    found = False
    for s in cfg["subsystems"]:
        if s["subsystem"] != subsystem:
            continue
        for c in s["components"]:
            if c["component"] == component:
                c["features"] = feats
                found = True
    if not found and add:
        s = find_subsystem(subsystem)
        s["components"].append({"component": component, "features": feats})

# Feature adjustments on existing components
set_component("startup", "init", [])
set_component("startup", "appspawn", ["appspawn_support_nweb=true"])
set_component("ability", "ability_runtime", ["ability_runtime_power=false", "ability_runtime_graphics=true"])
set_component("bundlemanager", "bundle_framework", ["bundle_framework_graphics=true"])
set_component("appexecfwk", "bundle_framework", ["bundle_framework_graphics=true"])
set_component("notification", "common_event_service", ["common_event_service_with_graphics=true"])
set_component("filemanagement", "storage_service", ["storage_service_graphic=true"])
set_component("global", "resource_management", ["resource_management_support_icu=true"])

# Phase 1 UI-min additions
set_component("arkui", "ace_engine", [
    "ace_engine_feature_enable_accessibility=true",
    "ace_engine_feature_enable_web=false",
    "ace_engine_feature_enable_gpu=false",
    "ace_engine_feature_enable_upgrade_skia=true",
])
set_component("arkui", "napi", ["napi_enable_container_scope=false"])
set_component("arkui", "ui_appearance", [])
set_component("arkui", "advanced_ui_component", [])
set_component("window", "window_manager", ["window_manager_use_sceneboard=false"])
set_component("graphic", "graphic_2d", [
    "graphic_2d_feature_ace_enable_gpu=false",
    "graphic_2d_feature_rs_enable_eglimage=false",
    "graphic_2d_feature_use_texgine=false",
    "graphic_2d_feature_enable_opengl=false",
    "graphic_2d_feature_upgrade_skia=true",
])
set_component("multimodalinput", "input", [
    "input_feature_combination_key=true",
    "input_feature_pointer_drawing=true",
    "input_feature_interceptor=true",
    "input_feature_monitor=true",
    "input_feature_keyboard=true",
    "input_feature_mouse=true",
    "input_feature_touchscreen=true",
    "input_feature_input_device=true",
])
set_component("hdf", "drivers_interface_display", ["drivers_interface_display_community=true"])
set_component("hdf", "drivers_peripheral_display", [
    "drivers_peripheral_display_community=true",
    "drivers_peripheral_display_vdi_default=true",
])
set_component("hdf", "drivers_peripheral_input", [])
set_component("hdf", "drivers_interface_input", [])
set_component("hdf", "drivers_tools", [])
set_component("hdf", "drivers_adapter", [])
set_component("multimedia", "image_framework", ["image_framework_feature_upgrade_skia=true"])
set_component("powermgr", "power_manager", [])
set_component("powermgr", "display_manager", [])
set_component("global", "system_resources", [])
set_component("global", "font_manager", [])
set_component("ability", "form_fwk", [])
set_component("applications", "prebuilt_hap", [])
set_component("thirdparty", "icu", [])
set_component("thirdparty", "skia", ["skia_feature_upgrade=true"])
set_component("thirdparty", "freetype", [])
set_component("thirdparty", "libpng", [])
set_component("thirdparty", "harfbuzz", [])
set_component("thirdparty", "libjpeg-turbo", [])
set_component("thirdparty", "egl", [])
set_component("thirdparty", "opengles", [])
set_component("thirdparty", "libdrm", [])
set_component("thirdparty", "noto-cjk", [])
set_component("thirdparty", "notofonts", [])
set_component("resourceschedule", "resource_schedule_service", [])
set_component("resourceschedule", "background_task_mgr", [])
set_component("resourceschedule", "soc_perf", [])

# remove duplicate old device_arm_virt subsystem if present (qemu-arm-linux device is used)
cfg["subsystems"] = [s for s in cfg["subsystems"] if s["subsystem"] != "device_arm_virt"]

with open(FULL_CFG, "w") as f:
    json.dump(cfg, f, indent=2, ensure_ascii=False)
    f.write("\n")

# whitelist product part
wl_path = os.path.join(ROOT, "build/subsystem_components_whitelist.json")
wl = json.load(open(wl_path))
wl[PART] = PART
with open(wl_path, "w") as f:
    json.dump(wl, f, indent=2, ensure_ascii=False)
    f.write("\n")

# Copy/write vendor files
def write(rel, content, mode=None):
    p = os.path.join(FULL_DIR, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w") as f:
        f.write(content)
    if mode:
        os.chmod(p, mode)

# default_app_config
write("default_app_config/BUILD.gn", '''import("//build/ohos.gni")

ohos_prebuilt_etc("default_app_detail_config") {
  source = "./default_app.json"
  relative_install_dir = "app"
  part_name = "%s"
}

group("default_app_config") {
  deps = [ ":default_app_detail_config" ]
}
''' % PART)
write("default_app_config/default_app.json", "[]\n")

# preinstall-config
write("preinstall-config/BUILD.gn", '''import("//build/ohos.gni")

ohos_prebuilt_etc("install_list_config") {
  source = "./install_list.json"
  relative_install_dir = "app"
  part_name = "%s"
}

ohos_prebuilt_etc("uninstall_list_config") {
  source = "./uninstall_list.json"
  relative_install_dir = "app"
  part_name = "%s"
}

ohos_prebuilt_etc("install_list_capability_config") {
  source = "./install_list_capability.json"
  relative_install_dir = "app"
  part_name = "%s"
}

ohos_prebuilt_etc("install_list_permissions_config") {
  source = "./install_list_permissions.json"
  relative_install_dir = "app"
  part_name = "%s"
}

group("preinstall-config") {
  deps = [
    ":install_list_capability_config",
    ":install_list_config",
    ":install_list_permissions_config",
    ":uninstall_list_config",
  ]
}
''' % (PART, PART, PART, PART))

install_dirs = [
    "/system/app/com.ohos.launcher",
    "/system/app/com.ohos.systemui",
    "/system/app/com.ohos.settings",
    "/system/app/com.ohos.settingsdata",
    "/system/app/com.ohos.screenshot",
    "/system/app/com.ohos.note",
    "/system/app/com.ohos.spooler",
    "/system/app/com.ohos.security.privacycenter",
    "/system/app/com.ohos.updateapp",
    "/system/app/com.ohos.calendardata",
]
write("preinstall-config/install_list.json", json.dumps({
    "install_list": [{"app_dir": d, "removable": False} for d in install_dirs]
}, indent=2) + "\n")
write("preinstall-config/uninstall_list.json", json.dumps({
    "uninstall_list": [], "recover_list": []
}, indent=2) + "\n")
write("preinstall-config/install_list_permissions.json", "[]\n")
write("preinstall-config/install_list_capability.json", json.dumps({
    "install_list": [
        {
            "bundleName": "com.ohos.systemui",
            "singleton": True,
            "keepAlive": True,
            "runningResourcesApply": False,
            "app_signature": ["8E93863FC32EE238060BF69A9B37E2608FFFB21F93C862DD511CBAC9F30024B5"],
            "associatedWakeUp": False,
            "allowAppUsePrivilegeExtension": True
        },
        {
            "bundleName": "com.ohos.launcher",
            "app_signature": ["8E93863FC32EE238060BF69A9B37E2608FFFB21F93C862DD511CBAC9F30024B5"],
            "allowAppUsePrivilegeExtension": True,
            "allowAppRunWhenDeviceFirstLocked": True
        },
        {
            "bundleName": "com.ohos.settingsdata",
            "app_signature": ["8E93863FC32EE238060BF69A9B37E2608FFFB21F93C862DD511CBAC9F30024B5"],
            "allowCommonEvent": ["usual.event.USER_ADDED", "usual.event.USER_REMOVED"],
            "singleton": True,
            "keepAlive": True,
            "allowAppUsePrivilegeExtension": True,
            "allowAppDesktopIconHide": True
        }
    ]
}, indent=2) + "\n")

# window_config
for fn in ("window_manager_config.xml", "display_manager_config.xml"):
    src = os.path.join(ROOT, "vendor/hihope/dayu210/window_config", fn)
    dst = os.path.join(FULL_DIR, "window_config", fn)
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    shutil.copyfile(src, dst)
write("window_config/BUILD.gn", '''import("//build/ohos.gni")

ohos_prebuilt_etc("window_manager_config") {
  source = "window_manager_config.xml"
  install_enable = true
  relative_install_dir = "window/resources"
  part_name = "%s"
}

ohos_prebuilt_etc("display_manager_config") {
  source = "display_manager_config.xml"
  install_enable = true
  relative_install_dir = "window/resources"
  part_name = "%s"
}

group("window_config") {
  deps = [
    ":display_manager_config",
    ":window_manager_config",
  ]
}
''' % (PART, PART))

# hdf_config/uhdf
write("hdf_config/uhdf/BUILD.gn", '''import("//build/ohos.gni")
import("//drivers/hdf_core/adapter/uhdf2/hcs/hcs.gni")

hdf_hcb("hdf_default.hcb") {
  source = "./hdf.hcs"
  part_name = "%s"
  subsystem_name = "%s"
}

hdf_cfg("hdf_devhost.cfg") {
  source = "./hdf.hcs"
  part_name = "%s"
  subsystem_name = "%s"
}

ohos_prebuilt_etc("hdf_peripheral.cfg") {
  source = "hdf_peripheral.cfg"
  relative_install_dir = "init"
  install_images = [ chipset_base_dir ]
  subsystem_name = "%s"
  part_name = "%s"
}

group("hdf_config") {
  deps = [
    ":hdf_default.hcb",
    ":hdf_devhost.cfg",
    ":hdf_peripheral.cfg",
  ]
}
''' % (PART, PART, PART, PART, PART, PART))

write("hdf_config/uhdf/hdf.hcs", '''#include "device_info.hcs"

root {
    module = "default";
}
''')
write("hdf_config/uhdf/device_info.hcs", '''root {
    device_info {
        match_attr = "hdf_manager";
        template host {
            hostName = "";
            priority = 100;
            uid = "";
            gid = [""];
            caps = [""];
            critical = [];
            template device {
                template deviceNode {
                    policy = 0;
                    priority = 100;
                    preload = 0;
                    permission = 0664;
                    moduleName = "";
                    serviceName = "";
                    deviceMatchAttr = "";
                }
            }
        }
        input_hal :: host {
            hostName = "input_user_host";
            priority = 50;
            gid = ["input_user_host", "uhdf_driver", "uhid"];
            input_device :: device {
                device0 :: deviceNode {
                    policy = 2;
                    priority = 150;
                    moduleName = "libhdf_input_hotplug.z.so";
                    serviceName = "input_service";
                }
            }
            input_hdi_device :: device {
                device0 :: deviceNode {
                    policy = 2;
                    priority = 100;
                    moduleName = "libinput_driver.z.so";
                    serviceName = "input_interfaces_service";
                }
            }
            hid_ddk_device :: device {
                device0 :: deviceNode {
                    policy = 2;
                    priority = 100;
                    moduleName = "libhid_ddk_driver.z.so";
                    serviceName = "hid_ddk_service";
                }
            }
        }
        display_composer :: host {
            hostName = "composer_host";
            priority = 40;
            processPriority = -8;
            threadPriority = 1;
            caps = ["SYS_NICE"];
            uid = ["composer_host"];
            gid = ["composer_host", "graphics"];
            composer_device :: device {
                device0 :: deviceNode {
                    policy = 2;
                    priority = 160;
                    moduleName = "libdisplay_composer_driver_1.0.z.so";
                    serviceName = "display_composer_service";
                }
            }
        }
        allocator :: host {
            hostName = "allocator_host";
            priority = 40;
            allocator_device :: device {
                device0 :: deviceNode {
                    policy = 2;
                    priority = 160;
                    moduleName = "liballocator_driver_1.0.z.so";
                    serviceName = "allocator_service";
                }
            }
        }
    }
}
''')
write("hdf_config/uhdf/hdf_peripheral.cfg", '''{
    "jobs" : [{
            "name" : "pre-init",
            "cmds" : [
                "chown input_user_host input_user_host /dev/hdf_input_host",
                "chown hdf_devmgr uhdf_driver /dev/dev_mgr",
                "chown hdf_devmgr uhdf_driver /dev/hdf_kevent"
            ]
        }, {
            "name" : "post-fs-data",
            "cmds" : [
                "mkdir /data/service/el0/display 0711 power_host power_host",
                "mkdir /data/service/el0/battery 0751 power_host power_host",
                "mkdir /data/service/el0/thermal 0755 thermal thermal",
                "mkdir /data/service/el1/public/pinauth/ 0700 pin_auth_host pin_auth_host",
                "mkdir /data/service/el1/public/userauth/ 0700 user_auth_host user_auth_host",
                "chown system system /dev/hdf_dsoftbus"
            ]
        }
    ]
}
''')

# qemu_run.sh
write("qemu_run.sh", '''#!/bin/bash
# qemu-arm64-linux-full launcher
set -u

elf_file="out/qemu-arm-linux/packages/phone/images"
log_file="/home/openharmony/qemu_full_boot.log"
vnc_display="127.0.0.1:1"
monitor_sock="/tmp/qemu_full_monitor.sock"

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
qemu_option+=" -append \\"console=ttyAMA0 init=/bin/init hardware=qemu.arm.linux root=/dev/ram0 rw ip=dhcp ohos.required_mount.system=/dev/block/vdb@/usr@ext4@ro,barrier=1@wait,required ohos.required_mount.vendor=/dev/block/vdc@/vendor@ext4@ro,barrier=1@wait,required sn=0023456789\\""
qemu_option+=" -display none -vnc $vnc_display"
qemu_option+=" -serial file:$log_file"
qemu_option+=" -monitor unix:$monitor_sock,server,nowait"

echo "qemu-system-aarch64 $qemu_option"
exec qemu-system-aarch64 $qemu_option
''', mode=0o755)

# ohos.build
write("ohos.build", json.dumps({
    "parts": {
        PART: {
            "module_list": [
                "//vendor/ohemu/qemu_arm64_full/default_app_config:default_app_config",
                "//vendor/ohemu/qemu_arm64_full/preinstall-config:preinstall-config",
                "//vendor/ohemu/qemu_arm64_full/hdf_config/uhdf:hdf_config",
                "//vendor/ohemu/qemu_arm64_full/window_config:window_config",
            ]
        }
    },
    "subsystem": PART
}, indent=2) + "\n")

# kernel defconfig
kf = os.path.join(ROOT, "kernel/linux/config/linux-5.10/arch/arm64/configs/qemu-arm-linux_standard_defconfig")
lines = open(kf).read().splitlines()
out = []
seen_drm = False
seen_vgpu = False
seen_vinput = False
for ln in lines:
    if ln == "CONFIG_DRM=m":
        out.append("CONFIG_DRM=y")
        out.append("CONFIG_DRM_VIRTIO_GPU=y")
        seen_drm = True; seen_vgpu = True
        continue
    if ln == "CONFIG_INPUT_EVDEV=y":
        out.append(ln)
        out.append("CONFIG_VIRTIO_INPUT=y")
        seen_vinput = True
        continue
    out.append(ln)
if not seen_drm:
    out.append("CONFIG_DRM=y")
if not seen_vgpu:
    out.append("CONFIG_DRM_VIRTIO_GPU=y")
if not seen_vinput:
    out.append("CONFIG_VIRTIO_INPUT=y")
open(kf, "w").write("\n".join(out) + "\n")

# image partition sizes
def replace_iter_line(path, old, new):
    txt = open(path).read()
    # replace standalone numeric line
    txt2, n = re.subn(r"(?m)^%s$" % re.escape(old), new, txt)
    if n != 1:
        raise SystemExit("replace failed in %s: %s -> %s (n=%d)" % (path, old, new, n))
    open(path, "w").write(txt2)
imgdir = os.path.join(ROOT, "device/qemu/arm_virt/linux/images")
replace_iter_line(os.path.join(imgdir, "system_image_conf.txt"), "1073741824", "2147483648")
replace_iter_line(os.path.join(imgdir, "userdata_image_conf.txt"), "104857600", "2147483648")
replace_iter_line(os.path.join(imgdir, "vendor_image_conf.txt"), "104857600", "536870912")

# init config boot cmds for display/input device nodes
initcfg = os.path.join(ROOT, "device/qemu/arm_virt/linux/rootfs/init.qemu.arm.linux.cfg")
ic = json.load(open(initcfg))
for job in ic["jobs"]:
    if job["name"] == "boot":
        cmds = job["cmds"]
        add = [
            "mkdir /dev/graphics 0755 system graphics",
            "chown system graphics /dev/dri/card0",
            "chmod 0660 /dev/dri/card0",
            "symlink /dev/fb0 /dev/graphics/fb0",
            "chown system graphics /dev/fb0",
            "chmod 0660 /dev/fb0",
            "chown system graphics /dev/graphics/fb0",
            "chmod 0660 /dev/graphics/fb0",
        ]
        for c in add:
            if c not in cmds:
                cmds.append(c)
with open(initcfg, "w") as f:
    json.dump(ic, f, indent=4)
    f.write("\n")

print("setup done: full config", FULL_CFG)
print("components:", sum(len(s["components"]) for s in cfg["subsystems"]))
