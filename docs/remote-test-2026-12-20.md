# Remote test (2026-12-20 12:14, in the Freely guide)

Tool: `scripts/remote-test.sh` (read-only). It records kernel key events from the BLE remote (`getevent`), the BT stack's
HID reports (`bt_btif bta_hh_le_input_rpt_notify`), and frame-stall / memory-killer logs. Summary by
`scripts/remote_test_summary.py`. Raw data: `local/captures/2026-12-20/remote-freely-guide-*`.

Conditions: after reboot, with whisperjoin v1/v2 and ceviche disabled. Freely playing Channel 4, guide open. TV on Ethernet.
Protocol: 20 × RIGHT at ~1 per second, then 10 × DOWN quickly.

## Results

| Layer | Result |
|---|---|
| BT HID reports | **60/60** (one down + one up per press) |
| Kernel key events | **20/20 RIGHT, 10/10 DOWN**, every press with its release |
| Timing | RIGHT median gap 908 ms, DOWN ~330 ms. **No bunched/late deliveries** (0 gaps < 80 ms). Hold time median 165 ms (no stuck keys). |
| On screen (owner) | **All presses registered.** RIGHT felt sluggish. DOWN was quick. |
| Input ANRs | 0 |
| Memory killer | **9 kills in ~1 s at 12:14:48–49**, mid-RIGHT sequence (launcher, livetv, prism, device.messaging, …: "min filecache is breached") |
| Main-thread stalls | Fire Notifications ~0.5 s ×3; another app 2.3 s just before the test |

## Conclusion

- **The remote and Bluetooth link are fine.** No presses were lost or delayed between the remote and the TV, so the
  remote isn't the cause.
- **Sluggish RIGHT in the guide is Freely itself.** Moving right loads new time slots: network fetches plus Chromium
  layout in the Vewd renderer, on 4 small cores with memory at the limit (the memory killer fired mid-sequence).
  DOWN only moves within already-loaded rows, so it's quick.
- The originally reported "missed presses" weren't reproduced here. Most likely they happen when the system is in the middle
  of something heavy, e.g. the ~15 s **launcher cold start after leaving Freely**. Presses made then are handled late or go
  to a window that isn't ready yet. That's the memory problem again, not the remote.

## If missed presses come back

Run `scripts/remote-test.sh 60 <label>` at that moment (e.g. right after pressing Home from Freely) and compare
the kernel event count with what happened on screen.

---

<sub>tcl_tv v0.1.0 · https://github.com/andyb2000/tcl_tv · Author: Andy Brown (https://github.com/andyb2000) and contributors · Licence: CC BY-SA 4.0</sub>
