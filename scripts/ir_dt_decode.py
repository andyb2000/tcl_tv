#!/usr/bin/env python3
# tcl_tv v0.1.0 - https://github.com/andyb2000/tcl_tv
# Author: Andy Brown (https://github.com/andyb2000) and contributors
# SPDX-License-Identifier: GPL-3.0-or-later
"""Decode MediaTek IR receiver key tables, from a live device-tree dump or a .dtb file.

  python3 -I scripts/ir_dt_decode.py local/captures/<date>/dt-ir-<time>/   (output of scripts/ir-dt-dump.sh)
  python3 -I scripts/ir_dt_decode.py <file>.dtb                             (e.g. the standby controller's DTB)

For each receiver node it prints the decoders, the wake-from-standby keys (power_key_table), and each key table:
protocol, customer code (the IR address) and every Linux key with its IR command. Linux key names come from
/usr/include/linux/input-event-codes.h when it exists, else a built-in list of the keys that matter here.

Read-only; treats its input as untrusted data (run with python3 -I). See docs/ir-codes-2026-12-21.md.
"""
import os
import re
import struct
import sys

FALLBACK_KEYS = {
    2: "KEY_1", 3: "KEY_2", 4: "KEY_3", 5: "KEY_4", 6: "KEY_5", 7: "KEY_6", 8: "KEY_7", 9: "KEY_8",
    10: "KEY_9", 11: "KEY_0", 28: "KEY_ENTER", 102: "KEY_HOME", 103: "KEY_UP", 105: "KEY_LEFT",
    106: "KEY_RIGHT", 108: "KEY_DOWN", 113: "KEY_MUTE", 114: "KEY_VOLUMEDOWN", 115: "KEY_VOLUMEUP",
    116: "KEY_POWER", 139: "KEY_MENU", 142: "KEY_SLEEP", 143: "KEY_WAKEUP", 158: "KEY_BACK",
    164: "KEY_PLAYPAUSE", 168: "KEY_REWIND", 172: "KEY_HOMEPAGE", 174: "KEY_EXIT", 208: "KEY_FASTFORWARD",
    352: "KEY_OK", 358: "KEY_INFO", 362: "KEY_PROGRAM", 365: "KEY_EPG", 370: "KEY_SUBTITLE", 377: "KEY_TV",
    378: "KEY_TV2", 380: "KEY_VCR2", 383: "KEY_SAT2", 385: "KEY_RADIO", 388: "KEY_TEXT", 392: "KEY_AUDIO",
    393: "KEY_VIDEO", 398: "KEY_RED", 399: "KEY_GREEN", 400: "KEY_YELLOW", 401: "KEY_BLUE",
    402: "KEY_CHANNELUP", 403: "KEY_CHANNELDOWN", 641: "KEY_?641 (TV_INPUT on the BLE remote)",
    644: "KEY_?644 (TV/Live on the BLE remote)",
}


def key_names():
    names = dict(FALLBACK_KEYS)
    hdr = "/usr/include/linux/input-event-codes.h"
    if os.path.exists(hdr):
        found = {}
        for line in open(hdr):
            m = re.match(r"#define\s+(KEY_\w+|BTN_\w+)\s+(0x[0-9a-fA-F]+|\d+)\b", line)
            if m:
                found.setdefault(int(m.group(2), 0), m.group(1))
        names.update(found)
    return names


def be32(b):
    return list(struct.unpack(">%dI" % (len(b) // 4), b[: len(b) // 4 * 4]))


def text(b):
    return [x.decode(errors="replace") for x in b.rstrip(b"\0").split(b"\0")]


# ---- input 1: a directory tree of property files (from /proc/device-tree) ----
def nodes_from_dir(root):
    for dirpath, dirnames, filenames in os.walk(root):
        props = {}
        for f in filenames:
            with open(os.path.join(dirpath, f), "rb") as fh:
                props[f] = fh.read()
        yield os.path.relpath(dirpath, root), props


# ---- input 2: a flattened device tree blob ----
def nodes_from_dtb(path):
    b = open(path, "rb").read()
    if b[:4] != b"\xd0\x0d\xfe\xed":
        sys.exit(f"{path}: not a DTB")
    _, _, off_struct, off_str, _, _, _, _, size_str, _ = struct.unpack(">10I", b[:40])
    strs = b[off_str : off_str + size_str]
    p, stack, nodes = off_struct, [], {}
    while True:
        tok = struct.unpack(">I", b[p : p + 4])[0]
        p += 4
        if tok == 1:
            e = b.index(b"\0", p)
            stack.append(b[p:e].decode())
            p = (e + 4) & ~3
            nodes.setdefault("/".join(stack), {})
        elif tok == 2:
            stack.pop()
        elif tok == 3:
            ln, no = struct.unpack(">II", b[p : p + 8])
            p += 8
            name = strs[no : strs.index(b"\0", no)].decode()
            nodes["/".join(stack)][name] = b[p : p + ln]
            p = (p + ln + 3) & ~3
        elif tok == 4:
            continue
        else:
            break
    return nodes.items()


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    src = sys.argv[1]
    nodes = dict(nodes_from_dir(src) if os.path.isdir(src) else nodes_from_dtb(src))
    names = key_names()
    name = lambda k: names.get(k, f"KEY_?{k}")

    receivers = sorted({os.path.dirname(n) for n, p in nodes.items() if "ir_key_table" in p})
    if not receivers:
        sys.exit("No ir_key_table properties found.")
    for r in receivers:
        p = nodes.get(r, {})
        print(f"=== receiver node: {r or '.'}")
        for k in ("input_device_name", "ir_decoder_name", "ir_type"):
            if k in p:
                print(f"  {k}: {', '.join(text(p[k]))}")
        for k in ("input_vendor_id", "input_product_id"):
            if k in p:
                print(f"  {k}: {be32(p[k])[0]:#06x}")
        if "power_key_table" in p:
            print("  wake-from-standby keys: " + ", ".join(name(k) for k in be32(p["power_key_table"])))
        for n in sorted(x for x in nodes if os.path.dirname(x) == r and "ir_key_table" in nodes[x]):
            t = nodes[n]
            proto = ", ".join(text(t["protocol"])) if "protocol" in t else "?"
            cc = be32(t["customercode"])[0] if "customercode" in t else None
            tbl = be32(t["ir_key_table"])
            ccs = f"{cc:#06x}" if cc is not None else "?"
            print(f"\n  --- {os.path.basename(n)}: protocol {proto}, customer code {ccs}, {len(tbl) // 2} keys")
            for k, c in zip(tbl[0::2], tbl[1::2]):
                print(f"    {name(k):<28} ({k:>4})  cmd {c:#04x}")
        print()


if __name__ == "__main__":
    main()
