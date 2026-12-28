# NVR database

Which CCTV recorders (NVRs) and cameras work with the CCTV pop-up in [TV Helper](../android/tv-helper/README.md#cctv-pop-up),
and how to set each one up. One page per model, from people who own one.

| NVR | Firmware | Pictures | Alerts through Home Assistant | Alerts straight from the NVR | Page |
|---|---|---|---|---|---|
| Hikvision DS-7604NI-K1/4P | V4.75.207 build 240604 | ✅ 704 × 576 | ✅ | ❓ Looks possible, but only through its API | [hikvision-ds-7604ni-k1-4p.md](hikvision-ds-7604ni-k1-4p.md) |

✅ tested and works · ❌ doesn't work · ❓ not tested

- **Pictures:** TV Helper can fetch snapshots from it. It needs Hikvision's snapshot address
  (`/ISAPI/Streaming/channels/101/picture`) and HTTP *Digest* login. Other brands aren't supported yet, but reports about them are welcome.
- **Alerts through Home Assistant:** something else notices the motion, then tells the TV over adb to show the pictures. This
  doesn't depend on the NVR being able to send alerts to other devices.
- **Alerts straight from the NVR:** the NVR sends an HTTP message to TV Helper's
  [optional listener](../android/tv-helper/README.md#optional-triggered-by-the-nvr-itself-without-home-assistant). It must let you
  enter an address, a port **and a path (URL)**, and send motion events.

## Does yours give pictures?

Run this on a computer on the same network, with your NVR's address and a view-only user. curl asks for the password:

```sh
curl --digest -u <user> -o test.jpg -w '%{http_code} %{content_type}\n' http://<nvr-ip>/ISAPI/Streaming/channels/101/picture
```

`200 image/jpeg` and a picture in `test.jpg` means it should work. `401` means the login was refused; it doesn't tell you
whether the NVR supports the address, as some answer 401 to everything until you log in.

## Adding your NVR

Either open an issue using the **NVR report** template, or open a pull request that adds `nvrs/<brand>-<model>.md` (lower case) and a
row in the table above. Copy the existing page's layout, and say what you tested and what you didn't.

**Leave out** IP addresses, serial numbers, MAC addresses, user names, passwords, device and camera names, and CCTV pictures. A Hikvision
"device name" or full model string can have the serial number on the end.

---

<sub>tcl_tv v0.1.0 · https://github.com/andyb2000/tcl_tv · Author: Andy Brown (https://github.com/andyb2000) and contributors · Licence: CC BY-SA 4.0</sub>
