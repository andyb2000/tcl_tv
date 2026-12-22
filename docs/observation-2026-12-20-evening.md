# Observation: first evening after the clean reboot (2026-12-20, 20:16)

Read-only review. Nothing was changed on the TV. The baseline is the 12:19 entry in [changes.md](changes.md). The Home Assistant
"close Freely" automation is still not installed.

## What the TV did since boot (uptime 7 h 56 m)

| Time | Foreground |
|---|---|
| 12:20–12:27 | Home screen, then the screensaver/standby |
| 12:27–17:15 | Screensaver/standby (idle) |
| 17:15–now | Freely (`com.vewd.core.opapp`), with brief visits to the live TV guide at 18:18 and 19:09 |

The home screen (launcher) hasn't been in the foreground since 17:15.

## Process exits per hour (`dumpsys activity exit-info`)

| Hour | Memory-killer kills | Other system kills |
|---|---|---|
| 12:00 (boot) | 21 | 111 |
| 13:00 | 3 | 15 |
| 14:00–16:00 (idle) | 0 | 4–8 per hour |
| 17:00 (Freely) | 30 | 20 |
| 18:00 (Freely) | 33 | 19 |
| 19:00 (Freely, guide at 19:09) | 114 | 39 |

Android keeps only 16 exits per package, so the earlier hours are undercounts for busy packages.

- **Idle is now quiet**: no memory-killer kills from 14:00 to 16:00. Before the disables, the awake home screen had 24 kills in 32 minutes.
  This is not a like-for-like comparison, because the TV was on the screensaver or in standby, not on an awake home screen.
- **Freely still drives the churn**: about 85 exits per hour while it plays. The launcher was killed 16 times in the background
  between 17:57 and 19:55 (each time it restarted it was killed again), with a burst at 19:09–19:10 when the guide opened.
  It wasn't resident at 20:16, so the next Home press will be a cold start (about 15 s, as measured earlier).
- Most-killed background apps: livetv, adep, device.messaging, proxyhandler, naatyam, diode, aca, prism, providers.tv,
  parentalcontrols and whisperlink (each at or near the 16 cap).

## Health

- **Freely itself is stable.** No Vewd or MediaTek TV process exits, and no ANRs (app freezes) in dropbox since boot.
- **Freely memory is flat over 3 hours.** Vewd total PSS is 427 MB after about 3 h, against 450 MB about 10 minutes into the
  first session, so there is no leak. MemAvailable is 485 MB and swap use is 307 MB of 700 MB.
- **CPU** while playing is 58–69% busy (about 60% in the earlier session). The Chromium renderer and browser processes
  account for most of it.
- **One crash**: `com.amazon.naatyam` at 18:33 (`RemoteServiceException: Bad notification for startForeground`). It is
  an Amazon system component. Its dying content provider also took the launcher down at 18:32 (DEPENDENCY DIED).
- **Bluetooth**: one BLE scanner (the system `FCDC` scan), so the disables are holding. The remote reconnected when it woke the TV at 17:15
  and hasn't dropped since. One unknown nearby device (random address) connected at 16:33 and the TV disconnected it after 9 s.
- `/data` is 29% used. The thermal zones aren't readable without root.

## Conclusion

The disables help when nothing is playing, but they don't change Freely: it still takes about 430–450 MB, and the launcher and
Amazon background services are evicted while it plays. This is consistent with the earlier finding that the TV is RAM-limited.

## Next steps (owner to decide)

1. When leaving Freely next, time the Home press (expect about 15 s).
2. Optionally close Freely automatically a minute after leaving it (`am force-stop com.vewd.core.opapp`, e.g. from a
   Home Assistant automation using the Android TV integration's `androidtv.adb_command`). It frees about 107 MB a minute after leaving
   Freely, which helps everything *after* that. It can't make the first Home press faster, because the launcher is already gone by then.

## Freely decode path (checked 20:4x, while streaming Channel 4)

Sources: `dumpsys amazon_media_codec_logger` and `dumpsys media.resource_manager`.

| Stream | Decoder | Details |
|---|---|---|
| Video | **Hardware**: `c2.mtk.avc.decoder.secure` | H.264 1920×1080 at 25 fps, about 7.9 Mbit/s, SDR, secure memory, PlayReady DRM sessions. **0 frames dropped.** |
| Audio | Software (`media.swcodec`) | AAC (`mp4a`), about 254 kbit/s, stereo, no Atmos |

- Audio decoding in software is normal on Android and cheap. `media.swcodec` uses about 10% of one core and about 7 MB RSS.
- **Software decoding isn't the problem.** Freely's CPU (about 60% of the whole chip) and memory (about 430 MB) go to the Vewd/Chromium
  HbbTV web-app layer (`sandboxed_process0` renderer and `browser_process`), not to decoding video. That's how Freely is built,
  and nothing on the TV side changes it.
- 0 dropped video frames means the brief stutter during the 20:16 scan was CPU contention in the UI/compositing layer
  (the adb `top` sampling added load), not the video pipeline.

---

<sub>tcl_tv v0.1.0 · https://github.com/andyb2000/tcl_tv · Author: Andy Brown (https://github.com/andyb2000) and contributors · Licence: CC BY-SA 4.0</sub>
