# Prebuilt provenance and checksums

All prebuilt binaries are tracked under `vendor/ohemu/qemu_arm64_full/prebuilts/`.
`scripts/prepare.sh` verifies `prebuilts/SHA256SUMS` before copying the product into a
target OpenHarmony-6.1-LTS tree.

| Path | Contents | Source / build | License / notes |
|---|---|---|---|
| `prebuilts/mesa/` | `libEGL_impl.so`, `libgallium-25.0.1.so`, `libGLESv1_impl.so`, `libGLESv2_impl.so`, `libGLESv3_impl.so` | Built from patched `third_party/mesa3d` (Mesa 25.0.1, softpipe) with `scripts/build_mesa.sh` | Mesa MIT-style license; `libGLESv1_impl.so` / `libGLESv3_impl.so` are copies of `libGLESv2_impl.so` needed by the OHOS GLES wrappers |
| `prebuilts/fake_vdi/fake_vdi.z.so` | Fake display composer VDI | Built from `scripts/fake_composer_vdi.cpp` with `scripts/build_stubs.sh` | Project-local test/emulation helper; installed as vendor `lib64/libdisplay_composer_vdi_impl_default.z.so`. Upstream composer VDI build is disabled by patch `0020b-drivers-peripheral-display-composer.patch` |
| `prebuilts/napi_stubs/` | 7 NAPI stubs: audio, media, telephony observer/radio/sim, nfc controller, wallpaper | Built from `scripts/stub_napi.cpp` with `STUB_MODULE` defines in `scripts/build_stubs.sh` | Project-local fallback modules; installed into `/system/lib64/module/...` |
| `prebuilts/sdk_libs/` | 13 NDK sysroot stub libraries (avplayer, native_avscreen_capture, native_drm, native_media_*, ohaudio, ohavsession, telephony_data, telephony_radio) | Extracted from the official OpenHarmony 6.1.0.31 Release SDK archive `native-linux-x64-6.1.0.31-Release.zip` (`OpenHarmony_6.1.0.31_sp2-20260529_010158-ohos-sdk-full_6.1-LTS`) | OpenHarmony/Apache-2.0; `libnative_window.so` is deliberately excluded because the real implementation lives in `/system/lib64/chipset-sdk-sp/` and the SDK stub shadows it |
| `prebuilts/libuv/libuv.so` | libuv runtime | Built from the OpenHarmony build environment `third_party/libuv` | MIT-style; hash recorded in `prebuilts/SHA256SUMS` |
| `tests/mesa/test_egl.c` / `test_egl` | Device-side EGL smoke test | `scripts/build_stubs.sh` | Project-local; used by `scripts/verify.sh` |

`prebuilts/SHA256SUMS` covers all 27 binary files. Rebuilding Mesa or the stubs updates the
corresponding prebuilts and regenerates this checksum file:

```bash
# inside the Docker build container (or any environment with the OHOS toolchain/prebuilts)
scripts/build_mesa.sh /path/to/OpenHarmony-6.1-LTS
scripts/build_stubs.sh /path/to/OpenHarmony-6.1-LTS
```

Build prerequisites for Mesa: Python 3, `meson==1.3.2`, `mako`, and a product build tree
that has produced `out/qemu-arm-linux/obj/third_party/musl`.
