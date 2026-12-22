# Device database

One page per TV model. Each one comes from a real TV, collected over adb with
[scripts/collect-specs.sh](../scripts/collect-specs.sh) or the commands in the main [README](../README.md#submit-your-tvs-specs).

| TV model | Fire TV model | Codename | Fire OS | SoC | CPU | RAM | Remote | Page |
|---|---|---|---|---|---|---|---|---|
| TCL 55V6D-UK | AFTMA475B1 | ginzaeu | 8.1.8.6 (Android 11) | MediaTek MT5896 | 4 × Cortex-A55, 32-bit | 1.8 GB | BLE | [tcl-55v6d-uk.md](tcl-55v6d-uk.md) |

## Adding your TV

1. Run `scripts/collect-specs.sh > my-tv.md`, or the manual commands in the main README.
2. Read the output, and remove anything you don't want to share.
3. Either open an issue using the **TV specs** template and paste it in, or open a pull request that adds
   `devices/<brand>-<model>.md` and a row in the table above.

Name the file after the TV, in lower case, e.g. `tcl-50c655-uk.md` or `toshiba-43uf3d63db.md`.

---

<sub>tcl_tv v0.1.0 · https://github.com/andyb2000/tcl_tv · Author: Andy Brown (https://github.com/andyb2000) and contributors · Licence: CC BY-SA 4.0</sub>
