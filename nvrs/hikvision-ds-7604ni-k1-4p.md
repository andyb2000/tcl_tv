# Hikvision DS-7604NI-K1/4P

4-channel NVR with 4 PoE camera ports. Checked 2026-12-28 with [TV Helper](../android/tv-helper/README.md) 0.4.0 on a
[TCL 55V6D-UK](../devices/tcl-55v6d-uk.md).

| Property | Value |
|---|---|
| Firmware | V4.75.207 build 240604 |
| Web interface | V4.0.1 build 231207 |
| Snapshot address | `/ISAPI/Streaming/channels/<channel>/picture` |
| Channel numbers | Camera 1 = `101` (tested). Hikvision's pattern makes camera 2 `201`, camera 3 `301`, camera 4 `401` |
| Snapshot size | 704 × 576 |
| Login offered for snapshots | HTTP Digest only, which TV Helper needs. Basic login isn't offered |
| Time to first picture on the TV | 0.2–0.5 s |

## What works

| | Result |
|---|---|
| Pictures in the pop-up | ✅ Tested |
| Triggered by Home Assistant over adb | ✅ Tested |
| Triggered by the NVR itself | ❓ Not tested. Looks possible through the NVR's API (see below) |

## Set it up

Menu names come from this firmware's English web interface. The user and password steps weren't tried one by one, so small details may differ.

1. **Give the NVR a fixed IP address**, in your router or in the NVR's network settings.
2. **Make a user just for the TV.** In the NVR's web interface, go to **Configuration → System → User Management → Add**:
   - level **Guest**, with its own password;
   - permission **Remote Live View** for only the cameras you want to show, and nothing else.

   If the pop-up then gets no picture, check this permission first.
3. **Check it from a computer** (curl asks for the password). You want `200 image/jpeg`:

   ```sh
   curl --digest -u <user> -o test.jpg -w '%{http_code} %{content_type}\n' http://<nvr-ip>/ISAPI/Streaming/channels/101/picture
   ```

4. **Give the login to TV Helper and test it**, from `android/tv-helper`:

   ```sh
   export ADB_SERIAL=<tv-ip>:5555
   ./install.sh cctv-login      # asks for the NVR address, user and password
   ./install.sh cctv 101 br     # camera 1, bottom right
   ```

5. **Turn on motion detection** for the camera in the NVR, if it isn't already.
6. **Trigger it from Home Assistant.** Use the camera's motion sensor to start this action (replace `media_player.fire_tv` with your TV):

   ```yaml
   - action: androidtv.adb_command
     target:
       entity_id: media_player.fire_tv
     data:
       command: >-
         dumpsys power | grep -q mWakefulness=Awake && am start-foreground-service
         -n io.github.andyb2000.tvhelper/.CctvService --es cam 101 --ei count 6 --ei every 1000
         --es pos br --ei opacity 80 --ei width 480
   ```

   All the options are in the [TV Helper README](../android/tv-helper/README.md#cctv-pop-up).

## Can the NVR trigger it directly?

**Probably, but it's not tested.** TV Helper's optional listener needs the NVR to send motion events by HTTP to an address with a secret path.
No page in this firmware's web interface sets that up, but the NVR's API (ISAPI) has it. This only reads the setting (log in as an administrator):

```sh
curl --digest -u <admin-user> http://<nvr-ip>/ISAPI/Event/notification/httpHosts
```

On this NVR it returned one entry, with an address, a port, **a path** (`url`), `HTTP` and `XML`, which are the things the listener needs.

**Check what's there before changing anything.** On the NVR we checked, the only entry was already in use, sending events to Home Assistant
(port 8123, path `/api/hikvision`). Overwriting it would stop those events. We don't know yet whether the NVR accepts a second entry, or
exactly which events it sends. If Home Assistant already gets them, let it trigger the pop-up as above.

Two settings in the web interface look right, but aren't:

| Setting (Configuration → Network → Advanced) | Why it doesn't help |
|---|---|
| **Alarm Receiver Settings** | Only covers video loss, video reconnect, disk full and disk error. No motion events, and no box for a path. The NVR may hide this tab. |
| **Other → Alarm Host IP / Port** | Address and port only, with no box for a path. |

---

<sub>tcl_tv v0.1.0 · https://github.com/andyb2000/tcl_tv · Author: Andy Brown (https://github.com/andyb2000) and contributors · Licence: CC BY-SA 4.0</sub>
