# Known issues and technical debt

These are known non-blocking issues/limitations after the Phase 2-4 refactor.

1. **Launcher rendering**: `com.ohos.launcher` logs `findWindow errCode: 1300002` and its
   main UI is not rendered correctly under QEMU (Tux background is shown). Screen unlock and
   SystemUI lifecycle are functional.
2. **`bootevent.boot.completed` is not set** in this product. `nwebspawn.cfg` therefore uses
   `"start-mode" : "boot"` via patch `0013b-base-startup-appspawn-nwebspawn.patch`.
3. **AppFreeze under TCG**: the product parameter file sets
   `persist.sys.appfreeze.disable = "1"` (`etc/param/zz_dev.para`) because loading web
   components exceeds the 6s watchdog threshold under emulation.
4. **userdata size**: the product build creates the standard 2.0G clean `userdata.img`.
   Installing large business HAPs (for example a 132M Pi Desktop + payload) may need a 4G
   userdata image prepared outside the product image build. The system product stays clean
   and contains no business App/payload.
5. **Mesa prerequisites**: `scripts/build_mesa.sh` uses `meson==1.3.2` and `mako`; the script
   installs them with `pip --user` if missing. Softpipe under TCG is slow (~40-60s for first
   ArkWeb frame).
6. **Legacy product naming**: no `pci-`/`pci_`/`com.pci`/`pci_th_` assets remain in the
   product; `zz_` is the local overlay namespace. Hardware PCI bus kernel messages are
   unrelated and untouched.
7. **AOSP/OpenHarmony `WEB_SUPPORTED` adaptation**: patch `0016-base-web-webview.patch`
   carries the existing ArkWeb/webview ABI/header adaptation. It is isolated in patch form
   for future upstream cleanup.
8. **Signed HAPs**: DevEco debug signing materials are not part of this system product.
   OpenHarmony QEMU images accept OpenHarmony release/crowdtesting self-signed packages
   (`OpenHarmony.p12` / `profile_release.p7b` from the command-line SDK).
9. **SELinux**: some test/emulation paths rely on root services and permissive-like
   `zz_` service configuration; production hardening would add proper SELinux policy.
10. **Prebuilt SDK stubs**: the 13 sysroot stubs are needed only because the local build
    runs with `--no-prebuilt-sdk=true`. Once a full prebuilt SDK is available, these can be
    dropped in favor of normal SDK linkage.
