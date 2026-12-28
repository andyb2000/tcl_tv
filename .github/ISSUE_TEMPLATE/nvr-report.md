---
name: NVR report
about: Add your CCTV recorder or camera to the NVR database
title: "NVR: <brand> <model>"
labels: nvr-report
---

<!--
Please do NOT include IP addresses, serial numbers, MAC addresses, user names, passwords, device or camera names, or CCTV pictures.
A Hikvision "device name" or full model string can have the serial number on the end.
"Not tested" is a fine answer to any question.
-->

## NVR or camera

- Brand and model (as on the label):
- Firmware version and build:
- TV and TV Helper version you tested with:

## Pictures

- Snapshot address that works (without the IP address):
- Result of the curl test in nvrs/README.md (e.g. `200 image/jpeg`):
- Picture size (width x height):
- Does the TV Helper pop-up show it?

## Alerts

- What triggers the pop-up (Home Assistant, the NVR itself, something else)?
- Can the NVR send HTTP alerts? Menu name, and whether you can enter a path (URL) as well as an address and port:
- Which events does it send (motion, line crossing...)?

## Set-up steps

<!-- menu names and settings someone else with this model would need -->
