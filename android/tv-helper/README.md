# TV Helper

A small sideloaded Android app plus a shell helper for the TCL Fire TV (`AFTMA475B1`, Fire OS 8). It makes the Guide key
open Freely's guide directly (not through Amazon's Live TV app, which the memory killer often kills first), switches to
an HDMI device such as a Fire TV Cube when that device asks for the TV over HDMI-CEC (the TV refuses by itself), logs
remote and IR codes, and lets spare remote codes trigger actions.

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
| `app/` | The app: `OpenFreelyActivity` (invisible; sends Freely its guide/live/home request) and a test screen |
| `helper/tvhelper.sh` | The helper (runs on the TV as the adb `shell` user) |
| `helper/keys.awk` | Matches key presses and IR scancodes against the rules |
| `helper/rules.conf.example` | Example rules |

## Build

Needs the Android SDK (build-tools and a platform ≥ 30), JDK 17+ and `zip`.

```sh
cd android/tv-helper
JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64 ./build.sh     # → build/tv-helper.apk (~17 KB)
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
keep_alive <package> <service|-> <action>   # keep an app's background service running (below)
keep_every <seconds>                  # how often keep_alive checks, 10-999 (default 240 = 4 minutes)
log_keys 1|0
```

Actions: `freely guide`, `freely live`, `freely home`, `hdmi 1`–`hdmi 4`, `toggle 1`–`toggle 4` (on an HDMI input it goes to Freely live TV, anywhere else to HDMI n), `key KEYCODE_…`, `sleep`,
`start <package/.Activity> [key=value …]` (extras passed to the app as text), `stop <package>` (force-stop), `log`. Chain them with ` + `; `after N <action>` runs one
N seconds (1–30) later, e.g. `key 362 freely guide + after 3 stop com.amazon.tv.livetv`.

Find codes with `./install.sh log` (every press is logged) or [`scripts/input-probe.sh`](../../scripts/input-probe.sh).

**Known limitation:** Fire OS still handles each key itself; the helper only watches. For Guide, Amazon's Live TV relay
also runs, and its own request reaches Freely 4–7 s later and closes the guide again. Fire OS won't let adb switch off
just the relay (`pm disable` of the component is refused), so the example Guide rule force-stops `com.amazon.tv.livetv`
at the press and again 1 s and 3 s later. Tested: the guide opens first time and stays; Guide again closes it.

**Keeping apps running:** `keep_alive` checks that an app's service is really running (a live process isn't enough) and runs
the action to start it when it isn't. Use `-` as the service to check only the process. One line per app;
`rules.conf.example` has a tested one for Notifications for Fire TV. `./install.sh status` shows each app's state and
memory priority. Each app is started at most 3 times in any hour, so a TV that is short of memory isn't made worse. Limits: adb can't raise an app's memory priority, so Android can still kill it, and starting it may
show its window for a second or two. It isn't checked while the TV sleeps, a disabled app is left alone, and an app you stop
yourself comes back.

**IR:** the TV's receiver passes on the TV's own RC5 codes (address 26) and Amazon's NEC Fire TV codes (customer code
`0x027D`, which universal remotes send for this TV). Codes for most other devices never reach Android, so `scan` rules
can only use codes in those families.

**CEC:** `cec 4 0d hdmi 1` switches to HDMI 1 when the device there (CEC logical address 4, a playback device such as a
Fire TV Cube) sends `<Text View On>`, which it does when it gets a Home press. The TV itself takes the active source
straight back. The rule is ignored if the TV is asleep or already on an HDMI input, and fires at most once every 5 s.
Tested: Home on the Cube (from a universal remote) to the Cube's picture in about 9 s, mostly HDMI sync time.
Amazon's CEC service logs every message it receives, which is how the helper sees them.
Only messages that match a `cec` rule reach the helper's shell loop, so the burst of messages at wake-up doesn't delay it.

## Uninstall

```sh
./install.sh uninstall
```

Code in this folder: GPL-3.0-or-later ([LICENSE](../../LICENSE)).

---

<sub>tcl_tv v0.1.0 · https://github.com/andyb2000/tcl_tv · Author: Andy Brown (https://github.com/andyb2000) and contributors · Licence: CC BY-SA 4.0</sub>
