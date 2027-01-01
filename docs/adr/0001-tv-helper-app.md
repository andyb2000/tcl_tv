# ADR 0001: TV Helper, a sideloaded app for the TCL Fire TV

- **Status:** Accepted (owner, 2026-12-22). **Amended 2026-12-23:** the helper is started at boot by another machine over
  adb (e.g. Home Assistant), not by the app, because Fire OS refuses adb connections from the TV itself (§10). Stage 1
  is in daily use on the TV.
- **Date:** 2026-12-22 (amended 2026-12-23)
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
  of these. Nothing on the TV can start a shell process at boot without root, and Fire OS refuses adb connections that
  start on the TV itself (§10.2), so the helper has to be started from another machine.
- **The universal remote (One For All URC 7985)** can send IR codes the TV doesn't act on. The TV's IR receiver reports raw
  RC5 scancodes (`MSC_SCAN`), so spare codes could trigger actions, if unmapped codes are reported too (still to be
  tested). Codes in other formats or for other devices never reach Android at all (§10.4).

## 2. Decision

Build **TV Helper** in two parts:

1. **The helper**: a small shell program that runs as the adb `shell` user (target: under 10 MB RSS in total). It watches the
   remote and IR input devices and carries out actions from a fixed list, according to a rules file.
2. **The app**: a minimal Android app (no resident process, target APK under 100 KB). It:
   - declares `LAUNCH_OPAPP` and sends Freely its "Guide" and "Live" requests directly;
   - shows a simple test screen (leanback).
3. **Starting and setup** (amended 2026-12-23): `install.sh` copies the helper and its rules file to the TV over adb. At
   boot the helper is started over the network by an always-on machine that already has adb access, such as Home
   Assistant's Android Debug Bridge integration (`tvhelper.sh start` does nothing if it's already running).
   *Originally:* the app would connect to the TV's own adb service (`127.0.0.1:5555`) at boot and start the helper itself.
   Built and tried in app 0.2.0; Fire OS blocks it (§10.2), so it was removed in 0.1.1.

## 3. Goals

| # | Goal | Measure of success |
|---|---|---|
| G1 | **Guide** opens Freely's guide on the first press | 20/20 first presses during Freely playback, guide visible in ≤ 3 s |
| G2 | **Live** returns to Freely without the relay | ≤ 3 s from HDMI 1 |
| G3 | **Close Freely after use**: force-stop it ~60 s after you leave it (frees ~107 MB) | Freely gone from `ps` 60–70 s after leaving; relaunches normally |
| G4 | **Rules**: key or IR scancode → action (open Freely guide, Live, switch to HDMI *n*, sleep/off, inject keys, launch app) | Configurable without rebuilding |
| G5 | **Remote log**: every key and scancode with timestamps, viewable on screen or over adb | Helps tell lost presses from slow handling, and when teaching a universal remote |
| G6 | **Survive reboots** (amended: started by an always-on machine over adb; on the TV alone this is impossible, §10.2) | Helper running ≤ 60 s after the TV is back on the network |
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
 Boot: Home Assistant / a computer ── adb over the network ──→ tvhelper.sh start (setsid nohup)
 Setup: install.sh ── adb ──→ /data/local/tmp/tvhelper/ (helper, rules.conf)
```

- Only adb (`install.sh`) writes the rules file; apps can't write to `/data/local/tmp`. The helper runs **fixed actions**
  with checked arguments from that file. It never runs arbitrary commands from other apps, and nothing reaches it from the network.
- The app's exported entry points do only harmless things: open the Freely guide, go to Live.

**G1, settled 2026-12-23:** Fire OS still handles the Guide key itself, and its relay's late second request closes the
guide again. (a) disabling just the relay screen is refused for the shell; (b) letting both run fails for that reason.
Chosen: the Guide rule force-stops the Live TV app around the press (§10.1). (c) a spare universal-remote code is still
an option once the URC arrives.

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

TV Helper is **sideloaded** (installed over adb, not from an app store) and its helper runs with **adb's powers**, started
over adb from another machine.

- **Network adb must stay on** (Developer Options → ADB debugging). Anyone on your network can try to connect to port
  5555. Each new computer needs approval on the TV screen, but an approved key stays approved. Only use this on a network
  you trust, and never accept an adb prompt you didn't start.
- **The helper runs as the adb shell user**: it could install and remove apps, read logs, press keys and change settings.
  It only runs the fixed actions in §5, but you are trusting its code, so read it first (it's one short script).
- **Whatever starts it at boot holds an approved adb key** (Home Assistant, a computer). Anything that can control that
  machine can control the TV. The app itself has no adb key. Since 0.3.1 it has
  network permission, used only to fetch pictures from the NVR address you give it (§12).
- To stop it: `install.sh stop` or `install.sh uninstall`. It also stops at the next reboot if nothing starts it again.
  To revoke adb keys: Developer Options → *Revoke USB debugging authorisations*.
- It relies on undocumented Amazon internals (`OPEN_OPAPP`, `opapp_rcu_key`). A Fire OS update can break it; it should
  then do nothing rather than misbehave.
- No telemetry, no network access, no data leaves the TV. The remote log stays on the TV.

## 7. Alternatives considered

| Option | Why not (alone) |
|---|---|
| Shell script only | Can't open Freely (no `LAUNCH_OPAPP`) |
| App starts the helper over local adb (`127.0.0.1:5555`) | Was the original stage 2. **Fire OS blocks it** (§10.2) |
| App only | An app can't read input devices, inject keys or force-stop apps |
| Accessibility service (as key remappers do) | Could swallow Guide before Fire OS acts, if Fire OS 8 allows it. ~20 MB resident and a settings change to enable. **Fallback** if §8 test 1 fails |
| Shizuku | Same shell-user idea; starting it needs adb from the device itself or wireless-debugging pairing, which Fire OS doesn't offer; a larger dependency |
| Home Assistant over adb, alone | Works for force-stop, can't open Freely's guide (no permission), and too slow to react to keys. **Used to start the helper at boot** (amended stage 2) |
| Root | Not available on retail Fire OS |

## 8. Plan

**Stage 0: tests before coding** (TV free for ~10 min; nothing kept without sign-off)
1. Can the shell disable only `GuideWrapperActivity`? Revert at once with `pm enable`. **No: refused (§10.1).**
2. Throwaway test app: does `OPEN_OPAPP` + `epg_rcu_key` show Freely's guide at once? Same for `tv_rcu_key`. **Guide: yes,
   under 1 s (§10.1). Live: not tested yet.**
3. Freely's own menu route to the guide, timed, for comparison.
4. (When the universal remote arrives) does the IR receiver report `MSC_SCAN` for unmapped RC5 codes? Foreign codes:
   never reported (§10.4).

**Stage 1: prototype** (helper started from a PC): G1–G3, G5. **Done 2026-12-23** for G1, G3, G5; G2 (Live) not yet.
**Stage 2** (amended): boot start from an always-on machine over adb (G6), rules (G4), the security notes in the README.
The planned in-app adb client and boot receiver were built (0.2.0) and removed (0.1.1): §10.2.
**Stage 3**: universal-remote rules (spare codes → HDMI 1, discrete off), then the G8 trial.

**Build:** plain Android SDK tools (`aapt2`, `javac`, `d8`, `apksigner`) driven by a shell script, with **no Gradle**:
fast, small, and light on the build machine. Java 17 compiler at Java 8 language level, `minSdk 30`, `targetSdk 30`,
package `io.github.andyb2000.tvhelper`.

## 9. Consequences

- Guide and Live stop depending on a 140 MB app surviving memory pressure.
- Spare remote codes become programmable (direct HDMI 1, a true "off"), which a universal remote can't otherwise do here.
- Starting at boot depends on another always-on machine with adb access (documented in §6); without it, the helper
  needs a manual `install.sh start` after each reboot.
- Maintenance: Fire OS updates may need small fixes. The app must degrade to "do nothing".

## 10. Findings, 2026-12-23 (installing and testing on the TV)

### 10.1 Guide: first time, every time
- App 0.1.0 installed; `LAUNCH_OPAPP` granted at install. From the home screen, Freely received the request 0.25 s after the
  app started and opened its TV Guide tab, with the Live TV app not involved.
- With the helper watching the Guide key (Linux code 362, delivered to Android as `KEYCODE_LIVE_TV`), each press still
  started Amazon's relay as well. The helper's request reached Freely in under 1 s and the guide opened; the relay's own
  request followed 4–7 s later and **closed the guide again**. Freely treats a second guide request as "close".
- `pm disable com.amazon.tv.livetv/.GuideWrapperActivity` is **refused**: `SecurityException: Shell cannot change
  component state`. Android 11 doesn't let the shell disable parts of a system app.
- Fix: the Guide rule force-stops the Live TV app at the press, after sending Freely's request, and again 1 s and 3 s
  later (`stop com.amazon.tv.livetv + freely guide + … after 3 stop com.amazon.tv.livetv`). Owner's test: the guide opens
  first time, every time, and stays; Guide again closes it.
- Keeping the Live TV app stopped all the time isn't practical: other apps restart it constantly (11 process starts in
  about 3 minutes: services, broadcasts, content-provider queries). Disabling the whole package remains G8.

### 10.2 Fire OS blocks adb from the TV itself
- App 0.2.0 had an in-tree adb client (keystore RSA key, `127.0.0.1:5555`) and a boot job. Connecting failed with
  "broken pipe", and adbd logged nothing.
- From the TV's adb shell, the adb opening handshake (`CNXN`) sent to `127.0.0.1:5555` **and** to the TV's own LAN
  address got no reply. The same bytes from another machine on the LAN got adbd's `AUTH` reply at once.
- So Fire OS refuses adb connections that start on the device, whatever the address. This rules out every "the TV starts
  its own helper" design (in-app adb, Shizuku-style starters). The boot start moved to another machine (§2, item 3).

### 10.3 Helper reliability
- The helper died by itself a minute or so after use. Cause: killing a sleeping `close_after` timer subshell took the
  whole helper down when the timer's `sleep` ended (reproduced on the TV with a 5 s timer, with and without traps).
  Timers are no longer killed: each holds a ticket, and coming back to the app clears it.
- `start` now checks that the saved pid really is the helper (`/proc/<pid>/cmdline`), so a stale pid after a reboot
  can't make it think it's already running.

### 10.4 IR: the receiver filters foreign codes (*corrected in §11.1*)
- With key logging on, a universal remote set to another device (a media-centre profile) produced **no events at all**
  on the TV's IR input device, in the helper or in a raw `getevent` capture.
- Amazon's NEC Fire TV code set (customer code `0x027D`, in the TV's standby tables) also produced nothing: UK TVs set
  `ro.odm.ir.protocol=rc5`. *Wrong, see §11.1: that test's sender (an IR blaster on another device) never reached the TV.*
- So only the TV's own RC5 codes (address 26 seen so far) can reach a `scan` rule. Whether it reports **unused** address-26
  commands is still open, to test with the URC 7985.


## 11. Findings, 2026-12-24 (a universal remote and a Fire TV Cube on HDMI 1)

### 11.1 IR, corrected: the TV accepts Amazon's NEC codes
- A One For All URC 7985 with TCL code set 9801 sends Amazon's NEC Fire TV codes (`0x027D`). The TV maps them: D-pad, OK,
  Back, Home, Menu, Guide, digits, Ch+, Vol+ and Power all arrived as keys. So the §10.4 "nothing" for `0x027D` was the
  sender, not the TV.
- The URC's Guide arrives as key 362, the same as the Fire TV remote's, so the Guide rule works from either remote.
- Code set 9801 has no Input, colour, Info or Subtitles codes: those keys beep but send nothing the TV receives.
- Still filtered: Microsoft MCE (RC6), JVC and every other code set tried.
- *Corrected 2026-12-30:* `0x807F46` was put down here to another TCL code set. It appears about a second before the wake-up Power
  key each time the TV is switched on, so it's probably the TV's own wake-up report. That means we have **no proof yet that
  the receiver reports codes the TV has no key for**; every remote code seen so far was mapped.
- With no Input key, the remote can't switch the TV to HDMI 1 by IR.

### 11.2 Switching to HDMI 1 over CEC, through the helper
- A Home press on the Fire TV Cube (here from the URC through a USB IR receiver) makes the Cube send `<Text View On>`
  (`0x0D`) and `<Active Source>`. The TV takes the active source back within a second (as on 2026-12-22).
- Amazon's CEC service logs every message the TV receives: `OZ-DCSCEC:HdmiCecAgent: Received message: Source: 0x04;
  Destination: 0x00; Opcode: 0x0D; …`. The shell can read it, and `grep` on the main log keeps everything else out
  (not `logcat -e`, which is too slow on this TV: see changes.md, 2026-12-28).
- New helper rule `cec <source> <opcode> <action>`; the example has `cec 4 0d hdmi 1`. It is skipped when the TV isn't
  awake or is already on HDMI, and fires at most once every 5 s.
- Owner's test: Home on the Cube, from Freely to the Cube's picture in about **9 s** (CEC, the `input` command, HDMI sync).
  The TV's own Input key takes about 10 s. Guide brings Freely's guide back.
- Result: one universal-remote activity, with main keys to the TV, volume to the soundbar, and Home/Apps moved to the
  Cube's Home. Guide goes to Freely, Home goes to the Cube.

### 11.3 Freely kept open
- `close_after com.vewd.core.opapp 60` is off in the example rules. With the streaming apps moved to the Cube, the TV
  can keep Freely warm, and going back to it is quicker than a cold start.

## 12. CCTV pop-up (0.3.1, 2026-12-28)

- Replaces Notifications for Fire TV (~65 MB resident, always listening on port 7676), which was only used for CCTV pictures.
- An adb command starts `CctvService` (guarded by `android.permission.DUMP`, which adb has and ordinary apps don't). It fetches
  snapshots with Digest login, shows them in an overlay window, then kills its own process. No listener, nothing resident.
- 12 MB PSS while showing. With hardware drawing it was 49 MB, so `hardwareAccelerated` is off for the app.
- Android's external app folder can't be written by adb on Fire OS 8, so the login is sent once as an extra and saved privately.
- Not chosen: live RTSP video (a second decoder next to Freely's; untested) and system picture-in-picture (needs a full-screen
  activity first, which would interrupt Freely).
- A `keep_alive` watcher for the old app was added and removed the same day (git: 15aa8a7, 5c5fcc0).

### 12.1 Optional listener for people without Home Assistant (0.4.0)
- The NVR posts its events to `http://tv:8970/<secret>`; `TriggerServer` checks the secret and optionally the sender, picks out active
  motion-type events and starts `CctvService`. It blocks in `accept()`: no polling.
- An exception to "nothing resident" (G7), so it's off unless turned on. `BootReceiver` is `enabled="false"` in the manifest and
  only enabled while the listener is on, so with it off Android never starts the app at boot.
- `CctvService` now has its own process (`:cctv`), so ending it after a pop-up doesn't end the listener.
- Tested on an Android 11 emulator: on, pop-up, back by itself after a restart, off, and no app start at all after a restart with it off.
  (Restarting within seconds of turning it off can start the app once: it finds no settings and exits in under 0.1 s.)
- Choosing the app over the helper: an app can start at boot, the helper can't (§10.2).

## 13. On-screen message (0.5.0, 2026-12-30)

- `notice <words>` starts `NoticeService` (same `DUMP` guard and overlay window as §12) in its own process, `:notice`, so ending it can't
  cut off a CCTV pop-up. It runs in the background after the HDMI request, so it can't hold up the switch.
- Limit: the TV only learns of a Home press when the Cube sends `<Text View On>`, a few seconds later. Reacting to the press itself needs
  the remote to send the TV a code too.

## 14. Fast HDMI switching (2027-01-01)

- The HDMI key takes 10-18 s: `input` starts a whole Java process (2-4 s), then Fire OS starts its Live TV app to count aerial channels
  for its input list before it switches.
- `switch` brings Fire OS's own HDMI screen, left in the background from last time, to the front with `setFocusedTask`. The shell user has
  the permission for it. Picture in 1.2-1.9 s when the Live TV app is in memory, 6-7 s when it isn't:
  the HDMI screen appears at once, but asks Live TV for the same channel count before it shows the picture. The HDMI key is the fallback, and the first switch after a restart always needs it.
- `service call` needs the call's number, which depends on the Fire OS build. 0.5.0 had it in the rules file. Since 0.6.0 the helper looks it
  up by name with `FocusCall` (a class in the APK, run as the shell user with `app_process`; an ordinary app may not read it), saves it with
  the build, and repeats that only when the build changes. 2-4 s once, nothing resident. No number, or no match: the HDMI key.
- Not possible: starting that screen directly. It needs `TUNE_INPUT`, which only Amazon-signed apps get.

---

<sub>tcl_tv v0.1.0 · https://github.com/andyb2000/tcl_tv · Author: Andy Brown (https://github.com/andyb2000) and contributors · Licence: CC BY-SA 4.0</sub>
