# TV Helper

A small sideloaded Android app plus a shell helper for the TCL Fire TV (`AFTMA475B1`, Fire OS 8). It makes the Guide key
open Freely's guide directly (not through Amazon's Live TV app, which the memory killer often kills first), switches to
an HDMI device such as a Fire TV Cube when that device asks for the TV over HDMI-CEC (the TV refuses by itself), logs
remote and IR codes, lets spare remote codes trigger actions, and pops up CCTV pictures from a Hikvision NVR on request.

Design and reasoning: [docs/adr/0001-tv-helper-app.md](../../docs/adr/0001-tv-helper-app.md).

**Status: in daily use on the developer's TV (stage 1).** Guide opens Freely's guide first time, every time. The helper runs
until the TV reboots; to have it start again by itself, let an always-on machine with adb access start it (see
[Start at boot](#start-at-boot)). **Fire OS blocks adb connections from the TV itself**, so the app can't do this.

> ## ⚠️ Security: read before installing
>
> - TV Helper is **sideloaded** (installed over adb, not from an app store). Build it yourself from this source if you can.
> - It needs **network adb left on** (Developer Options → ADB debugging). Anyone on your network can then *try* to connect;
>   each computer must be approved on the TV screen, and approvals last. Only do this on a network you trust, and never
>   accept an adb prompt you didn't start.
> - The helper runs with adb's powers (it can press keys, stop apps, read logs). It only runs the fixed actions listed
>   below, with checked arguments, opens no network ports, and sends nothing anywhere.
> - Whatever starts it at boot (Home Assistant, a computer) holds an approved adb key for the TV. Anything that can
>   control that machine can control the TV.
> - It relies on undocumented Amazon/Vewd internals that a Fire OS update can change. Full notes: ADR section 6.

## What's here

| Path | What it is |
|---|---|
| `build.sh` | Builds `build/tv-helper.apk` with the plain Android SDK tools (no Gradle) |
| `install.sh` | Installs and controls the app and helper over adb |
| `app/` | The app: `OpenFreelyActivity` (invisible; sends Freely its guide/live/home request) a test screen, `CctvService` (CCTV pop-up), `ListenService` (optional NVR listener, off by default), and `NoticeService` (short on-screen message) |
| `helper/tvhelper.sh` | The helper (runs on the TV as the adb `shell` user) |
| `helper/keys.awk` | Matches key presses and IR scancodes against the rules |
| `helper/rules.conf.example` | Example rules |

## Build

Needs the Android SDK (build-tools and a platform ≥ 30), JDK 17+ and `zip`.

```sh
cd android/tv-helper
JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64 ./build.sh     # → build/tv-helper.apk (~29 KB)
```

It signs with `~/.android/debug.keystore` (created if missing). Set `KEYSTORE` to use your own.

## Install and run (stage 1)

```sh
adb connect <tv-ip>:5555
./install.sh install        # app + helper files; installs the example rules if there are none
./install.sh start
./install.sh status
./install.sh log            # key presses, scancodes and actions
./install.sh action freely guide    # try an action straight away
```

The app also appears in *Your Apps* as **TV Helper**, with buttons to test the Freely requests.

`start` does nothing if the helper is already running, so it's safe to repeat.

## Start at boot

The helper stops when the TV reboots or loses power. Nothing on the TV can start it again: there's no root, and Fire OS
refuses adb connections that start on the TV itself (tested: the adb handshake to `127.0.0.1:5555` or the TV's own
address gets no reply from the TV, but works from any other machine). So let an always-on machine that already has adb
access run:

```sh
adb -s <tv-ip>:5555 shell sh /data/local/tmp/tvhelper/tvhelper.sh start
```

With **Home Assistant**'s Android Debug Bridge integration, an automation like this does it after a reboot and every
10 minutes as a safety net (replace `media_player.fire_tv` with your TV's entity). If the integration often shows the TV
as unavailable (Home Assistant's adb connection dropping), that's harmless: the helper runs on the TV and doesn't need
that connection, and each time the TV comes back the automation only checks that the helper is running.

```yaml
alias: TV Helper keep running
mode: single
triggers:
  - trigger: homeassistant
    event: start
  - trigger: state
    entity_id: media_player.fire_tv
    from: unavailable
    for: "00:00:30"
  - trigger: time_pattern
    minutes: "/10"
conditions:
  - condition: not
    conditions:
      - condition: state
        entity_id: media_player.fire_tv
        state: unavailable
actions:
  - action: androidtv.adb_command
    target:
      entity_id: media_player.fire_tv
    data:
      command: sh /data/local/tmp/tvhelper/tvhelper.sh start
```

## Rules

`/data/local/tmp/tvhelper/rules.conf` on the TV. Change it with `./install.sh rules my-rules.conf`.

```
key  <linux key code>    <action>     # e.g. key 362 freely guide   (Guide on the Fire TV remote)
scan <IR scancode, hex>  <action>     # e.g. scan 1a0c log          (RC5 address 26, command 12: TV power)
cec  <source> <opcode>   <action>     # e.g. cec 4 0d hdmi 1         (HDMI-CEC message from another device, hex)
close_after <package> <seconds>       # e.g. close_after com.vewd.core.opapp 60
log_keys 1|0
```

Actions: `freely guide`, `freely live`, `freely home`, `hdmi 1`–`hdmi 4`, `toggle 1`–`toggle 4` (on an HDMI input it goes to Freely live TV, anywhere else to HDMI n), `switch 1`–`switch 4` (like `hdmi`, but it and the rest of its chain are skipped if the TV is asleep, already on HDMI, or was asked to switch in the last 20 s), `key KEYCODE_…`, `sleep`,
`start <package/.Activity>`, `stop <package>` (force-stop), `notice <words>` (a message at the top of the screen for 12 s, then its process ends; letters, digits, spaces and `. , : -` only), `log`. Chain them with ` + `; `after N <action>` runs one
N seconds (1–30) later, e.g. `key 362 freely guide + after 3 stop com.amazon.tv.livetv`.

Find codes with `./install.sh log` (every press is logged) or [`scripts/input-probe.sh`](../../scripts/input-probe.sh).

**Known limitation:** Fire OS still handles each key itself; the helper only watches. For Guide, Amazon's Live TV relay
also runs, and its own request reaches Freely 4–7 s later and closes the guide again. Fire OS won't let adb switch off
just the relay (`pm disable` of the component is refused), so the example Guide rule force-stops `com.amazon.tv.livetv`
at the press and again 1 s and 3 s later. Tested: the guide opens first time and stays; Guide again closes it.

**IR:** the TV's receiver passes on the TV's own RC5 codes (address 26) and Amazon's NEC Fire TV codes (customer code
`0x027D`, which universal remotes send for this TV). Codes for most other devices never reach Android, so `scan` rules
can only use codes in those families.

**CEC:** `cec 4 0d switch 1` switches to HDMI 1 when the device there (CEC logical address 4, a playback device such as a
Fire TV Cube) sends `<Text View On>`, which it does when it gets a Home press. The TV itself takes the active source
straight back. The rule is ignored if the TV is asleep or already on an HDMI input, and fires at most once every 5 s.
Tested: Home on the Cube (from a universal remote) to the Cube's picture in about 9 s, mostly HDMI sync time.
Amazon's CEC service logs every message it receives, which is how the helper sees them.
Add `+ notice Switching to HDMI 1` to the rule, as the example does, to see that the press worked: the switch itself can take 10 s or
more when the TV is busy. The message needs the app's "draw over other apps" permission, which `install.sh install` gives it.
**Faster, with a universal remote:** make its Home key a macro that sends the TV an unused key first, then Home to the Cube, and
add a `scan` rule for that key, e.g. `scan 27d45 switch 1 + notice Switching to HDMI 1` (Menu in One For All's TCL code set 9801).
The TV then reacts to the press itself, and the `cec` rule stays as the backup.

**Fast HDMI switching (0.6.0):** the HDMI key is slow because Fire OS starts its Live TV app, just to count aerial channels, before it
switches. With `fast_hdmi on` in the rules, `switch` instead brings the HDMI screen still open in the background back to the front
(Android's `setFocusedTask`, which adb is allowed to use). Measured on the TV: the HDMI screen is in front in about 1 s and
the picture follows after 1-2 s if the Live TV app happens to be in memory, or 6-7 s in all if it isn't, because that screen asks it for the
same count. With the key it took 12-18 s. No message is shown then, as the screen itself changes at once. The first switch after a restart has no such screen to use, so it's still slow.
The command needs the call's number, which a Fire OS update can change. The helper looks it up by name (`FocusCall` in the APK, run once for
each Fire OS build, 2-3 s, nothing stays running) and never uses a number from another build. If anything is missing, it uses the HDMI key.

Only messages that match a `cec` rule reach the helper's shell loop, so the burst of messages at wake-up doesn't delay it.

## CCTV pop-up

Shows a few live snapshots from a Hikvision NVR (or camera) in a corner, over Freely or whatever else is on, without taking the
remote. Nothing runs in between: an adb command starts it, and it ends its own process afterwards.

```sh
./install.sh cctv-login      # once: NVR address and login. Use a view-only NVR user made just for this
./install.sh cctv 101 br     # test: camera 1, bottom right
```

To trigger it on motion, have Home Assistant (or anything with approved adb access) run:

```sh
dumpsys power | grep -q mWakefulness=Awake && am start-foreground-service -n io.github.andyb2000.tvhelper/.CctvService --es cam 101 --ei count 6 --ei every 1000 --es pos br --ei opacity 80
```

`cam` = NVR channel (101 = camera 1, main stream), `count` = pictures (1-30), `every` = milliseconds between them (500-5000),
`pos` = `br`, `bl`, `tr` or `tl`, `opacity` = 20-100 (100 = solid, lower = more see-through, default 80).
`width` = pixels on a 1920-wide screen (160-1800, default 640); the height follows the picture's shape, so there's no border. Add
`height` (90-1000) only to correct a camera that sends a squashed picture, e.g. `--ei width 640 --ei height 360` for 16:9. A new trigger while pictures are up extends them, to 60 s at most.
The NVR must offer HTTP Digest login (the password itself is never sent). The login is kept in the app's private storage.
The pictures cross your network unencrypted (plain HTTP). Only adb can start it: ordinary apps on the TV can't.
If nothing appears: `adb shell logcat -d -s TVHelperCctv`.

Recorders it's been tried with, and how to set them up: [NVR database](../../nvrs/README.md).

### Optional: triggered by the NVR itself, without Home Assistant

Off by default. **While it's off it costs nothing:** Android doesn't start the app at boot, and nothing listens. Turn it on only if you
have no other machine to send the command above. It keeps the app running (about 6 MB PSS and no measurable CPU while waiting, in an Android 11 emulator).

```sh
./install.sh cctv-listen on       # asks for the NVR's address, prints the port and secret path to enter in the NVR
./install.sh cctv-listen status
./install.sh cctv-listen off
```

In the NVR, look for "HTTP Listening" or "Alarm Server" and enter what the command printed. Give the TV a fixed IP address.
Not every NVR can do this: it must let you enter a path (URL) as well as an address and port, and send motion events. The Hikvision
DS-7604NI-K1/4P has no such page, only an API setting ([details](../../nvrs/hikvision-ds-7604ni-k1-4p.md#can-the-nvr-trigger-it-directly)).
Motion, line crossing, intrusion, region entrance/exit and PIR events count; ended events and heartbeats are ignored, and repeats
within 10 s show once. The NVR channel in the event picks the camera. Requests without the secret get a 404. The secret crosses your
network unencrypted, so limit it to the NVR's address too.

**Not tested yet with a real NVR's alerts, or on a real Fire TV** (only an emulator and made-up events). It replaces Home Assistant only
for CCTV: the helper (Guide key, HDMI switching) still needs another machine to start it, because an app can't have adb's powers.

## Uninstall

```sh
./install.sh uninstall
```

Code in this folder: GPL-3.0-or-later ([LICENSE](../../LICENSE)).

---

<sub>tcl_tv v0.1.0 · https://github.com/andyb2000/tcl_tv · Author: Andy Brown (https://github.com/andyb2000) and contributors · Licence: CC BY-SA 4.0</sub>
