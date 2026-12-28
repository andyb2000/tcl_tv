# TCL Fire TV (Fire OS) investigation: why it's slow, and what helps

Notes, measurements and scripts from investigating a sluggish **TCL 55V6D-UK** smart TV. It runs **Amazon Fire OS**
(a Fire TV built into the set) on a low-powered **MediaTek MT5896** chip, and has the UK **Freely** service built in.

If you own a TCL (or a similar budget Fire OS TV from another brand) that feels slow or seems to miss remote presses,
you should find something useful here. Please also [add your TV's specs](#submit-your-tvs-specs), so that we can
build up a picture of what's inside these sets.

**New: CCTV pictures on your TV.** Our small, free app can pop up your CCTV camera in a corner of the screen when there's motion,
over whatever you're watching. See [CCTV pop-up](#cctv-pop-up).

Project home: <https://github.com/andyb2000/tcl_tv> · Author: Andy Brown ([@andyb2000](https://github.com/andyb2000))
and contributors · Version: tcl_tv v0.1.0 (see [VERSION](VERSION))

## ⚠️ Disclaimer: read this first

**How this information was gathered.** Everything here comes from a normal retail TV in everyday use, examined
over **Android Debug Bridge (adb)** after turning on *Developer Options → ADB debugging* in the TV's own settings.
Methods used:

- standard Android diagnostic commands (`getprop`, `dumpsys`, `logcat`, `top`, `getevent`, `pm list`, `/proc`);
- copying files that the TV lets an ordinary adb shell read;
- watching the TV's own logs while it's being used.

**What was not done:**

- No firmware was downloaded, extracted, decrypted, patched or flashed.
- The TV was not rooted, and its bootloader was not unlocked.
- No security protections were bypassed, and no exploits were used.
- Nothing was opened up, and no hardware was probed.

**One limited exception:** to find out what some Amazon background services do before deciding whether to switch
them off, a few of the app packages that the TV itself exposes over adb were decompiled and inspected. The IR
remote tables were also read from configuration files the TV exposes. These steps are described in
[docs/analysis-2026-12-20.md](docs/analysis-2026-12-20.md) and [docs/ir-codes-2026-12-21.md](docs/ir-codes-2026-12-21.md).
No Amazon or TCL code is included in this repository.

**No warranty. Use at your own risk.**

- Everything here is provided **as is**, with no warranty of any kind.
- Enabling developer options, using adb, and especially **disabling system packages or changing settings may void
  your TV's warranty**, break features, or stop the TV working properly until it is reset.
- Fire OS updates can change any of this without notice.
- This project has no connection with, and is not endorsed by, TCL, Amazon, MediaTek, Freely or Everyone TV.
  Product names belong to their owners.
- If you change anything, write down what you did and how to undo it, as [docs/changes.md](docs/changes.md) does.

## The TV at a glance

| | |
|---|---|
| TV | TCL 55V6D-UK |
| Fire TV model / codename | `AFTMA475B1` / `ginzaeu` |
| Software | Fire OS 8.1.8.6, based on Android 11 (SDK 30), build `RS8186.3976N` |
| Chip | MediaTek MT5896, 4 × Arm Cortex-A55 |
| Userspace | **32-bit** (`armeabi-v7a`) |
| Memory | **1.8 GB RAM** + 700 MB compressed swap (zram) |
| Storage | eMMC, 8.7 GB user data partition |
| Kernel | Linux 5.15 (Android GKI) |
| Remote | Amazon Fire TV Remote over **Bluetooth LE**. An IR receiver is also fitted (RC5 protocol in the UK). |
| Freely / live TV | An HbbTV "operator app" running in the built-in **Vewd** browser engine, plus MediaTek live-TV apps and MHEG-5. It's not a separate operating system. |

Full details: [devices/tcl-55v6d-uk.md](devices/tcl-55v6d-uk.md) and [docs/device-info.md](docs/device-info.md).

## What we found

1. **It's slow because it runs out of memory.**
   - 1.8 GB of RAM is not enough for Fire OS plus Freely. About 1.3 GB is in use while the TV sits idle.
   - Amazon's memory-killer settings start killing apps once the file cache falls below about 550 MB.
   - Amazon's background services are then killed and relaunched all day: we counted 77 launches in 32 idle minutes.
2. **Freely is the heaviest thing on the TV.** While playing, it takes about 450 MB and 56 % of the CPU. This
   pushes the home screen out of memory, so pressing **Home after Freely takes about 15 seconds**.
3. **The remote isn't losing presses.** A logged test showed every press arriving on time over Bluetooth. Presses
   only feel "missed" when the TV is too busy to respond, for example during that 15-second home-screen restart.
4. **The load average is misleading.** It sits at about 20 even when the TV is idle. This is caused by MediaTek
   kernel threads that never sleep, not by real work. Use the idle % in `top` instead.
5. **Some Amazon services run constant Bluetooth scans** (Frustration-Free Setup / whisperjoin), and a few others
   only send telemetry. They can be switched off with `pm disable-user`, which can be undone.

What we changed, and how to undo each change: [docs/changes.md](docs/changes.md).
Because the TV is RAM-limited, the most effective fix is to run streaming apps on an external player (e.g. a Fire TV
Cube on an HDMI input) and keep the TV itself for Freely and live TV.

## CCTV pop-up

When a camera sees motion, [TV Helper](android/tv-helper/#cctv-pop-up) shows a few live pictures from it in a corner of the
screen, over Freely, an app or an HDMI input. The remote keeps working as normal, and the pop-up closes by itself.

- **Made for TVs that are short of memory.** The app is about 25 KB. The pop-up uses 12-14 MB for the few seconds it's
  showing, and nothing in between.
- **Private.** Pictures go straight from your recorder to the TV over your own network. There's no cloud service or account.
- **Adjustable.** Choose the corner, size, see-through level, number of pictures and how often they refresh.

You need a Fire TV with ADB debugging turned on, and a Hikvision recorder (NVR) or camera that offers snapshots with Digest login.
There are two ways to trigger it:

| Trigger | What you need | Status |
|---|---|---|
| **Home Assistant** (or anything else that can send an adb command) | A motion sensor for the camera in Home Assistant | ✅ Tested on a TCL 55V6D-UK with a Hikvision NVR |
| **The NVR itself, without Home Assistant** | An NVR that can send motion events by HTTP to an address with a path | ⚠️ Experimental: only tested in an Android emulator with made-up events. Off by default; uses about 6 MB while on |

**Start here:** [install TV Helper](android/tv-helper/#install-and-run-stage-1), then follow the
[Hikvision DS-7604NI-K1/4P set-up steps](nvrs/hikvision-ds-7604ni-k1-4p.md#set-it-up), which should be similar on other Hikvision models.

**Got a different recorder?** The [NVR database](nvrs/) lists those that have been tried: just the one so far. Please open an issue
using the **NVR report** template, whether or not yours worked. If you can test the NVR trigger, we'd especially like to hear from you.

## Repository guide

| Path | What's there |
|---|---|
| [docs/device-info.md](docs/device-info.md) | Platform, hardware, input devices, broadcast stack, installed apps |
| [docs/findings-2026-12-20.md](docs/findings-2026-12-20.md) | First adb survey: load average, memory, Bluetooth noise |
| [docs/analysis-2026-12-20.md](docs/analysis-2026-12-20.md) | Memory-killer churn, Bluetooth scanners, what each Amazon service does |
| [docs/freely-2026-12-20.md](docs/freely-2026-12-20.md) | How Freely runs, and its memory/CPU cost |
| [docs/remote-test-2026-12-20.md](docs/remote-test-2026-12-20.md) | Remote press test: lost on air, or handled late? |
| [docs/disable-candidates-2026-12-20.md](docs/disable-candidates-2026-12-20.md) | Background services that can (and can't) be switched off |
| [docs/changes.md](docs/changes.md) | Every change made on the TV, with the undo command |
| [docs/ir-codes-2026-12-21.md](docs/ir-codes-2026-12-21.md) | IR receiver setup, and whether a universal remote can select HDMI inputs |
| [docs/firmware.md](docs/firmware.md) | Why there's no downloadable firmware, and what adb can read instead |
| [devices/](devices/) | Device database: one page per TV model |
| [nvrs/](nvrs/) | NVR database: which CCTV recorders work with TV Helper's pop-up, and how to set them up |
| [scripts/](scripts/) | Read-only collection scripts (specs, snapshots, remote test, LAN discovery, IR tables) |
| [android/tv-helper/](android/tv-helper/) | TV Helper: sideloaded app + helper that opens Freely's guide directly, closes Freely after use, switches HDMI input, shows CCTV pop-ups, logs remote codes ([ADR](docs/adr/0001-tv-helper-app.md)) |

## Getting connected (adb)

1. On the TV, go to **Settings → My Fire TV → About** and select the device name 7 times to unlock
   Developer Options. Then go to **Settings → My Fire TV → Developer Options** and turn on **ADB debugging**.
2. Find the TV's IP address (**Settings → My Fire TV → About → Network**).
3. Install the Android platform tools on a computer on the same network, then run:

   ```sh
   adb connect <tv-ip>:5555
   adb devices
   ```

4. Accept the prompt that appears on the TV. It only shows while the TV is awake on the Fire TV home screen.

Start with read-only commands. Don't disable packages or change settings until you understand what they do and how
to undo them.

## Submit your TV's specs

We'd like to collect specs from as many Fire OS TVs as possible (TCL, Toshiba, Hisense, Panasonic, JVC, Insignia,
Amazon Omni and others), so people can see which models share the same hardware and the same problems.

**The easy way:** run the collection script. It's read-only and prints Markdown:

```sh
ADB_SERIAL=<tv-ip>:5555 scripts/collect-specs.sh > my-tv.md
```

**By hand:** these commands give the same information:

```sh
adb shell getprop ro.product.oemmodel          # TV model, e.g. TCL_55V6D-UK
adb shell getprop ro.product.model             # Fire TV model, e.g. AFTMA475B1
adb shell getprop ro.product.device            # codename, e.g. ginzaeu
adb shell getprop ro.build.mktg.fireos         # Fire OS version
adb shell getprop ro.build.version.release     # Android version
adb shell getprop ro.build.display.id          # build
adb shell getprop ro.hardware                  # SoC
adb shell getprop ro.board.platform
adb shell getprop ro.product.cpu.abilist       # 32-bit or 64-bit userspace
adb shell cat /proc/cpuinfo                    # cores and CPU part numbers
adb shell cat /proc/meminfo | head -5          # RAM and swap
adb shell df -h /data                          # storage
adb shell getevent -i | grep name              # input devices (remote type)
adb shell getprop | grep ro.lmk                # memory-killer settings
```

Then either:

- open an issue using the **TV specs** template and paste the output in, or
- open a pull request that adds `devices/<brand>-<model>.md` and a row to [devices/README.md](devices/README.md).

**Before you post, check the output for anything personal.** Please don't include serial numbers
(`ro.serialno`), Bluetooth or Wi-Fi MAC addresses, IP addresses, your account or device name, or raw `logcat`
output. The script doesn't collect any of these, but read what it produced before posting.

Notes about how your TV behaves are just as useful as the numbers: how slow it is, whether the remote misses presses,
and what you changed.

## Contributing

Corrections, measurements from other models, and better explanations are all welcome. See
[CONTRIBUTING.md](CONTRIBUTING.md) for the details. In short, please:

- say which TV, Fire OS version and build your results come from;
- give the undo command for any change you suggest;
- keep raw captures with personal identifiers out of the repository (`local/` is git-ignored for this reason).

Contributions are accepted under the same licences as the rest of the project (below).

## Licence

Copyright © 2026 Andy Brown and contributors.

- **Code** (everything in [scripts/](scripts/) and [android/](android/)): [GNU GPL v3.0 or later](LICENSE).
- **Documentation and data** (this README, [docs/](docs/), [devices/](devices/), [nvrs/](nvrs/)):
  [Creative Commons Attribution-ShareAlike 4.0](LICENSE-DOCS) (CC BY-SA 4.0).

You're free to use, copy, change and share all of it, including in your own projects. If you share a modified
version, you must credit this project and release your version under the same licence. Better still, send your
changes back here as a pull request so everyone benefits.

---

<sub>tcl_tv v0.1.0 · https://github.com/andyb2000/tcl_tv · Author: Andy Brown (https://github.com/andyb2000) and contributors · Licence: CC BY-SA 4.0</sub>
