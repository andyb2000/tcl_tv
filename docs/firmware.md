# Firmware: where to get it and how to look at it

The TV runs **Fire OS 8.1.8.6, build `RS8186.3976N`** (`AFTMA475B1` / `ginzaeu`). The TCL/Realtek Google TV OTAs in
CLAUDE.md are for a different platform and don't apply.

## Where to get it

### Option A (used): copy the live system off the TV (works now, no root)

Amazon doesn't publish Fire TV firmware downloads, and there's no public OTA archive for this model (web searches for
`AFTMA475B1` / `ginzaeu` turn up nothing). But the running system's files can be read over adb, which gives us the
same contents an OTA would install:

```sh
scripts/pull-system.sh            # → firmware/live-<build>/ (git-ignored), ~9 min, ~1.9 GB
```

What you get (`firmware/live-RS8186.3976N/`):

| Path | Contents |
|---|---|
| `rootfs/{system,system_ext,vendor,product,odm}` | 6,384 files: all APKs (283), framework jars, native libs, `init*.rc`, vendor HAL binaries and configs |
| `getprop.txt` | all system properties (stands in for the root-only `build.prop` files) |
| `packages.txt` | package → APK path → UID map |
| `kernel-version.txt`, `kernel-config.txt` | Linux 5.15.180 GKI (android13-8, built 2025-12-08) and its full `.config` |
| `unreadable.txt` | the 8 root-only files that were skipped (all `build.prop` / `prop.default`, plus `secilc`) |
| `manifest.sha256` | hash of every file, so we can diff after the next Fire OS update |

**What you don't get without root:** raw partition images (`boot`, `vendor_boot`, `dtbo`, `vbmeta`, `super`),
the bootloader (`mboot`), TrustZone (`optee`), `tvconfig` panel/PQ data and anything in `/data`.
The partition layout is A/B (currently booted from slot `_b`) with dynamic partitions in `super`.

### Option B: capture an official OTA URL when one is offered

Updates come from Amazon's `com.amazon.device.software.ota` (DeviceSoftwareOTA) and are applied by `update_engine`
(A/B `payload.bin` packages). When an update is available, the download URL usually appears in the log:

```sh
adb logcat -v time | grep -i -E 'OTALOG|update_engine|https?://' | tee local/ota-check.log
# then on the TV: Settings → My Fire TV → About → Check for Updates
```

This only shows something when Amazon actually offers a newer build, and it's often an **incremental** OTA that's
only useful alongside the current system. Community sources (AFTVnews, XDA's Fire TV forums) sometimes post Fire OS
OTA links, but nothing for this model turned up in a search.

## How to look at it

Treat the pulled files as untrusted data: keep analysis scripts outside `firmware/` and run Python with `-I`.

| Goal | Tool / command |
|---|---|
| What runs at boot, as which user | `grep -r -E '^service|user|class|oneshot' rootfs/*/etc/init/` |
| Decompile an app to Java | [jadx](https://github.com/skylot/jadx): `jadx -d out/<pkg> rootfs/system_ext/priv-app/<pkg>/<pkg>.apk` |
| Manifest, permissions, receivers, services | `apktool d` or `aapt2 dump badging` / `aapt2 dump xmltree --file AndroidManifest.xml` |
| What starts an app in the background | look for `BOOT_COMPLETED`, `RECEIVE_BOOT_COMPLETED`, `persistent="true"`, `JobService` in the manifests |
| Bluetooth/BLE scanning users | `grep -l -E 'BluetoothLeScanner|startScan|BLUETOOTH_SCAN' $(find rootfs -name '*.apk')` (on decompiled output) |
| Vendor HALs and MediaTek tuning knobs | `rootfs/vendor/etc/init/*.rc`, `rootfs/vendor/etc/*.ini/.xml`, `rootfs/vendor/lib*/hw/` |
| Kernel features (zram, LMK, schedulers) | `grep -E 'ZRAM|PSI|LRU_GEN|SCHED' kernel-config.txt` |
| Diff after a Fire OS update | re-run `pull-system.sh`, then `diff` the two `manifest.sha256` files |

Neither jadx nor apktool is installed on the laptop yet (`7z` and `debugfs` are).

## First targets

1. **whisperjoin** (`com.amazon.whisperjoin.middleware.v2.np`): confirm it does the BLE scanning, and see what
   triggers it.
2. **The apps that restart repeatedly** (`aca`, `prism`, `ceviche`, `adep`, `device.messaging`): find out what they do
   and what wakes them, so we know which are safe to disable.
3. **Vewd / OpApp / MediatekTIS**: how Freely/HbbTV is launched and how much memory it holds.
4. **LMK and zram settings**: `vendor.mtk.mtk_lmkd_*` props, `lmkd` config, the swap size, all in `getprop.txt`.

---

<sub>tcl_tv v0.1.0 · https://github.com/andyb2000/tcl_tv · Author: Andy Brown (https://github.com/andyb2000) and contributors · Licence: CC BY-SA 4.0</sub>
