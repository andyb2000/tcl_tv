# More background services to disable: candidates (2026-12-20, read-only)

> **Outcome (20:34):** group 1 is disabled except `diode`, which Fire OS protects (`Cannot disable a protected package`).
> Group 2 is **kept**: the owner uses AirPlay, Alexa music and WhisperPlay. See [changes.md](changes.md).
>
> **Update 2026-12-22:** AirPlay and the Alexa media player are now disabled, with `com.amazon.aca`. WhisperPlay and
> `com.amazon.adep` turned out to be protected packages (can't be disabled). See [changes.md](changes.md).

Sources: `dumpsys procstats --hours 8` (time running × average PSS), `dumpsys activity exit-info` (restarts since the 12:20 boot),
the pulled firmware manifests, and a scan of every APK's dex for references to each candidate. Nothing was changed on the TV.
Off-limits as always: the owner's apps, the Appstore (`venezia`), and Freely/Vewd/MediaTek.

## Tier 1: telemetry/obsolete, no visible feature, referenced only by themselves

| Package | What it is | Restarts since boot | Referenced by |
|---|---|---|---|
| `com.amazon.diode` | Diagnostics: event saver, TTS analyser, `PeriodicAnalysisAndUploadJob`, Arcus config sync | 16 (cap) | itself only |
| `com.amazon.wirelessmetrics.service` | Wi-Fi/BT metrics upload (the TV is on Ethernet) | 7 | itself only |
| `com.amazon.ods.kindleconnect` | "Mayday Screen Sharing" (Amazon's remote-support service, discontinued) | 3 | nothing |
| `com.amazon.hybridadidservice` | Advertising-ID refresher (`UpdateMauiJobService`) | 0 | nothing |

None of them stays resident, so the gain is **fewer start/kill cycles** (CPU and memory spikes, mostly during Freely),
not a steady block of RAM. Expect a small effect.

## Tier 2: always-resident features (about 43 MB steady): KEEP, the owner uses all three

| Package | Feature lost | Memory | Restarts since boot |
|---|---|---|---|
| `com.apple.airplay.amazon.airplay` (process `com.amazon.airplaydaemon`) | Built-in AirPlay. AirScreen also provides AirPlay | 11 MB, 100% of the time | – |
| `com.amazon.alexamediaplayer.runtime.ftv` (+ `:smbs`) | "Alexa, play music on the TV" | 12 MB always, plus 26 MB at times | 3 |
| `com.amazon.whisperlink.core.android` | WhisperPlay: Fire TV phone-app remote/discovery, "fling" from Prime Video and Amazon apps | 20 MB, 99% of the time | 13 |

Together that's about 10% of Freely's footprint. It won't stop the launcher (about 142 MB) being evicted during Freely, but it
gives the rest of the system more headroom.

## Looked at and **not** recommended

| Package | Why keep |
|---|---|
| `com.amazon.tv.democontent.provider` | Misnamed: hosts the OTA `MaintenanceWindowProvider`, quick settings and device-setup receivers |
| `com.amazon.naatyam` | Its content provider is used by the launcher (it took the launcher down at 18:32) |
| `com.amazon.tahoe` (Amazon Kids) | Referenced by 11 APKs, including the launcher, settings, the profile picker, parental controls and the IME |
| `com.amazon.logan` (VoiceView) | Screen reader, referenced by 18 APKs including Vewd. Low churn, so little to gain |
| `com.amazon.tv.parentalcontrols`, `com.android.proxyhandler`, `com.amazon.device.metrics` | Core/AOSP. Bound by other components |
| `com.amazon.firebat` | Prime Video |
| `com.amazon.katoch`, `com.fireos.sdk.ftve.addp`, `com.amazon.dpcclient` | Purpose unclear (account/screen state, OEM SDK, cloud settings sync). Not worth the risk |

## How it would be applied (only with the owner's approval)

Same method as ceviche: `pm disable-user --user 0 <pkg>` + `am force-stop`, then watch the log for 2 minutes for FATAL exceptions. Revert
with `pm enable <pkg>`. Log each one in [changes.md](changes.md).

---

<sub>tcl_tv v0.1.0 · https://github.com/andyb2000/tcl_tv · Author: Andy Brown (https://github.com/andyb2000) and contributors · Licence: CC BY-SA 4.0</sub>
