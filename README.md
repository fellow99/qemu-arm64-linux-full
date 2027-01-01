# qemu-arm64-linux-full

OpenHarmony-6.1-LTS 的 `qemu-arm64-linux-full` 产品工程。

- 产品目录：`vendor/ohemu/qemu_arm64_full/`（标准 OpenHarmony vendor 产品结构，含 GN 安装目标）
- 源码补丁：`patches/`（`patches/series` 有序列表，44 个 patch，相对干净 OpenHarmony-6.1-LTS）
- 构建/验收脚本：`scripts/`
- 预编译物料：`vendor/ohemu/qemu_arm64_full/prebuilts/`（含 `SHA256SUMS`，来源见 `docs/prebuilts.md`）
- 基线锁定：`manifest.lock`（OpenHarmony-6.1-LTS manifest `2e1c8106...`，506 个项目 revision）
- 构建产物镜像不在本仓库，当前验证产物位于：
  `D:\oh-workspace\qemu-arm64-linux-full-images\images\`

## 已完成的改造阶段

### Phase 0（已完成）

- 清理参考产品/厂商命名空间前缀（`pci-`/`pci_`/`com.pci`/`pci-th-`/`pci_th_` 等 → `zz_`）；
- 移除 Pi Desktop App 及产物，`userdata.img` 为无业务 App 的干净镜像；
- 重新构建并验证：系统启动、无锁屏（`zz_unlock_exec`，`zz_screenlock.state apply=ok`）、无 `SystemUI-ScreenLock.hap`、`nwebspawn`、Mesa 软件 EGL、hdc TCP 5555 正常。

### Phase 1（已完成）

- 产品目录迁移到标准位置 `vendor/ohemu/qemu_arm64_full/`；
- 从修改后的源码树导出 44 个源码补丁到 `patches/`（`series` + `README.txt` 映射），覆盖真免锁屏、ArkWeb/WebView、AppKit、图形/窗口、Mesa、hdc、kernel、nwebspawn、composer VDI 等；
- 预编译物料归集到产品 `prebuilts/` 并生成 `SHA256SUMS`；
- 新增 `scripts/apply_patches.sh`、`scripts/prepare.sh`；
- 新增 `.gitignore`、`.gitattributes`、`manifest.lock`。

### Phase 2（已完成）

`inject_full.py` 的 debugfs 注入项已全部迁移为标准 GN 产品安装目标
（`vendor/ohemu/qemu_arm64_full/BUILD.gn` + `ohos.build` 的 `product_assets`）：

- Mesa 5 个软件 GL 库 → `system/lib64`
- SDK NDK 桩 13 个（不含 `libnative_window.so`）→ `system/lib64`
- NAPI stubs 7 个 → `system/lib64/module/...`
- `libuv.so` → `system/lib64`
- fake display composer VDI → vendor `lib64/libdisplay_composer_vdi_impl_default.z.so`（同时用 patch `0020b` 关闭上游默认 VDI 构建）
- `zz_unlock_exec.sh`、`zz_unlock_exec.cfg`、`zz_dbg.cfg`、`zz_dev.para` → `system/etc/...`
- `web_config.xml`、`libweb_configs.z.so`、`libappkit_native.z.so`、`libace*`、`libcode_sign_utils.z.so` 由源码补丁 + 正常构建直接产出，不再事后注入
- `install_list.json`（含 `com.ohos.arkwebcore`）由产品 `preinstall-config` 安装
- `nwebspawn.cfg` `start-mode: boot` 由源码补丁 `0013b` 生效
- `SystemUI-ScreenLock.hap` 由 `0001` 补丁移除

`scripts/inject_full.py` 已删除；标准产品构建后直接得到最终镜像。

### Phase 3（已完成）

- `scripts/prepare.sh <LTS_DIR> [--force]`：校验 prebuilts SHA256 → 补丁 dry-run → 复制产品目录 → 顺序应用补丁 → 校验关键标记
- `scripts/build.sh <LTS_DIR>`：hb preloader/gn gen → 修复链接池 depth=4 → ninja `images`（支持 `JOBS`/`CORE_RANGE`/`COPY_TO`）
- `scripts/build_mesa.sh`：从 `third_party/mesa3d` 构建 softpipe Mesa 并更新预编译物料与校验和
- `scripts/build_stubs.sh`：从源码构建 fake VDI、7 个 NAPI stub、`test_egl` 并更新校验和
- `scripts/run_full_qemu.ps1`：启动 QEMU（默认镜像目录 `D:\oh-workspace\qemu-arm64-linux-full-images\images`，可用 `-ImagesDir` 覆盖；VNC `127.0.0.1:5901`，hdc `127.0.0.1:5555`，monitor `127.0.0.1:14444`）
- `scripts/verify.sh`：通过 hdc 验收启动、免锁屏、服务、Mesa EGL、无 Pi Desktop/无 `pci` 残留等 19 项

### Phase 4（验证记录见 `docs/validation.md`）

- 干净 OpenHarmony-6.1-LTS 树 → `prepare.sh`（44 patches clean apply）→ `build.sh` → 不运行任何 debugfs 注入 → QEMU 启动 → `verify.sh` 全通过；详见 `docs/validation.md`。

## 快速开始

```bash
# 1. 拉取干净 OpenHarmony-6.1-LTS 并进入 Docker 构建容器
#    （容器内挂载源码与 out；repo 工程目录可挂载/复制进容器）

# 2. 准备：校验预编译物料、应用产品与补丁
./scripts/prepare.sh /path/to/OpenHarmony-6.1-LTS

# 3. 构建：等价于标准 build.sh --product-name qemu-arm64-linux-full
./scripts/build.sh /path/to/OpenHarmony-6.1-LTS

# 可选：把镜像复制到宿主机验收目录
COPY_TO=/images/out ./scripts/build.sh /path/to/OpenHarmony-6.1-LTS

# 4. 启动 QEMU（宿主机 PowerShell / Git Bash）
powershell -ExecutionPolicy Bypass -File scripts/run_full_qemu.ps1 \
  -ImagesDir D:\oh-workspace\qemu-arm64-linux-full-images\images

# 5. 验收（hdc 需可连接 127.0.0.1:5555）
./scripts/verify.sh
```

`scripts/build.sh` 内部参数（已封装）：

```text
hb build --product-name qemu-arm64-linux-full \
  --no-prebuilt-sdk=true --prebuilt-sdk=true --load-test-config=false \
  --skip-partlist-check=true --deps-guard=false \
  --ninja-args=-j20 --gn-args 'linux_kernel_version="linux-5.10"'
```

## 关键设计

- 产品配置与上游源码修改分离：`vendor/ohemu/qemu_arm64_full/` 与 `patches/`；
- 所有预编译物料可追溯：来源/构建脚本/许可证/校验和见 `docs/prebuilts.md`；`prepare.sh` 强制校验；
- 构建产物不再需要 debugfs 注入；
- 不包含 Pi Desktop App；业务 HAP 由独立流程安装；
- 基线锁定在 `manifest.lock`，升级 LTS 时需重放并验证 patch series；
- 已知非致命问题与技术债见 `docs/known-issues.md`。
