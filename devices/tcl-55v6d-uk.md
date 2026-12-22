# TCL 55V6D-UK (Fire TV model AFTMA475B1, `ginzaeu`)

Captured 2026-12-20 over adb from a retail UK set. Details and method: [docs/device-info.md](../docs/device-info.md).

| Property | Value |
|---|---|
| TV model (`ro.product.oemmodel`) | `TCL_55V6D-UK` |
| Brand / manufacturer | Amazon / Amazon (TCL panel and chassis, Amazon software) |
| Fire TV model (`ro.product.model`) | `AFTMA475B1` |
| Device codename (`ro.product.device`) | `ginzaeu` (Lab126 project `ginzaeu_fireos_ship_8186`) |
| Fire OS version | Fire OS 8.1.8.6 (`ro.build.version.fireos` = 8.0) |
| Android version / SDK | 11 / 30 |
| Build | `RS8186.3976N` |
| Security patch | 2025-12-01 |
| SoC (`ro.hardware` / `ro.board.platform`) | `mt5896` / `merak` (MediaTek MT5896) |
| CPU | 4 × Arm Cortex-A55 (CPU part `0xd05`) |
| ABIs | `armeabi-v7a,armeabi` (**32-bit userspace**) |
| Kernel | Linux 5.15.180 (Android GKI, android13-8) |
| RAM | **1.8 GB** (1,822,916 kB) |
| zram swap | 700 MB (MediaTek hardware compression) |
| /data storage | 8.7 GB, 29 % used |
| LMK file-cache thresholds | `filecache_low_kb=563200`, `filecache_min_kb=491520`, `ro.lmk.low_perf_device=true` |
| IR protocol (`ro.odm.ir.protocol`) | `rc5` (UK/DE) |
| Remote | Amazon Fire TV Remote, **Bluetooth LE** HID, except **Power, which is IR: RC5 address 26, command 12** (scancode `0x1a0c`). The IR receiver is present too. |
| Broadcast / HbbTV | Vewd HbbTV engine (`com.vewd.core.*`), MediaTek live TV, MHEG-5. Freely runs as an HbbTV OpApp in Vewd. |

## How it behaves

- **Sluggish, because memory is short.** About 1.3 GB is in use at idle. Amazon's memory killer starts killing
  apps once the file cache falls below ~550 MB, so background services are killed and relaunched all day.
  See [docs/analysis-2026-12-20.md](../docs/analysis-2026-12-20.md).
- **Freely uses ~450 MB and ~56 % CPU while playing.** The launcher is killed, so pressing Home afterwards takes
  ~15 s. See [docs/freely-2026-12-20.md](../docs/freely-2026-12-20.md).
- **The remote was not losing presses.** In a 30-press test every press reached the TV. The lag was the TV being
  busy. See [docs/remote-test-2026-12-20.md](../docs/remote-test-2026-12-20.md).
- The load average sits at ~20 even when idle. That comes from MediaTek kernel threads, so ignore it and look at
  `top` idle % instead.

## Changes tried

See [docs/changes.md](../docs/changes.md): animation scales set to 0.5; whisperjoin v1/v2, ceviche,
wirelessmetrics, kindleconnect and hybridadidservice disabled. `com.amazon.diode` can't be disabled (protected).

---

<sub>tcl_tv v0.1.0 · https://github.com/andyb2000/tcl_tv · Author: Andy Brown (https://github.com/andyb2000) and contributors · Licence: CC BY-SA 4.0</sub>
