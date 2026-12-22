# Device info (captured 2026-12-20 over adb)

This is an **Amazon Fire TV (Fire OS) TCL set on MediaTek silicon**, not Google TV.
The Realtek RT75 / Google TV firmware listed in CLAUDE.md does **not** apply to this TV.

| Property | Value |
|---|---|
| Model (`ro.product.model`) | `AFTMA475B1` |
| Device / codename | `ginzaeu` (Lab126 project `ginzaeu_fireos_ship_8186`) |
| Manufacturer / brand | Amazon / Amazon |
| Fire OS | **Fire OS 8.1.8.6** (`ro.build.version.fireos` = 8.0) |
| Android base | **Android 11**, SDK 30 |
| Build | `RS8186.3976N` |
| Fingerprint | `Amazon/ginzaeu/ginzaeu:11/RS8186.3976N/0033085687940:user/amz-p,release-keys` |
| Security patch | 2025-12-01 |
| SoC | **MediaTek MT5896** (`ro.hardware=mt5896`, `ro.board.platform=merak`) |
| CPU | 4 × Arm Cortex-A55 (CPU part `0xd05`), **32-bit userspace** (`armeabi-v7a`) |
| RAM | **1.8 GB** (1,822,916 kB) + 700 MB zram swap |
| Storage | eMMC; `/data` 8.7 GB, 29 % used (not a problem) |
| Boot device | `1c660000.mtk-mmc-fcie` |

## Input devices (`getevent -pl`)

| Node | Name | Meaning |
|---|---|---|
| event5 | Amazon Fire TV Remote | **Bluetooth LE HID remote** (the one in use) |
| event6 | amzkeyboard | virtual keyboard |
| event4 | kcmouse | virtual mouse |
| event3 | amazon_touch | virtual touch |
| event2 | mediatek,cec | HDMI-CEC key events |
| event1 | MTK TV KEYPAD | buttons on the TV itself |
| event0 | MTK Smart TV IR Receiver | IR receiver (present, but the Fire TV remote uses BLE) |

Bluetooth: one bonded LE device (the remote). `/proc/bus/input/devices` is not readable as `shell`.

## Freely / broadcast stack

There's no separate "Freely" package. The broadcast and HbbTV side is a set of privileged system apps
in `/system_ext/priv-app`, running under Fire OS (not in a separate OS):

| Package | Role (likely) |
|---|---|
| `com.amazon.tv.livetv` (updated in `/data/app`) | Fire TV Live TV UI |
| `com.amazon.mediatek.livetv` (`MtkLiveTv`) | MediaTek tuner / live TV app |
| `com.mediatek.dtv.tvinput.framework.server` | MediaTek TV Input Framework server |
| `com.amazon.tv.channelscan` | channel scanning |
| `com.vewd.core.service`, `.tis`, `.tvapp`, `.opapp`, `.fvpplayer` | **Vewd HbbTV engine**. `tis` = TV Input Service, `opapp` = HbbTV operator app, `fvpplayer` = Freeview Play player. **Freely is most likely delivered through this stack** (Freely is HbbTV-based). |
| `org.obs.mhegservice` | MHEG-5 (UK digital teletext/interactive) |

Running at capture time: `com.vewd.core.tis:universal_player`, `com.vewd.core.service:browser_process`,
`com.vewd.core.service:privileged_process0`.

Still to confirm: launch Freely and watch `dumpsys activity top` / `ps` to see which of these hosts it.

## Third-party apps installed

YouTube, Netflix, Disney+, NOW (beta), BBC iPlayer, BBC Sounds, ITVX, Channel 4, My5 (Demand5), UKTV (Dave),
discovery+, Pluto TV, Spotify, Steam Link, AirScreen, Downloader, Fire Notifications (cyberdream), plus two Amazon
"rialto" web-app wrappers (installed 2026-12-02).

---

<sub>tcl_tv v0.1.0 · https://github.com/andyb2000/tcl_tv · Author: Andy Brown (https://github.com/andyb2000) and contributors · Licence: CC BY-SA 4.0</sub>
