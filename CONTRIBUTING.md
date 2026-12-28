# Contributing to tcl_tv

Thank you for helping. This project collects what owners have learnt about budget **Amazon Fire OS TVs** (TCL and
other brands): their hardware, why they're slow, and what helps. The more models and measurements we have, the more
useful it gets for everyone.

## Ways to help

| What | How |
|---|---|
| **Add your TV's specs** | Run `scripts/collect-specs.sh`, then open a **TV specs** issue or a pull request adding `devices/<brand>-<model>.md`. See [devices/README.md](devices/README.md). |
| **Add your NVR** | Open an **NVR report** issue or a pull request adding `nvrs/<brand>-<model>.md`. See [nvrs/README.md](nvrs/README.md). |
| **Report what you changed and whether it helped** | Open an issue, or add to your TV's page in `devices/`. Include the undo command. |
| **Correct something** | Open a pull request, or an issue saying what's wrong and how you know. |
| **Improve or add a script** | Open a pull request. Follow the script rules below. |
| **Ask a question** | Open an issue. Say which TV and Fire OS version you have. |

You don't need to be an Android expert. "My TCL 43P655 takes 20 s to get back to the home screen after Freely" is useful.

## Ground rules

### Privacy

Never commit or post:
- serial numbers (`ro.serialno`, or the serial shown by `adb devices` for USB connections);
- Bluetooth or Wi-Fi MAC addresses;
- public IP addresses, account names, email addresses, or the name you gave your TV;
- raw `logcat`, `dumpsys` or `bugreport` output. These are full of identifiers. Summarise them instead.

Keep raw captures in `local/` (git-ignored), and commit only summaries.

### Safety

- **Read-only first.** Measure before you change anything.
- Any change you suggest must come with its **undo command**. Prefer changes you can reverse
  (`pm disable-user --user 0` can be undone with `pm enable`; `pm uninstall` of a system app can't).
- Don't suggest rooting, bootloader unlocking, exploits, flashing firmware, or bypassing Amazon's or a
  broadcaster's protections (DRM, account checks). Contributions like that won't be accepted.
- Don't include Amazon, TCL or other vendors' code, APKs, firmware files or decompiled source. Describe what you
  found in your own words.

### Say where results came from

Give the TV model, the Fire OS version and build (`getprop ro.build.display.id`), and the date. Results can change
between Fire OS updates.

## Documents

- Write in plain English. Assume the reader is a TV owner, not a developer, and explain jargon on first use.
- Name dated findings `docs/<topic>-YYYY-MM-DD.md`, and device pages `devices/<brand>-<model>.md`
  or `nvrs/<brand>-<model>.md` in lower case.
- Record every change made on a TV the way [docs/changes.md](docs/changes.md) does: what, why, exact commands,
  how to undo it.
- End each document with the standard footer (see "Headers and footers" below).

## Scripts

- **Read-only by default.** If a script changes anything on the TV, say so at the top and print the undo command.
- Take the target from `ADB_SERIAL` or an argument. Don't hard-code anyone's TV or network.
- Write output to `local/captures/<date>/`, never into tracked folders.
- Shell: `#!/usr/bin/env bash` and `set -euo pipefail`. Check with `bash -n`.
- Python: standard library only where possible. Document how to run it with `python3 -I`.
- Start each script with a comment saying what it does and how to use it, after the standard header.

## Headers and footers

Every script and document carries a link back to the project, the author and the project version.

Scripts and YAML files start with (after the `#!` line, if there is one):

```
# tcl_tv v0.1.0 - https://github.com/andyb2000/tcl_tv
# Author: Andy Brown (https://github.com/andyb2000) and contributors
# SPDX-License-Identifier: GPL-3.0-or-later
```

Markdown documents end with:

```
---

<sub>tcl_tv v0.1.0 · https://github.com/andyb2000/tcl_tv · Author: Andy Brown (https://github.com/andyb2000) and contributors · Licence: CC BY-SA 4.0</sub>
```

Copy them from an existing file, and use the current version from [VERSION](VERSION).

## Versioning

The project has one version number, kept in [VERSION](VERSION) and repeated in every header and footer. It uses
`MAJOR.MINOR.PATCH`:
- **PATCH**: corrections and small fixes.
- **MINOR**: new devices, documents, scripts or findings.
- **MAJOR**: a script's usage or output changes in a way that breaks existing use.

Contributors don't need to bump it: the maintainer does it on release, with
`scripts/set-version.sh <new-version>`, which updates every file at once.

## Pull requests

1. Fork the repository and create a branch.
2. Make your change. Keep one topic per pull request.
3. Check it for personal identifiers (see "Privacy").
4. Open the pull request and say which TV and Fire OS build you tested on.

## Licence of contributions

By contributing, you agree that your contribution is released under the project's licences: **GPL-3.0-or-later**
for code ([LICENSE](LICENSE)) and **CC BY-SA 4.0** for documentation and device data ([LICENSE-DOCS](LICENSE-DOCS)).
You'll be credited in the git history.

---

<sub>tcl_tv v0.1.0 · https://github.com/andyb2000/tcl_tv · Author: Andy Brown (https://github.com/andyb2000) and contributors · Licence: CC BY-SA 4.0</sub>
