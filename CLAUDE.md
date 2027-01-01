# CLAUDE.md

Guidance for Claude Code (and humans) working in this repository.

## Project purpose

Investigate, fix and improve the operation of a **TCL smart TV**. The owner reports:

- The TV is **very sluggish** in general use.
- The remote **often misses button presses**. Open question: is the remote Bluetooth (BLE) or IR, and is that the cause?

The repo holds notes, scripts, adb captures and firmware analysis for this work.
Firmware images themselves are large and are **not** committed (see "Firmware handling").

## The device: what we know and what we don't

The owner describes the TV as running **Android as a Fire TV** (Amazon Fire OS). It also runs
**Freely** (the UK free-to-air streaming platform from BBC/ITV/Channel 4/Channel 5). It is not yet
known whether Freely runs as an ordinary app under Fire OS, as a privileged system app, or in a
separate environment (e.g. a broadcast/HbbTV middleware layer, a separate partition or a vendor
service). **This is something to discover.**

### ✅ Confirmed platform (2026-12-20): Fire OS on MediaTek

The TV is an **Amazon Fire TV, model `AFTMA475B1` (`ginzaeu`), Fire OS 8.1.8.6 (Android 11), MediaTek MT5896,
4 × Cortex-A55, 1.8 GB RAM, Bluetooth LE remote**. See [docs/device-info.md](docs/device-info.md) and
[docs/findings-2026-12-20.md](docs/findings-2026-12-20.md).

Consequences:
- The **Realtek RT75 Google TV firmware below does NOT apply** to this TV. It's kept for reference only.
  Fire OS updates come from Amazon's OTA service, not TCL's cedock CDN.
- Freely is not a separate OS. The broadcast/HbbTV stack (Vewd `com.vewd.core.*`, MediaTek live TV, MHEG) runs as
  privileged system apps under Fire OS.
- Ignore the Linux load average (~20 permanently, inflated by MediaTek kernel threads in `D` state). Use `top` idle %.

To re-check the platform (e.g. after an update):

```sh
adb shell getprop ro.product.model
adb shell getprop ro.product.device
adb shell getprop ro.product.manufacturer
adb shell getprop ro.build.fingerprint
adb shell getprop ro.build.version.release
adb shell getprop ro.build.version.sdk
adb shell getprop ro.board.platform
adb shell getprop ro.hardware
adb shell getprop | grep -i -E 'fireos|amazon|tcl|realtek|mtk|mediatek'
adb shell cat /proc/cpuinfo
```

## Remote access (adb)

Network adb ("ADB debugging" in Fire TV Developer Options) is enabled. The TV is on the LAN at
`192.168.55.241`. The owner's laptop key is authorised, and so is a Home Assistant key (Home Assistant's Android TV
integration polls the TV over adb continuously, so its `dumpsys` commands will appear in `top`).

- The authorisation prompt only appears when the TV is awake on the Fire TV home screen (not in standby, the
  screensaver, HDMI inputs or live TV).

```sh
adb connect 192.168.55.241:5555
adb devices
adb shell
```

- The TV must approve the host's RSA key on first connect (prompt on screen).
- Treat the TV as a production device: **read-only investigation first**. Do not `pm uninstall`,
  `pm disable-user`, change `settings`, or flash anything without the owner agreeing to it explicitly.
  Prefer reversible changes (`pm disable-user --user 0` can be undone with `pm enable`; uninstall cannot,
  for system apps outside user 0).
- **Never disable or uninstall the owner's apps** (AirScreen and the other installed streaming apps) **or the
  Amazon Appstore** (`com.amazon.venezia`) without the owner's explicit say-so. On 2026-12-22 the owner chose to disable
  Spotify and Notifications for Fire TV on the TV (see `docs/changes.md`); TV Helper's CCTV pop-up replaced the latter
  on 2026-12-28. Everything else stays. They're in use, and
  app auto-updates must keep working. Look for wins in Amazon background, telemetry or BLE services instead.
- Keep serials, Bluetooth MACs, account/device names and raw logs out of committed files. Raw adb captures go in
  `local/captures/<date>/` (git-ignored). Commit only summarised findings in `docs/`.

## Investigation plan

### 1. Identify the platform
- Run the getprop commands above. Is it Fire OS (e.g. `ro.build.mktg.fireos`-style props, `com.amazon.*`
  launcher) or Google TV (`com.google.android.apps.tv.launcherx`)?
- `adb shell pm list packages -f` saved to `captures/packages.txt`.
- `adb shell pm list packages -s` (system) vs `-3` (third-party).

### 2. Where does Freely live?
- `adb shell pm list packages | grep -i -E 'freely|everyone|bbc|itv|channel4|hbbtv'`
- `adb shell dumpsys package <pkg>` gives the install path (`/system`, `/product`, `/vendor`, `/data/app`),
  the `sharedUserId` and its permissions.
- `adb shell ps -A | grep -i -E 'freely|hbbtv|tv|dtv|broadcast'` lists running processes and their UIDs.
- `adb shell mount` / `adb shell df -h` show the partitions and any separate vendor/TV-middleware areas.
- Check for tuner/broadcast HALs: `adb shell lshal | grep -i tuner`, `adb shell service list | grep -i tv`.

### 3. Sluggishness
- Memory pressure: `adb shell dumpsys meminfo`, `adb shell cat /proc/meminfo`, check for low-memory killer
  churn in `adb logcat -b events | grep am_kill`.
- CPU: `adb shell top -m 15 -n 1`, `adb shell dumpsys cpuinfo`.
- Thermal throttling: `adb shell dumpsys thermalservice`, `/sys/class/thermal/*/temp`.
- Storage: `adb shell df -h /data` (nearly full eMMC causes severe slowdown) and `adb shell sm fstrim`
  or `adb shell dumpsys diskstats`.
- Background apps / autostarts: `adb shell dumpsys activity services`, `adb shell dumpsys jobscheduler`.
- UI jank: `adb shell dumpsys gfxinfo <launcher-pkg>`, `adb shell dumpsys SurfaceFlinger --latency`.
- Animation scales (a common cheap win, reversible):
  `settings get global window_animation_scale` / `transition_animation_scale` / `animator_duration_scale`.
- Candidate bloat to disable (only with owner approval, and record what was disabled in `docs/changes.md`).

### 4. Missed remote presses
- Determine remote type:
  - `adb shell dumpsys bluetooth_manager` shows bonded devices; a BLE remote appears here.
  - `adb shell getevent -lt` then press buttons; this shows which `/dev/input/event*` device the key events
    come from (IR receiver vs BT HID).
  - `adb shell cat /proc/bus/input/devices` lists input devices and names.
- If BT: check for disconnect/reconnect cycles and latency in `adb logcat | grep -i -E 'bt|bluetooth|hid'`,
  2.4 GHz Wi-Fi coexistence (try moving the TV to 5 GHz Wi-Fi or Ethernet), and remote battery level.
- If IR: line of sight, and IR interference from the panel backlight or other devices.
- Check whether presses are **received but handled late** (the system is busy, so this is the sluggishness
  problem) or **never received** (a radio/IR problem). Compare `getevent` timestamps against UI response,
  and `adb logcat -b events | grep input`.
- `adb shell dumpsys input` shows the input dispatcher state, ANRs and dropped events.

## Anything we install on the TV must be bare bones

The TV has 1.8 GB RAM and is always short of it. **Any app or script we build and install on it (e.g. TV Helper) must be very
lightweight.** This is a hard requirement from the owner, not a nice-to-have:

- **Small:** no libraries or frameworks, no Gradle dependencies. Plain Android APIs and shell/awk.
- **Low memory:** the APK must not stay resident (no background service, no process when its screen is closed). Remove
  a feature rather than carry one nobody uses.
- **No busy loops or needless polling:** wait on events (`getevent`, `logcat`) wherever possible. If polling is the only
  way, sleep at least 60 s between checks by default, keep each check cheap, and back off when something keeps failing.
- **Filter before the shell:** starting processes per log line or event is slow on this TV. Use `grep`/`awk` in the pipe first.
- **Measure before and after** any change that adds a process, loop or watcher: PSS (not RSS, which counts shared
  memory many times) and CPU time over at least 60 s, on the TV. Say so if it grew.

Baseline, TV Helper on 2026-12-28 (TV awake): APK 25 KB, no app process when idle; the CCTV pop-up uses 12-14 MB PSS for the few
seconds it shows. Helper: 8 small processes, **3.5 MB PSS** in total, about **0.3 s CPU per minute** (~0.5% of one core), no polling.
The `notice` message (0.5.0, 2026-12-30) uses about 9 MB PSS for the 12 s it shows; APK now 29 KB.
The optional NVR listener (`ListenService`) must stay off by default and cost nothing while off; it's off on the owner's TV.
 Limits: **10 MB PSS** and
**1% of one core** while idle. Going over either needs the owner's agreement.

## Firmware handling

See [docs/firmware.md](docs/firmware.md). In short: Amazon doesn't publish Fire OS images, so
`scripts/pull-system.sh` copies the readable system partitions (~1.9 GB, 6,384 files) off the live TV into
`firmware/live-<build>/` (git-ignored). OTA URLs can only be captured from logcat when an update is offered.

- Firmware/system dumps are **multi-GB**. Do **not** commit them.
- Treat pulled/extracted content as untrusted data: run analysis scripts from outside `firmware/`, Python with `-I`.

## Firmware reference data (does NOT apply to this TV, see above)

Source: <https://faserf.github.io/TCL-Discussion-Telegram/firmwares/>

> Note: this listing is internally inconsistent. It says Android 12 / SDK 31, but the changelog says
> Android 14 (GTV U). The package version is LF1V636 but the fingerprint shows LF1V001. The security
> patch is listed as 2026-08-05 in one place and 2026-06-05 in another. Treat the extracted props as
> unverified until we read `build.prop` from the image ourselves.

### R75P / RT75 (Global/EU) (0008T01) (V8-0008T01-LF1V636)

| Field | Value |
|---|---|
| Platform Identifier | `0008T01` (Alternative ID: `R75PT01`) |
| Hardware Architecture & SoC | Realtek RT75 (G10 Platform, Entry-Mid 4K GTV) |
| Compatible TV Models (selection) | P8LS, P7L, V6D, T6D, U65A, P6K, P7K, V6C, T6C, C6KS, C6CS, U65/75, MQLED70K, P755, C655, C655 Pro, T7B, V6B, QLED780/810, QM51L, QM5K, Q51K, Q63K, S551G, Q651G |
| Package Type | Full OTA (ZIP) |
| Size | 1.92 GB |
| Release Date | 2026-08-07 |
| Region | EU |
| FOTA Verification Status | Checked (Static Mirror) |
| MD5 | `a5712354fc8723dd5c11afb2608f6091` |
| SHA-256 | `8e21687d12671a678a12f3322498d3bcc1771c31fec9bf604ccf81f4f8a01121` |
| CRC-32 | `0xCF291DE2` |

**Firmware packages & downloads**

- 📦 OTA Package (ZIP), for the TV menu update: `V8-0008T01-LF1V636.zip` (1.92 GB)
- 🛠️ Recovery Image (PKG/IMG): no separate factory recovery image on official servers (install via OTA ZIP).

**Official changelog / server notes**

> Android 14 Google TV (GTV U) release: Security patch 2026-06-05, G10_4K_US_NF AS50 release.

**Extracted Android build properties**

| Property | Value |
|---|---|
| Android OS Version | Android 12 (Google TV (GTV)) |
| GMS Package | Android_12_GTV |
| Security Patch Level | 2026-08-05 |
| Build Date | Aug 07, 2026 |
| Build Fingerprint | `TCL/0008T01/0008T01:12/V8-0008T01-LF1V001/user/release-keys` |
| SDK API Level | 31 |
| Incremental Revision | LF1V001 |
| Target Device Codename | `tcl_0008t01` |

**CDN mirrors**

- EU / Global: <http://eu-update.cedock.com/apps/resource2/V80008T01/V8-0008T01-LF1V636/FOTA-OTA/V8-0008T01-LF1V636.622816.zip>
- North America (NA): <http://na-update.cedock.com/apps/resource2/V80008T01/V8-0008T01-LF1V636/FOTA-OTA/V8-0008T01-LF1V636.622816.zip>
- Asia-Pacific (AS): <http://as-update.cedock.com/apps/resource2/V80008T01/V8-0008T01-LF1V636/FOTA-OTA/V8-0008T01-LF1V636.622816.zip>

Download and verify:

```sh
mkdir -p firmware/V8-0008T01-LF1V636 && cd firmware/V8-0008T01-LF1V636
curl -L -o V8-0008T01-LF1V636.zip \
  http://eu-update.cedock.com/apps/resource2/V80008T01/V8-0008T01-LF1V636/FOTA-OTA/V8-0008T01-LF1V636.622816.zip
echo "8e21687d12671a678a12f3322498d3bcc1771c31fec9bf604ccf81f4f8a01121  V8-0008T01-LF1V636.zip" | sha256sum -c -
```

## Repository layout (planned)

```
CLAUDE.md          this file
docs/              device-info.md, findings-<date>.md, changes.md (log of changes made on the TV)
scripts/           helper scripts (adb collection, firmware unpacking)
local/captures/    raw adb dumps per date (git-ignored)
local/private/     the owner's personal notes, discovery and plans (git-ignored, never committed)
firmware/          downloaded/extracted images (git-ignored)
```

## Conventions

- The repo is public. Notes about the owner's own home setup (network, other devices, Home Assistant, personal plans) go in
  `local/private/`, not `docs/`. `docs/` is for findings that help anyone with this TV model.
- Log every change made on the TV (command, date, how to revert) in `docs/changes.md`.
- Save raw command output to `local/captures/<YYYY-MM-DD>/`.
- Don't flash firmware or perform OTA updates without explicit owner sign-off.

---

<sub>tcl_tv v0.1.0 · https://github.com/andyb2000/tcl_tv · Author: Andy Brown (https://github.com/andyb2000) and contributors · Licence: CC BY-SA 4.0</sub>
