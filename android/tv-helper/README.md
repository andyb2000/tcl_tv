# TV Helper

A small sideloaded Android app plus a shell helper for the TCL Fire TV (`AFTMA475B1`, Fire OS 8). It makes the Guide key
open Freely's guide directly (not through Amazon's Live TV app, which the memory killer often kills first), closes
Freely after use, logs remote and IR codes, and lets spare remote codes trigger actions.

Design and reasoning: [docs/adr/0001-tv-helper-app.md](../../docs/adr/0001-tv-helper-app.md).

**Status: stage 1 (prototype).** The helper is started from a computer and runs until the TV reboots. Starting by itself
at boot comes in stage 2.

> ## ⚠️ Security: read before installing
>
> - TV Helper is **sideloaded** (installed over adb, not from an app store). Build it yourself from this source if you can.
> - It needs **network adb left on** (Developer Options → ADB debugging). Anyone on your network can then *try* to connect;
>   each computer must be approved on the TV screen, and approvals last. Only do this on a network you trust, and never
>   accept an adb prompt you didn't start.
> - The helper runs with adb's powers (it can press keys, stop apps, read logs). It only runs the fixed actions listed
>   below, with checked arguments, opens no network ports, and sends nothing anywhere.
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

## Rules

`/data/local/tmp/tvhelper/rules.conf` on the TV. Change it with `./install.sh rules my-rules.conf`.

```
key  <linux key code>    <action>     # e.g. key 362 freely guide   (Guide on the Fire TV remote)
scan <IR scancode, hex>  <action>     # e.g. scan 1a0c log          (RC5 address 26, command 12: TV power)
close_after <package> <seconds>       # e.g. close_after com.vewd.core.opapp 60
log_keys 1|0
```

Actions: `freely guide`, `freely live`, `freely home`, `hdmi 1`–`hdmi 4`, `key KEYCODE_…`, `sleep`,
`start <package/.Activity>`, `stop <package>` (force-stop), `log`. Chain them with ` + `; `after N <action>` runs one
N seconds (1–30) later, e.g. `key 362 freely guide + after 3 stop com.amazon.tv.livetv`.

Find codes with `./install.sh log` (every press is logged) or [`scripts/input-probe.sh`](../../scripts/input-probe.sh).

**Known limitation:** Fire OS still handles each key itself; the helper only watches. For Guide, Amazon's Live TV relay
also runs, and its own request reaches Freely 4–7 s later and closes the guide again. Fire OS won't let adb switch off
just the relay (`pm disable` of the component is refused), so the example Guide rule force-stops `com.amazon.tv.livetv`
at the press and again 1 s and 3 s later. Tested: the guide opens first time and stays; Guide again closes it.

**IR:** the TV's receiver only passes on codes in the TV's own IR format (RC5, address 26 seen so far). Codes for other
devices never reach Android, so `scan` rules can only use the TV's own codes.

## Uninstall

```sh
./install.sh uninstall
```

Code in this folder: GPL-3.0-or-later ([LICENSE](../../LICENSE)).

---

<sub>tcl_tv v0.1.0 · https://github.com/andyb2000/tcl_tv · Author: Andy Brown (https://github.com/andyb2000) and contributors · Licence: CC BY-SA 4.0</sub>
