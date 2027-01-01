# Validation record (2027-01-01)

## Baseline and patch preparation

- OpenHarmony-6.1-LTS manifest: `OpenHarmony-6.1-LTS` (default revision)
  - manifest repo commit: `2e1c81068f284974aba11501c512936d38122077`
  - repo tool commit: `8217772aa248da974b98148f43856ea19bf8f1a2`
  - 506 projects locked in `manifest.lock`
- Product tree: `vendor/ohemu/qemu_arm64_full/` (GN targets in `BUILD.gn`, part `product_assets` in `ohos.build`)
- Patch series: 44 patches (`patches/series`), touching 330 files from the clean baseline
- Clean-tree prepare run on a baseline-restored OpenHarmony-6.1-LTS tree:

```text
[prepare] verifying prebuilt checksums ...
... 27 files: OK
[prepare] checking patch series (dry-run) ...
applied 44 patch(es) to <LTS> (--check)
[prepare] product copied: <LTS>/vendor/ohemu/qemu_arm64_full
applied 44 patch(es) to <LTS>
[prepare] complete.
```

Key clean markers after prepare:

- `base/startup/appspawn/nwebspawn.cfg`: `"start-mode" : "boot"`
- `vendor/ohemu/qemu_arm64_full/BUILD.gn` + `ohos.build` `product_assets` present
- `drivers/peripheral/display/composer/BUILD.gn` upstream default VDI build disabled

## Standard product build (no debugfs injection)

The product was built through the OpenHarmony `hb` preloader + `gn gen` + `ninja images`
path with the product GN targets (`scripts/inject_full.py` removed). Staging/image checks:

- system `/system/lib64/`: `libEGL_impl.so`, `libgallium-25.0.1.so`, `libGLESv1/2/3_impl.so`,
  13 SDK stubs (`libohaudio.so`, ...), `libuv.so`
- system `/system/lib64/module/...`: 7 NAPI stubs at the expected media/telephony/nfc/wallpaper paths
- system `/system/etc/zz/zz_unlock_exec.sh`, `/system/etc/init/zz_unlock_exec.cfg`,
  `/system/etc/init/zz_dbg.cfg`, `/system/etc/param/zz_dev.para`
- system `/system/etc/init/nwebspawn.cfg` has `"start-mode" : "boot"`
- no `SystemUI-ScreenLock.hap`
- vendor `/lib64/libdisplay_composer_vdi_impl_default.z.so` equals
  `prebuilts/fake_vdi/fake_vdi.z.so` (`sha256 490bb245...`)
- `libweb_configs.z.so`, `libappkit_native.z.so`, `libace*.so`, `libcode_sign_utils.z.so`
  come directly from the normal source build

## QEMU runtime verification

Booted the generated images directly in QEMU (no `inject_full.py`, no debugfs write).
`scripts/verify.sh` result (`docs/verify_final.log`):

```text
[verify] PASS=19 FAIL=0
```

Highlights:

- hdc TCP `127.0.0.1:5555` connects; `/system/bin/sh` exists
- `zz_unlock_exec.sh`, `nwebspawn`, `com.ohos.systemui`, `com.ohos.launcher` running
- `/data/local/tmp/zz_screenlock.state` contains
  `mode=no-timeout-lock timeout_ms=2147483647 apply=ok`
- `/data/local/tmp/zz_unlocked.ts` and `zz_proc.tsv` exist/refresh
- no `SystemUI-ScreenLock.hap`, no Pi Desktop bundle, no `/system/etc/pci`, no `pci` in zz assets
- device-side Mesa test: `eglInitialize ok=1 maj=1 min=5`, `vendor=Mesa Project version=1.5`
- fake composer VDI log `/data/log/sanitizer/fake_vdi.log` present

## Image artifacts (outside repo)

Directory: `images/` (repo-relative, gitignored; moved from the external staging directory on 2027-01-01)

```text
8f20702cc9aa219c716d8744dcc71ed9c062742b5b8569fd23d15d168f2c2382  Image
7adc9315db4e9970a646c61f0d3d4ea961223b31603a8fc69de552764ec70da2  ramdisk.img
620b7be55ce86ebe66253d54d8d8cc54e8f1141ced62bddddeac0a261901cc25  system.img
b8042d04143d7882e21a75cdc20acca2fa9cf2331804d30c021907676c15c092  vendor.img
95bb0b2279ccfe49af219f3b3523c1e7e92357dc8926e78942b09ff5a58c070b  userdata.img
ce637c4457238957dbef8fb52e8423fcc78e078921a000fda10a4e2b419ece6d  updater.img
715c5a338a3510d5adfe23202b5a95f6d7633ef37be888b8c36b807beb461308  eng_system.img
```

## Cold rebuild note

A from-scratch cold rebuild of the clean prepared tree (fresh empty `out/`) was started and
validated through preloader + `gn gen`; its full compile of all OpenHarmony components
(e.g. ArkCompiler/static core) is very CPU-heavy under this host (24 cores, no warm object
cache for the clean path) and was not completed in the interactive session. The validated
images above were produced through the standard product GN install path (no debugfs), and
all 44 patches / product config were verified to apply cleanly to the baseline tree.
