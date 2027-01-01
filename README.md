# qemu-arm64-linux-full

OpenHarmony-6.1-LTS 的 `qemu-arm64-linux-full` 产品仓库（工程化改造中）。

- 产品目录：`vendor/ohemu/qemu_arm64_full/`（标准 OpenHarmony vendor 产品结构）
- 源码补丁：`patches/`（`patches/series` 有序列表，相对干净 OpenHarmony-6.1-LTS）
- 辅助脚本：`scripts/`
- 预编译物料：`vendor/ohemu/qemu_arm64_full/prebuilts/`
- 构建产物镜像不在本仓库，存放于：`D:\oh-workspace\qemu-arm64-linux-full-images\images\`

## 当前状态

### Phase 0（已完成）

- 清理参考产品/厂商命名空间前缀（`pci-`/`pci_`/`com.pci`/`pci-th-`/`pci_th_` 等 → `zz_`），脚本/配置/状态文件/服务统一为 `zz_` 命名；
- 移除 Pi Desktop App 及产物，`userdata.img` 为无业务 App 的干净镜像；
- 重新构建并验证：系统启动、无锁屏（`zz_unlock_exec`，`zz_screenlock.state apply=ok`）、无 `SystemUI-ScreenLock.hap`、`nwebspawn`、Mesa 软件 EGL（`eglInitialize ok=1`）、hdc TCP 5555 正常。

### Phase 1（已初步落地）

- 产品目录已迁移到 `vendor/ohemu/qemu_arm64_full/`，并同步当前最新产品配置（含 `com.ohos.arkwebcore` 预装）。
- 已从当前可用源码树导出 **43 个补丁** 到 `patches/`，覆盖 42 个项目/主题（见 `patches/README.txt` 与 `patches/series`），包括：
  - 真免锁屏（`applications/standard/hap`、`base/theme/screenlock_mgr`）
  - ArkWeb / WebView / AppKit / 图形栈 / 窗口/组件等适配补丁
  - Mesa `platform_ohos.c`/`eglapi.c` 修改
  - nwebspawn `start-mode: boot` 补丁（`0013b-base-startup-appspawn-nwebspawn.patch`）
  - hdc TCP 参数、设备分区/rootfs 配置、kernel 配置等
- 预编译物料已归集到产品 `prebuilts/`：Mesa 软件 GL（5 个 `.so`）、缺失 NDK 桩（`sdk_libs`）、NAPI stubs、fake VDI、`libuv.so`。
- 产品注入类配置已放入产品目录：`etc/zz/zz_unlock_exec.sh`、`etc/param/zz_dev.para`、`etc/web/web_config.xml`、`init/zz_unlock_exec.cfg`、`init/zz_dbg.cfg`。
- 新增准备脚本：
  - `scripts/apply_patches.sh <OpenHarmony-6.1-LTS> [--check]`
  - `scripts/prepare.sh <OpenHarmony-6.1-LTS> [--force]`

### 后续阶段（见知识库方案文档）

`D:\knowledge-base\oh-workspace\qemu-arm64-linux-full\产品仓库工程改造.md`

- Phase 2：将 `inject_full.py` 的 debugfs 注入迁移为产品 GN `ohos_prebuilt_*` 安装目标；
- Phase 3：`scripts/build_mesa.sh` / `scripts/build.sh` / `scripts/verify.sh` 完整入口；
- Phase 4：从干净 OpenHarmony-6.1-LTS 端到端验证；
- Phase 5：发布与交接。

## 快速使用（Phase 1 准备部分）

```bash
# 1. 拉取干净 OpenHarmony-6.1-LTS
# 2. 复制产品目录并应用补丁
./scripts/prepare.sh /path/to/OpenHarmony-6.1-LTS

# 仅检查补丁是否可应用：
./scripts/apply_patches.sh /path/to/OpenHarmony-6.1-LTS --check

# 3. 在 OpenHarmony 源码树内执行产品构建（阶段 2/3 完成后提供封装 build.sh）
cd /path/to/OpenHarmony-6.1-LTS
./build.sh --product-name qemu-arm64-linux-full ...
```

## 关键设计

- 产品配置与上游源码修改分离：`vendor/ohemu/qemu_arm64_full/` 与 `patches/`；
- 所有预编译物料可追溯，后续提供 `scripts/build_mesa.sh`/stub 构建脚本与校验和；
- 后续目标是消除 debugfs 事后注入，全部由 GN 产品安装目标进入 `system.img`/`vendor.img`；
- 不包含 Pi Desktop App；业务 HAP 由独立流程安装。
