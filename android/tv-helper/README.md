# TV Helper (not built yet)

A small sideloaded Android app plus a shell helper for the TCL Fire TV (`AFTMA475B1`, Fire OS 8). It makes the Guide and
Live keys open Freely directly, closes Freely after use, logs remote codes, and lets spare remote codes trigger actions.

**Status: design only.** Read the decision record first: [docs/adr/0001-tv-helper-app.md](../../docs/adr/0001-tv-helper-app.md).

> **Security:** TV Helper is installed over adb and needs **network adb left on**. It connects to the TV's own adb
> service, which gives it the same powers as a computer running adb. Only use it on a network you trust, and read
> §6 of the ADR before installing.

Planned layout:

```
android/tv-helper/
  build.sh            builds the APK with the plain Android SDK tools (no Gradle)
  app/                AndroidManifest.xml, Java sources, resources
  helper/             the shell-user helper and an example rules.conf
```

Code in this folder: GPL-3.0-or-later ([LICENSE](../../LICENSE)).

---

<sub>tcl_tv v0.1.0 · https://github.com/andyb2000/tcl_tv · Author: Andy Brown (https://github.com/andyb2000) and contributors · Licence: CC BY-SA 4.0</sub>
