# qemu-arm64-linux-full 构建产物与变更备份

本目录保存 OpenHarmony-6.1-LTS 的 `qemu-arm64-linux-full` 产品在 Docker 中构建成功、QEMU 中启动验证的备份。

## 目录结构

```text
d:\oh-workspace\qemu-arm64-linux-full\
├── README.md
├── config\vendor_ohemu_qemu_arm64_full\   # 产品配置（config.json、ohos.build、hdf_config、preinstall、window_config 等）
├── scripts\
│   ├── setup_product.py / fix_full_components.py
│   ├── run_full_qemu.ps1
│   ├── stub_napi.cpp / stubs\             # NAPI stub 与 fake_vdi.z.so（多图层合成版）
│   ├── fake_composer_vdi.cpp              # 假 display composer VDI（多图层 alpha 合成到 fb0）
│   ├── inject_full.py                     # 最终镜像注入脚本（Mesa/stubs/zz 免锁屏/ArkWeb/hdc 参数等）
│   ├── mesa_platform_ohos.c / mesa_eglapi.c   # Mesa 软件 GL 关键修改后源文件
│   ├── web_config.xml / nwebspawn.cfg
│   ├── zz_unlock_exec.sh / zz_unlock_exec.cfg / zz_dbg.cfg / zz_dev.para
├── images\                               # 可启动镜像
│   ├── Image / ramdisk.img / updater.img / eng_system.img
│   └── system.img / vendor.img / userdata.img
└── logs\
```

## 当前能力（系统侧，不包含任何 Pi Desktop App）

- `qemu-arm64-linux-full` 构建成功（`ninja images` 通过）。
- **真免锁屏（`zz_` 命名空间）**：无 `SystemUI-ScreenLock.hap`；`zz_unlock_exec` init 服务以 `/system/bin/sh /system/etc/zz/zz_unlock_exec.sh` 运行；`/data/local/tmp/zz_screenlock.state` 应为 `mode=no-timeout-lock timeout_ms=2147483647 apply=ok ts=<epochMs>`；`/data/local/tmp/zz_unlocked.ts` 持续刷新；`/system/bin/sh` 已由 `mksh` 补回。
- **ArkWeb**：`appspawn_support_nweb=true`、`ace_engine_feature_enable_web=true`、`web:webview`、`com.ohos.arkwebcore` 已安装；`nwebspawn.cfg` 的 `start-mode` 改为 `boot`；`libappkit_native.z.so` 支持 `persist.sys.appfreeze.disable=1` 跳过 TCG 慢加载导致的 `THREAD_BLOCK_6S`。
- **Mesa 软件 EGL/GLES**：从源码树 `third_party/mesa3d` 编译 softpipe 栈注入 `/system/lib64/`：`libEGL_impl.so`、`libgallium-25.0.1.so`、`libGLESv1/2/3_impl.so`。
  - `platform_ohos.c`：强制 swrast（禁 zink/kopper）；`__DRI_SWRAST_LOADER` v3；`ohos_drawable_info` 动态查询 native window geometry；`putImage2` 用 `OH_NativeBuffer_Map` 映射 SurfaceBuffer 后拷贝并 Flush；强制 `EXT_create_context_robustness`。
  - `eglapi.c`：过滤 Chromium 传入的 `EGL_CONTEXT_OPENGL_ROBUST_ACCESS_EXT(0x30BF)` / `RESET_NOTIFICATION_STRATEGY_EXT(0x3138)` 属性。
  - **不要**注入 SDK stub `libnative_window.so`。
- **假 VDI**：`fake_composer_vdi.cpp` 将 `g_client` 与所有 `g_layers` 按 zorder alpha 合成到 `/dev/graphics/fb0`。
- **hdc**：TCP 5555（`hostfwd tcp:127.0.0.1:5555-:5555`）。

## 关键源码修改（相对原始 sync / 容器 `ohos_src_vol`）

- 原首版：`vendor/ohemu/qemu_arm64_full/config.json`、2d_graphics/render_service CPU raster 路径、display buffer/gralloc/init 配置、NAPI stubs。
- 本轮保留：`applications/standard/hap/BUILD.gn` 去 `screenLock_hap`；`screenlock_system_ability.cpp` 默认未锁屏；ArkWeb 配置（`web:webview`、`appspawn_support_nweb`、`ace_engine_feature_enable_web`、`install_list.json` 加 `com.ohos.arkwebcore`）；hdc 参数改 TCP；`watchdog.cpp` 增加 `persist.sys.appfreeze.disable`；`nweb_config_helper.cpp` 增加 `persist.web.extra_args`；`nwebspawn.cfg` start-mode boot；Mesa `platform_ohos.c`/`eglapi.c`；`fake_composer_vdi.cpp`。
- 注入文件：`inject_full.py`（system/vendor 注入 Mesa、stubs、SDK NDK 桩、zz 免锁屏脚本与 init cfg、web config、libappkit_native、install_list 等）。

## Phase 0 重新构建/验证（2027-01-01）

- 清理并重新构建最终镜像（`ninja images` rc=0）：`system.img`/`vendor.img` 重新注入新的 `zz_` 免锁屏文件（无 `/system/etc/pci`、无 `zz_pci_unlock.cfg`）；`userdata.img` 为干净 4G 镜像（无任何业务 App/payload）。
- 启动验证：`sh /system/etc/zz/zz_unlock_exec.sh` 运行；`/data/local/tmp/zz_screenlock.state` = `mode=no-timeout-lock timeout_ms=2147483647 apply=ok`；`zz_unlocked.ts` 刷新；无 `SystemUI-ScreenLock.hap`；`nwebspawn`/`systemui`/`launcher` 存活；`top.fellow99.pi.PiDesktopArk` 不存在；Mesa 测试 `eglInitialize ok=1`；截图 `images\screen_phase0.png`（无锁屏）。

## 已知残留 / 注意

- `bootevent.boot.completed` 在本产品未置位 → `nwebspawn` 手动 `start-mode: boot` 补丁必须保留。
- 暂无 `pi-desktop-ark` App 及 payload；`userdata.img` 为干净/无该 App 的镜像。
- `D:\oh-workspace\OpenHarmony-6.1-LTS\out_slow_backup` 残留无法删除文件不影响构建。
