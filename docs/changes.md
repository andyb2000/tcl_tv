# Changes made on the TV

Newest first. Each entry: what, why, exact commands, how to revert.

## 2027-01-01 12:16: TV Helper 0.6.0: finds the fast HDMI call by itself

- The helper looks up `setFocusedTask`'s number by name, once for each Fire OS build, and saves it in `.focus_call`. On this TV: 29, as before.
  The rule is now `fast_hdmi on` (was `fast_hdmi 0033085687940 29`).
- Applied with `install.sh install`, a `sed` on that rule line, and `install.sh restart`. APK 29 KB, no extra process left running.
- Checked: 24 cases with stand-in commands on a laptop (new build, missing call, odd answers, fallbacks). On the TV: lookup about 5 s after
  the helper started, and one switch from Freely: HDMI screen in front in 1 s, picture after 6.5 s.
- **Correction to 12:10 below:** the fast way doesn't always avoid the Live TV app. Fire OS's HDMI screen asks it for the channel count too.
  With Live TV in memory the picture takes 1.2-1.9 s; without it (usual after the Guide rule, which stops it) 6-7 s.
- Revert: copy `tvhelper.sh.0.5.0` and `rules.conf.0.5.0` back over `tvhelper.sh` and `rules.conf`, then `install.sh restart`. The 0.6.0 app can stay.

## 2027-01-01 12:10: fast HDMI switching, and a restart

- 11:54: restarted the TV with the owner's agreement (up 12 days, about three quarters of swap used, memory killer very busy).
- Found: a Menu press took about 12 s to switch: 3.5 s for `input` to start, 6.8 s in Fire OS, then the switch. Fire OS's key handler
  builds its input list first, which starts the Live TV app to count aerial channels. Five minutes after the restart the same key took 17.7 s
  (the TV was still busy), so a restart alone isn't the cure.
- Ruled out: starting the HDMI screen directly (needs Amazon's `TUNE_INPUT` permission); Android's `content://android.media.tv/passthrough`
  address (opens a chooser, or a TV channel through the Live TV app).
- Works: `service call activity_task 29 i32 <task>` (`setFocusedTask`) on the HDMI screen left open in the background: picture in 1.5 s
  and 1.2 s, starting from Freely.
- Owner's test with the remote: Home (through the Cube's CEC request) and Menu both took the fast way and felt like "a few seconds". The log
  has the Menu press at 7 s to the picture with the TV still busy after the restart. Home alone is good enough, so the remote
  keeps its plain Home key; the Menu rule stays for now.
- Change: `switch` tries this first and falls back to the HDMI key. New rule line `fast_hdmi 0033085687940 29` (this Fire OS build only).
- Revert: delete the `fast_hdmi` line from `rules.conf`, then `install.sh restart`. Earlier files: `tvhelper.sh.2027-01-01b`, `rules.conf.2027-01-01b`.

## 2027-01-01 11:39: Menu from the universal remote switches to HDMI 1

- Why: with the 0.5.0 message, Home still took about 2 s to show it and 5 s more to switch (owner's estimate). The TV only heard of the
  press through the Cube. The plan is for the remote's Home key to send the TV a code as well.
- Codes tried (One For All TCL 9801): Option, Picture Mode, Sound Mode and Fav send nothing the TV receives; Smart TV is the same as the TV's
  Home (`27d9f`); Menu (`27d45`) arrives and does nothing visible in Freely.
- Change (helper script only, app still 0.5.0): new `switch` action (skipped when asleep, on HDMI, or within 20 s of the last one). The
  awake check now reads `dumpsys activity activities` (0.1 s) instead of `dumpsys power` (1-2 s).
- Rules on the TV: `cec 4 0d switch 1 + notice Switching to HDMI 1` (was `hdmi 1`) and the new `scan 27d45 switch 1 + notice Switching to HDMI 1`.
- Checked with stand-in commands on a laptop. The owner's first real press took about 12 s: see the entry above.
- Revert: in `/data/local/tmp/tvhelper`, copy `tvhelper.sh.2027-01-01` and `rules.conf.2027-01-01` back over `tvhelper.sh` and `rules.conf`,
  then `install.sh restart`.

## 2026-12-30 20:51: TV Helper 0.5.0: "Switching to HDMI 1" message

- Why: a Home press goes to the Cube by IR, so for 10 s or more nothing on the TV showed whether it had worked. In one slow case (19:56)
  the helper reacted within a second of the Cube's request, but Fire OS took nearly 8 s to start the switch.
- Change: new `notice <words>` helper action and `NoticeService` (a message at the top for 12 s, in its own process, which then ends).
  Rule on the TV is now `cec 4 0d hdmi 1 + notice Switching to HDMI 1`.
- Applied with `install.sh install`, a `sed` on that one rule line, and `install.sh restart`. The NVR login was kept.
- Checked on the TV: test message on screen in about 1.3 s, 8.8 MB PSS while showing, process gone afterwards, no crash. A real Home press
  was tried afterwards: the message took a couple of seconds to show and the switch about 5 s more (owner's estimate).
- Revert the message only: remove `+ notice Switching to HDMI 1` from `rules.conf`, then `install.sh restart`. The previous files are
  `tvhelper.sh.2026-12-30` and `rules.conf.2026-12-30` in `/data/local/tmp/tvhelper`.

## 2026-12-28 21:11: TV Helper 0.4.0 (optional NVR listener, left off)

- Adds an optional listener for people without Home Assistant (ADR 0001 §12.1). **Off on this TV**; pictures are still triggered over adb.
- Applied with `adb install -r tv-helper.apk`. The NVR login was kept.
- Checked on the TV with it off: no app process, no service, port 8970 closed, boot receiver not active. The usual command
  still shows pictures (first one in 0.2-0.5 s, 13.7 MB PSS while showing) and the process ends afterwards. The TV wasn't restarted.
- Revert: build and install e0c07f9 (needs an uninstall first, which removes the NVR login).

## 2026-12-28 20:29: TV Helper 0.3.3: CCTV pop-up fits the picture

- Why: the camera's snapshot is 704×576 but the window was fixed at 640×360, which left black bars at the sides.
- Change: `--ei width` (default 640) sets the size and the height follows the picture (here 640×524). Optional `--ei height` forces a shape.
- Checked on the TV: no black edge pixels in automatic mode; the fixed 640×360 window is placed correctly.
- Applied with `adb install -r tv-helper.apk`. Revert: build and install 711a341 (needs an uninstall first, which removes the NVR login).

## 2026-12-28 20:25: TV Helper 0.3.2: opacity setting for the CCTV pop-up

- `--ei opacity 20-100` (100 = solid, default 80), blended by the system. Applied with `adb install -r tv-helper.apk`.
- Measured at 100 and 80: app memory (~13 MB PSS) and SurfaceFlinger CPU about the same. APK size unchanged (21 KB).
- Revert: add `--ei opacity 100` to the command for a solid picture.

## 2026-12-28 20:22: TV Helper 0.3.1 with the CCTV pop-up; Notifications for Fire TV disabled; keep_alive removed

- Why: TV Helper's own CCTV pop-up works with the real NVR and Home Assistant, so the old app and its watcher aren't needed.
- **TV Helper 0.3.1** (now the main app): `install.sh install`. The `keep_alive` rules and code are gone, so nothing polls any more.
- **Disabled again:** `adb shell pm disable-user --user 0 de.cyberdream.firenotifications.amazon` + `am force-stop`.
  Checked: process gone, port 7676 closed. It used about 65 MB PSS; free memory straight afterwards didn't show a
  clear gain (it varies by more than that from minute to minute).
- Checked: two motion alerts from Home Assistant each showed pictures (first one in under 0.3 s), and the app exited after ~8 s.
- Helper footprint: 3.5 MB PSS, ~0.5% of one core.
- Revert the disable: `adb shell pm enable de.cyberdream.firenotifications.amazon`. The `keep_alive` version is in git (5c5fcc0).

## 2026-12-28 20:08–20:11: trial build of TV Helper with a CCTV pop-up (0.3.0-trial)

- Why: replace Notifications for Fire TV (~65 MB resident), used only for CCTV pictures.
- Applied: `adb install -r tv-helper.apk` (trial build, not in the repo yet) and
  `adb shell appops set io.github.andyb2000.tvhelper SYSTEM_ALERT_WINDOW allow`.
- The app starts on an adb command, fetches snapshots from the NVR (Digest login), shows them in a corner,
  then ends its own process. Login settings are in the app's private storage.
- Measured with a test picture server: APK 21 KB; first picture 0.2 s after the service starts fetching; 12 MB PSS while showing (49 MB
  with hardware drawing on, so it's off); nothing resident afterwards. Freely stayed in front.
- Later the same day, 0.3.1-trial: `--es pos br|bl|tr|tl` picks the corner (default bottom right). The real NVR works.
- Not tested: HDMI inputs, Home Assistant.
- Revert (a downgrade needs an uninstall first; this also removes the saved login):
  ```sh
  adb uninstall io.github.andyb2000.tvhelper && adb install tv-helper-0.1.1.apk
  ```

## 2026-12-28 19:54: TV Helper keep_alive: every 4 minutes, at most 3 starts an hour

- Why: if the TV was so short of memory that it kept killing the app, the helper could have reloaded it (~65 MB) about
  once a minute, making the shortage worse.
- Change: checks every 240 s (was 60 s; `keep_every` in `rules.conf`), and starts each app at most 3 times in any hour. This
  replaces the 10-minute wait after 3 failed starts. Restarting the helper resets the count.
- Tested in a temporary copy on the TV (since removed): the fourth start was held back, then allowed once the oldest was
  over an hour old (by editing its saved time).
- Footprint: about 4.4 MB PSS; ~0.3% of one core between checks.
- Revert:
  ```sh
  adb shell 'cd /data/local/tmp/tvhelper && cp tvhelper.sh.2026-12-28c tvhelper.sh && cp rules.conf.2026-12-28c rules.conf && sh tvhelper.sh restart'
  ```

## 2026-12-28 19:35–19:38: Notifications for Fire TV enabled again and kept running by TV Helper

- Why: the owner uses it (reverses part of 2026-12-22, when it was disabled).
- **Enabled:** `adb shell pm enable de.cyberdream.firenotifications.amazon`.
  Revert: `adb shell pm disable-user --user 0 de.cyberdream.firenotifications.amazon`
- **New helper script and rules:** `keep_alive` rules (see the [README](../android/tv-helper/README.md)), with one for this
  app. The helper checks its service every 60 s and starts it when it's gone.
- Findings: a bare process start leaves the service stopped, at memory priority (`oom_score_adj`) 915–925, and it was gone
  within about 35 s. Started through its own `Close=yes` option it runs two foreground services at priority 200 and
  listens on port 7676. RSS is about 100 MB (much of it shared).
- Tested with Freely on screen: after `am force-stop`, the helper had it listening again in about 63 s, and Freely came back to
  the front. Not tested: a real low-memory kill, or a start while on an HDMI input.
- Revert the helper:
  ```sh
  adb shell 'cd /data/local/tmp/tvhelper && cp tvhelper.sh.2026-12-28b tvhelper.sh && cp rules.conf.2026-12-28b rules.conf && sh tvhelper.sh restart'
  ```

## 2026-12-28 15:22: TV Helper, second fix for slow CEC switching

Only the helper script in `/data/local/tmp/tvhelper` changed.

- Why: the 10:10 fix below removed one cause, but at the next wake the helper still acted 11 s after the Cube's request
  (15:18:37.8 → 15:18:49). `logcat -e <regex>` is very slow on this TV (18,776 lines took 57 s), so it falls behind
  when the log is busy.
- Change: `logcat -b main … | grep --line-buffered -E` instead. 2,500 lines: 3.8 s before, 0.15 s after.
- Tested with simulated messages while on HDMI 1: handled within about a second after 100 large log entries (about 2 s with
  the old filter). Not yet tested with a real wake from standby.
- Applied with: `adb push android/tv-helper/helper/tvhelper.sh /data/local/tmp/tvhelper/`, then `install.sh restart`.
- Revert:
  ```sh
  adb shell 'cd /data/local/tmp/tvhelper && cp tvhelper.sh.2026-12-28a tvhelper.sh && sh tvhelper.sh restart'
  ```

## 2026-12-28 10:10: TV Helper reacts to CEC requests without a backlog

Only the helper script in `/data/local/tmp/tvhelper` changed. No rules, system settings or packages.

- Why: just after the TV woke, the Cube asked for the TV at 10:04:54 but the helper only acted at 10:05:21. It ran
  every CEC message through a slow shell loop (44 messages took 7.7 s on the settled TV), and the TV and Cube exchange
  dozens of messages when they wake.
- Change: the `logcat` filter is now built from the `cec` rules, so only messages that match a rule reach the loop.
- Tested with simulated log messages while on HDMI 1: 44 irrelevant messages, then a `<Text View On>`, which was handled
  within about a second. Not yet tested with a real wake from standby. The Cube's own wake-up time and the TV's input
  switch (about 12 s that morning) are unaffected.
- Applied with: `adb push android/tv-helper/helper/tvhelper.sh /data/local/tmp/tvhelper/`, then `install.sh restart`.
- Revert: the previous script is kept on the TV:
  ```sh
  adb shell 'cd /data/local/tmp/tvhelper && cp tvhelper.sh.2026-12-24 tvhelper.sh && sh tvhelper.sh restart'
  ```

## 2026-12-24 17:20–17:51: TV Helper switches to an HDMI device that asks for the TV; Freely stays open

Only the helper's own files in `/data/local/tmp/tvhelper` changed. No system settings or packages.

- **17:20: new helper script and rules.** Added a CEC watcher (`cec <source> <opcode> <action>` rules) and a `toggle`
  action. New rule `cec 4 0d hdmi 1`: when the HDMI 1 device (here a Fire TV Cube, CEC logical address 4) sends
  `<Text View On>`, the helper switches the TV to HDMI 1. It ignores the message if the TV is asleep or already on
  HDMI, and acts at most once every 5 s. The TV's own CEC handling refuses that switch (it takes active source back),
  and its auto-wake setting stays off.
  Tested: a Home press on the Cube (IR, through its USB receiver) switched the TV from Freely to HDMI 1 in about 9 s.
- **17:51: Freely no longer closed 60 s after leaving it** (`close_after` rule commented out). With the streaming
  apps on an external box, the TV can keep Freely in memory, so going back to it is a warm start.
- Applied with: `adb push tvhelper.sh rules.conf …` then `install.sh rules helper/rules.conf.example`.
- Revert: the 0.1.1 files are kept on the TV:
  ```sh
  adb shell 'cd /data/local/tmp/tvhelper && cp tvhelper.sh.0.1.1 tvhelper.sh && cp rules.conf.0.1.1 rules.conf && sh tvhelper.sh restart'
  ```

## 2026-12-23 18:22–19:21: install TV Helper (now 0.1.1; stage 1, see [ADR 0001](adr/0001-tv-helper-app.md))

- Why: the Guide key goes through Amazon's Live TV app, which the low-memory killer often stops mid-start, so presses are lost.
- Applied: `android/tv-helper/install.sh install` (APK `io.github.andyb2000.tvhelper`; helper files in
  `/data/local/tmp/tvhelper`, set to mode 700/600), then `install.sh start`. Rules: the example set (Guide key 362 → Freely
  guide; close Freely 60 s after leaving it; key logging on).
- `com.amazon.tv.permission.LAUNCH_OPAPP` was granted at install. Direct test from the home screen: Freely received the
  guide request 0.25 s after the app started and showed its TV Guide, with the Live TV app not involved.
- The helper doesn't survive a reboot (stage 1); it runs as the adb shell user, ~17 MB in total.
- Revert: `android/tv-helper/install.sh uninstall` (stops the helper, removes its files and the app).
- 18:25 test with the Guide key: the helper's request reached Freely in under 1 s, but Fire OS's own Live TV relay still
  ran and sent a second request 4–7 s later, which closed the guide again. The helper was stopped (`install.sh stop`);
  the app stays installed. Next step: stop the Guide key starting the Live TV relay.
- 18:28 `pm disable com.amazon.tv.livetv/.GuideWrapperActivity` was **refused** ("Shell cannot change component state"):
  Android 11 doesn't let adb switch off parts of a system app. Nothing changed.
- 18:31 helper updated (`stop <pkg>` action, action chains) and restarted. The Guide rule now force-stops
  `com.amazon.tv.livetv` at the press, after sending Freely's guide request, and again 1 s and 3 s later, so the relay's late
  second request never arrives. Revert: `install.sh stop`; Live TV restarts on its own when needed.
- 18:45 helper fix deployed: it had been stopping by itself about 60 s after you returned to Freely (a bug in its
  "close Freely after leaving" timer). Restarted with the fix. No other change on the TV.
- 19:10 app 0.2.0 (adb client + boot start) installed to try starting the helper at boot from the TV itself. Fire OS
  blocks adb connections from the TV, so it can't work. 19:20: 0.2.0 **uninstalled** (deleting its keystore adb key, which
  the TV never approved) and 0.1.1 installed (0.1.0 plus updated text). `tvhelper.sh` updated (stale-pid check) and the
  helper restarted from the laptop. Boot start is to come from an always-on machine over adb (README, "Start at boot").

## 2026-12-22 20:36–20:51: disable more apps for memory (owner's decision: apps move to an external streaming player)

- Why: Freely leaves ~500 MB free at best, and lmkd runs a restart storm (~150 process starts in 14 min). The owner now runs
  streaming apps on an external player on HDMI 1, so the TV only needs Freely. Dependency scan: no other system APK needs these.
- Applied, one at a time: `adb shell pm disable-user --user 0 <pkg>` + `am force-stop <pkg>`, then 2 minutes watching the log:
  - `com.amazon.aca`: Alexa InstaHints (24 restarts in 14 min; voice isn't used)
  - `com.amazon.alexamediaplayer.runtime.ftv`: "Alexa, play music on the TV"
  - `com.spotify.tv.android`: Spotify (owner's app; Spotify Connect now on the external player)
  - `de.cyberdream.firenotifications.amazon`: Notifications for Fire TV (owner's app). Home Assistant notifications to the TV stop
  - `com.apple.airplay.amazon.airplay`: built-in AirPlay. AirScreen (still installed on the TV) can provide AirPlay if needed
- **Refused** (`SecurityException: Cannot disable a protected package`), unchanged: `com.amazon.adep`,
  `com.amazon.whisperlink.core.android`.
- Kept on purpose: `com.amazon.tv.livetv` (Guide/Live relay; still needed), the Appstore, AirScreen and the other installed apps.
- Verified for each: no FATAL exception, no ANR, nothing failing to reach the package, Freely stayed in the foreground. One
  Settings process death during the Fire Notifications watch was an unrelated lmkd kill of a cached process.
- Effect (Freely playing): swap in use fell by ~100 MB right away (free swap 276 → 379 MB). Re-measure after a day.
- Revert: `adb shell pm enable <pkg>`

## 2026-12-20 20:34: disable three telemetry/obsolete services (group 1 of [disable-candidates](disable-candidates-2026-12-20.md))

- Why: no visible feature, and no other APK references them. They were relaunched by boot/network broadcasts and added start/kill churn.
- Applied: `adb shell pm disable-user --user 0 <pkg>` + `am force-stop <pkg>` for:
  - `com.amazon.wirelessmetrics.service`: Wi-Fi/BT metrics upload (7 restarts since boot)
  - `com.amazon.ods.kindleconnect`: Mayday Screen Sharing (discontinued remote-support service)
  - `com.amazon.hybridadidservice`: advertising-ID refresher
- **Not applied:** `com.amazon.diode` (diagnostics uploader). `pm disable-user` refused it with
  `SecurityException: Cannot disable a protected package`. It is unchanged and still running.
- Verified: watched the log for 2 minutes while Freely played. No FATAL/ANR, no other component trying to reach them, and Freely
  still in the foreground.
- Revert: `adb shell pm enable <pkg>`
- Owner decision: built-in AirPlay, the Alexa media player and WhisperPlay (group 2) are **in use and stay enabled**.

## 2026-12-20 12:19: clean reboot to start a day-long observation (baseline)

- Applied: `adb reboot` (boot completed 12:20:37). The Home Assistant automation is **not** installed yet (owner's choice: observe first).
- Active changes: whisperjoin v1 + v2 disabled, ceviche disabled, animation scales 0.5.
- Comparison at 4 minutes uptime vs the 11:45 reboot (before the v1/ceviche disables):

  | | 11:45 reboot | 12:19 reboot |
  |---|---|---|
  | Used RAM | 1,365 MB | 1,336 MB |
  | Swap used | 375 MB | 326 MB |
  | MemAvailable | 770 MB | 756 MB |
  | Memory-killer kills since boot | 10 | 0 |
  | Process starts since boot | 185 | 177 |
  | BLE scanners | 2 | 1 (system `FCDC` only) |

- Follow-up: after a day of normal use, compare `dumpsys activity exit-info` (memory-kill counts since 12:20),
  the events-log start/kill rate, and a Freely session (does the launcher survive, how long does Home take?).

## 2026-12-20 12:05: disable older whisperjoin and ceviche (analytics)

**1. Disabled `com.amazon.whisperjoin.middleware.np`** (older Frustration-Free Setup, BLE)
- Why: still enabled after v2 was disabled. It re-registered BLE scans within 4 minutes of boot (callback scans every
  2–5 minutes, 4–83 matches each), used ~19 MB, and was relaunched repeatedly.
- Applied: `adb shell pm disable-user --user 0 com.amazon.whisperjoin.middleware.np` + `am force-stop`.
- Verified: no longer a registered scanner (its scans were callback-based, so nothing was orphaned, unlike v2). Process gone.
- Side effect: same as v2. The TV can't auto-set-up Amazon/smart-home devices over BLE.
- Revert: `adb shell pm enable com.amazon.whisperjoin.middleware.np`

**2. Disabled `com.amazon.ceviche`** (Amazon analytics pipeline: TrackEventsService, batch upload, remote config)
- Why: telemetry only. It relaunched repeatedly from boot/network/time broadcasts and was evicted during Freely.
- Pre-check: only 5 APKs reference it (venezia, neodelegate, screensaver, adep, FireTvNotificationService).
  `adep` checks `isCevicheExist()` before using it, and no code re-enables it.
- Applied: `adb shell pm disable-user --user 0 com.amazon.ceviche` + `am force-stop`.
- Verified: watched the log for 2 minutes. **No FATAL exceptions.** Other apps' access is now `BLOCKED` by AppsFilter, and nothing restarts it.
- Revert: `adb shell pm enable com.amazon.ceviche`

## 2026-12-20 12:00: force-stop Freely OpApp (one-off test, not persistent)

- `adb shell am force-stop com.vewd.core.opapp`, run from the home screen after a Freely session. It freed ~107 MB, and
  Freely relaunched fine. Nothing persists, and the next launch restarts it. Details in [freely-2026-12-20.md](freely-2026-12-20.md).

## 2026-12-20 11:45: reboot

- Why: clear the orphaned BLE PendingIntent scan left by the disabled `whisperjoin.v2`, and 17.7 days of accumulated
  state. See [analysis-2026-12-20.md](analysis-2026-12-20.md).
- Applied: `adb reboot`. Boot completed in under 1 minute.
- Result: the GATT scanner map went from 3 entries to 1. The **whisperjoin.v2 scan is gone**. The `android.uid.system` BALANCED scan
  for service data `FCDC` is **re-registered at boot** (owner still unknown). The remote is still bonded.
- State 4 minutes after boot: used RAM 1.37 GB, **swap already 375 MB used**, and MemAvailable 770 MB (650 MB before the reboot).
  185 process starts and 10 memory-killer kills during the boot storm. The older `whisperjoin.middleware.np` had already
  registered its own BLE scanner (2 entries in the scanner map). Apps auto-started at boot include iPlayer and Channel 4.
  **Conclusion:** memory pressure is structural (it returns within minutes of boot), not a slow build-up. A reboot only
  clears the orphaned scan.
- Revert: n/a.

## 2026-12-20: disable whisperjoin, speed up animations

**1. Disabled `com.amazon.whisperjoin.middleware.v2.np`** (Amazon Wi-Fi Simple Setup / Frustration-Free Setup over BLE)

- Why: crash-looping (57 restarts in 17 days, exponential back-off), and the suspected source of constant BLE scanning
  (124 random-address BLE device entries in the Bluetooth DB, a new one every ~15–20 s) that competes with the
  BLE remote. See [findings-2026-12-20.md](findings-2026-12-20.md).
- Side effect: the TV can no longer automatically set up other Amazon/smart-home devices (Echo, smart plugs, etc.)
  over Bluetooth. Re-enable temporarily if you need that.
- Applied:
  ```sh
  adb shell pm disable-user --user 0 com.amazon.whisperjoin.middleware.v2.np
  adb shell am force-stop com.amazon.whisperjoin.middleware.v2.np
  ```
- Verified: listed in `pm list packages -d`, process no longer running.
- Revert: `adb shell pm enable com.amazon.whisperjoin.middleware.v2.np`
- Follow-up: after an evening's use, check `adb shell dumpsys bluetooth_manager | grep 'Metadata created'`.
  Before the change, the most recent burst was 12-19 21:15–21:25 (while the TV was in use). If new entries keep
  appearing, whisperjoin wasn't the scanner.

**2. Animation scales 1.0 → 0.5**

- Why: makes UI transitions take half as long, so the UI feels more responsive. No functional downside.
- Before: `window_animation_scale=1.0`, `transition_animation_scale=1.0`, `animator_duration_scale` unset (default 1.0).
- Applied:
  ```sh
  adb shell settings put global window_animation_scale 0.5
  adb shell settings put global transition_animation_scale 0.5
  adb shell settings put global animator_duration_scale 0.5
  ```
- Revert:
  ```sh
  adb shell settings put global window_animation_scale 1.0
  adb shell settings put global transition_animation_scale 1.0
  adb shell settings delete global animator_duration_scale
  ```
- These can also be changed in Settings → My Fire TV → Developer Options.

---

<sub>tcl_tv v0.1.0 · https://github.com/andyb2000/tcl_tv · Author: Andy Brown (https://github.com/andyb2000) and contributors · Licence: CC BY-SA 4.0</sub>
