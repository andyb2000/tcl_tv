# ADR 0001: TV Helper, a sideloaded app for the TCL Fire TV

- **Status:** Accepted (owner, 2026-12-22). Stage 1 in progress
- **Date:** 2026-12-22
- **Applies to:** TCL Fire TV `AFTMA475B1` (`ginzaeu`), Fire OS 8.1.8.6 / Android 11. May work on other Fire OS 8 TVs; untested.
- **Code:** [`android/tv-helper/`](../../android/tv-helper/) (GPL-3.0-or-later, like `scripts/`)

## 1. Context

The TV has 1.8 GB of RAM and four Cortex-A55 cores. While Freely plays, its Chromium-based HbbTV stack (Vewd) takes
about 500 MB, and Fire OS's memory killer (lmkd) runs constantly. Measured on 2026-12-22:

- **The Guide key goes through a relay that gets killed.** Guide starts Amazon's Live TV app
  (`com.amazon.tv.livetv/.GuideWrapperActivity`, ~140 MB, usually evicted). That app then sends Freely
  `com.amazon.tv.opappmanager.OPEN_OPAPP` with `opapp_rcu_key=epg_rcu_key`, and Freely shows its own guide. lmkd killed
  the relay mid-start twice, so Guide needed three presses. Live uses the same relay (`tv_rcu_key`).
- **A restart storm.** A background job in the same Live TV app runs every 40–60 s and wakes about eight Amazon
  processes (launcher card provider, parental controls, TV provider, `aca`, `adep`, `prism`, `naatyam`,
  `device.messaging`). lmkd kills them again: about 150 process starts in 14 minutes.
- **What an app may do.** Freely's `OpAppActivity` needs `com.amazon.tv.permission.LAUNCH_OPAPP`. That permission's
  protection level is *normal*, so any app that declares it gets it. The adb shell does not have it.
- **What the adb shell may do.** The `shell` user (adb) can read input devices (`getevent`, group `input`), inject keys
  (`input keyevent`), force-stop apps, enable or disable packages for user 0, and read logs. An ordinary app can do none
  of these. Nothing can start a shell process at boot without root.
- **The universal remote (One For All URC 7985)** can send IR codes the TV doesn't act on. The TV's IR receiver reports raw
  RC5 scancodes (`MSC_SCAN`), so spare codes could trigger actions, if unmapped codes are reported too (to be tested).

## 2. Decision

Build **TV Helper** in two parts:

1. **The helper**: a small shell program that runs as the adb `shell` user (target: under 10 MB RSS in total). It watches the
   remote and IR input devices and carries out actions from a fixed list, according to a rules file.
2. **The app**: a minimal Android app (no resident process, target APK under 100 KB). It:
   - declares `LAUNCH_OPAPP` and sends Freely its "Guide" and "Live" requests directly;
   - at boot (`BOOT_COMPLETED`), connects to the TV's **own** adb service (`127.0.0.1:5555`) and starts the helper. Its adb
     key is approved once on the TV screen. After that no PC or home server is needed;
   - writes the helper's rules file over that adb session, and shows a simple settings and status screen (leanback).

## 3. Goals

| # | Goal | Measure of success |
|---|---|---|
| G1 | **Guide** opens Freely's guide on the first press | 20/20 first presses during Freely playback, guide visible in ≤ 3 s |
| G2 | **Live** returns to Freely without the relay | ≤ 3 s from HDMI 1 |
| G3 | **Close Freely after use**: force-stop it ~60 s after you leave it (frees ~107 MB) | Freely gone from `ps` 60–70 s after leaving; relaunches normally |
| G4 | **Rules**: key or IR scancode → action (open Freely guide, Live, switch to HDMI *n*, sleep/off, inject keys, launch app) | Configurable without rebuilding |
| G5 | **Remote log**: every key and scancode with timestamps, viewable on screen or over adb | Helps tell lost presses from slow handling, and when teaching a universal remote |
| G6 | **Survive reboots** without a PC or home server | Helper running ≤ 60 s after boot |
| G7 | **Stay light** | Helper processes (shell, `getevent`, `awk`, `logcat`) < 10 MB RSS in total and ~0% CPU while idle; app not resident |

Later, once G1/G2 are proven: **G8**, disable Amazon's Live TV app (the relay *and* the restart storm), if Freely,
power-on and input switching still work without it. This is a separate, reversible change, made with the owner's
sign-off and logged in [changes.md](../changes.md).

## 4. Non-goals

- Making the TV fast in general. It can't add RAM; the bigger fix is running streaming apps on an external player.
- Disabling or uninstalling apps by itself. Package changes stay manual and are logged in `changes.md`.
- Anything needing root, a modified system or new firmware.
- Network control. The helper and app open **no** network listeners.
- The Fire TV Cube or other devices (it may work there, but it isn't a goal).

## 5. How the parts talk

```
 BLE remote ─┐                                    ┌─ am start → TV Helper app → OPEN_OPAPP → Freely guide / Live
 IR receiver ┼─ getevent ─→ helper (shell user) ──┼─ input keyevent (HDMI 1, sleep, …)
             │   reads rules.conf                 └─ am force-stop (close Freely after use)
             │
 Boot: app ─── adb 127.0.0.1:5555 ──→ writes /data/local/tmp/tvhelper/rules.conf, starts the helper (setsid nohup)
```

- Only the app writes the rules file, through its own adb session. The helper runs **fixed actions** with fixed
  arguments from that file. It never runs arbitrary commands from other apps, and nothing reaches it from the network.
- The app's exported entry points do only harmless things: open the Freely guide, go to Live.

**Open question for G1:** Fire OS still handles the Guide key itself. Options, to be settled by test (§8):
(a) disable just the relay screen (`pm disable com.amazon.tv.livetv/.GuideWrapperActivity`), if Fire OS lets the shell do
that, so Guide does nothing natively and the helper takes over; (b) let both run, the helper winning the race; (c) use a
spare universal-remote code instead of Guide.

### 5.1 The request Freely expects (from the Live TV app's and Freely's code, Fire OS 8.1.8.6)

`com.amazon.tv.opappmanager.OPEN_OPAPP` to `com.vewd.core.opapp/.OpAppActivity`, `FLAG_ACTIVITY_NEW_TASK`, with extras:

| Extra | Type | Guide | Notes |
|---|---|---|---|
| `app_id` | int | `400` | Freely's HbbTV application id (`KnownOpAppIds.getFreelyId()` = app 400, org 880) |
| `org_id` | int | `880` | |
| `input_id` | String | `com.vewd.core.tis/.TerrestrialHbbTvInputService` | |
| `startup_location` | String | `opapp-epg` | Others: `opapp-homemenu`, `opapp-settings`, `opapp-select-channel` |
| `launch_location` | String | `epg_rcu_key` | Others: `tv_rcu_key` (Live), `number_rcu_key`, `opapp_rcu_key`, `homepage`, `powerup` |

Freely also accepts `app_btn=true` (its "Freely button" workaround), which fills in the ids and opens its home menu.

## 6. Security: read this before installing

TV Helper is **sideloaded** (installed over adb, not from an app store) and works by **using adb on the TV itself**.

- **Network adb must stay on** (Developer Options → ADB debugging). Anyone on your network can try to connect to port
  5555. Each new computer needs approval on the TV screen, but an approved key stays approved. Only use this on a network
  you trust, and never accept an adb prompt you didn't start.
- **Approving the app's adb key gives the app the same powers as a computer running adb**: install and remove apps, read
  logs, press keys, change settings. TV Helper only uses the narrow set above, but you are trusting its code, so build it
  from source if you can and read it first.
- To revoke: Developer Options → *Revoke USB debugging authorisations*, or uninstall the app (the helper stops at the next
  reboot or with `adb shell pkill -f tvhelper`).
- It relies on undocumented Amazon internals (`OPEN_OPAPP`, `opapp_rcu_key`). A Fire OS update can break it; it should
  then do nothing rather than misbehave.
- No telemetry, no network access, no data leaves the TV. The remote log stays on the TV.

## 7. Alternatives considered

| Option | Why not (alone) |
|---|---|
| Shell script only | Can't open Freely (no `LAUNCH_OPAPP`), and can't start at boot |
| App only | An app can't read input devices, inject keys or force-stop apps |
| Accessibility service (as key remappers do) | Could swallow Guide before Fire OS acts, if Fire OS 8 allows it. ~20 MB resident and a settings change to enable. **Fallback** if §8 test 1 fails |
| Shizuku | Same shell-user idea, but self-start needs Android 11 wireless-debugging pairing, which Fire OS may not offer; a larger dependency |
| Home Assistant over adb | Works for force-stop, can't open Freely's guide (no permission); needs a home server |
| Root | Not available on retail Fire OS |

## 8. Plan

**Stage 0: tests before coding** (TV free for ~10 min; nothing kept without sign-off)
1. Can the shell disable only `GuideWrapperActivity`? Revert at once with `pm enable`.
2. Throwaway test app: does `OPEN_OPAPP` + `epg_rcu_key` show Freely's guide at once? Same for `tv_rcu_key`.
3. Freely's own menu route to the guide, timed, for comparison.
4. (When the universal remote arrives) does the IR receiver report `MSC_SCAN` for unmapped RC5 codes?

**Stage 1: prototype** (helper started from a PC): G1–G3, G5.
**Stage 2: app v1**: boot start over local adb (G6), rules (G4), settings screen, the security notes in the README.
**Stage 3**: universal-remote rules (spare codes → HDMI 1, discrete off), then the G8 trial.

**Build:** plain Android SDK tools (`aapt2`, `javac`, `d8`, `apksigner`) driven by a shell script, with **no Gradle**:
fast, small, and light on the build machine. Java 17 compiler at Java 8 language level, `minSdk 30`, `targetSdk 30`, package `io.github.andyb2000.tvhelper`. The ADB client (connect, RSA auth,
`shell:`) is small and will be written in-tree; if a library is vendored instead, its licence must be GPL-compatible.

## 9. Consequences

- Guide and Live stop depending on a 140 MB app surviving memory pressure.
- Spare remote codes become programmable (direct HDMI 1, a true "off"), which a universal remote can't otherwise do here.
- A small new attack surface (local adb), documented in §6 and opt-in.
- Maintenance: Fire OS updates may need small fixes. The app must degrade to "do nothing".

---

<sub>tcl_tv v0.1.0 · https://github.com/andyb2000/tcl_tv · Author: Andy Brown (https://github.com/andyb2000) and contributors · Licence: CC BY-SA 4.0</sub>
