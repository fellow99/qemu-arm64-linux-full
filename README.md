# qemu-arm64-linux-full

OpenHarmony-6.1-LTS 的 `qemu-arm64-linux-full` 产品工程。

- 产品目录：`vendor/ohemu/qemu_arm64_full/`（标准 OpenHarmony vendor 产品结构，含 GN 安装目标）
- 源码补丁：`patches/`（`patches/series` 有序列表，44 个 patch，相对干净 OpenHarmony-6.1-LTS）
- 构建/运行/验收脚本：`scripts/`（全部为 bash）
- 预编译物料：`vendor/ohemu/qemu_arm64_full/prebuilts/`（含 `SHA256SUMS`，来源见 `docs/prebuilts.md`）
- 基线锁定：`manifest.lock`（OpenHarmony-6.1-LTS manifest `2e1c8106...`，506 个项目 revision）
- 构建产物镜像不在本仓库，当前验证产物位于：`images/`

## 关键设计

- 产品配置与上游源码修改分离：`vendor/ohemu/qemu_arm64_full/` 与 `patches/`；
- 所有预编译物料可追溯：来源/构建脚本/许可证/校验和见 `docs/prebuilts.md`；`prepare.sh` 强制校验；
- 构建产物不再需要 debugfs 注入；
- 业务 HAP 由独立流程安装；
- 基线锁定在 `manifest.lock`，升级 LTS 时需重放并验证 patch series；
- 已知非致命问题与技术债见 `docs/known-issues.md`。

## 快速开始

```bash
# 1. 拉取干净 OpenHarmony-6.1-LTS 并进入 Docker 构建容器
#    （容器内挂载源码与 out；repo 工程目录可挂载/复制进容器）

# 2. 准备：校验预编译物料、应用产品与补丁
./scripts/prepare.sh ../OpenHarmony-6.1-LTS

# 3. 构建：等价于标准 build.sh --product-name qemu-arm64-linux-full
./scripts/build.sh ../OpenHarmony-6.1-LTS

# 可选：把镜像复制到宿主机验收目录
COPY_TO=./artifacts/images ./scripts/build.sh ../OpenHarmony-6.1-LTS

# 4. 启动 QEMU（Git Bash；默认使用仓库 images/ 目录）
./scripts/run_full_qemu.sh

# 可选：自定义镜像目录或 QEMU 参数
./scripts/run_full_qemu.sh --images-dir ./images
./scripts/run_full_qemu.sh --help

# 5. 验收（hdc 需可连接 127.0.0.1:5555；hdc 不在 PATH 时可用 HDC_BIN 指定）
./scripts/verify.sh
```

`scripts/build.sh` 内部参数（已封装）：

```text
hb build --product-name qemu-arm64-linux-full \
  --no-prebuilt-sdk=true --prebuilt-sdk=true --load-test-config=false \
  --skip-partlist-check=true --deps-guard=false \
  --ninja-args=-j20 --gn-args 'linux_kernel_version="linux-5.10"'
```

## License

[MIT](LICENSE) © 2026 fellow99
