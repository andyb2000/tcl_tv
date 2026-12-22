# tcl_tv v0.1.0 - https://github.com/andyb2000/tcl_tv
# Author: Andy Brown (https://github.com/andyb2000) and contributors
# SPDX-License-Identifier: GPL-3.0-or-later
"""Summarise a scripts/remote-test.sh capture directory.

Usage: python3 -I scripts/remote_test_summary.py <capture-dir>
"""
import datetime as dt
import os
import re
import statistics
import sys

d = sys.argv[1]
read = lambda name: open(os.path.join(d, name), errors='replace').read().replace('\r', '')

clock = read('clock.txt').split('\n')
year = dt.date.today().year
tz_raw = clock[2].strip()                     # e.g. +0000
tz = dt.timezone(dt.timedelta(hours=int(tz_raw[:3]), minutes=int(tz_raw[0] + tz_raw[3:5])))


def log_epoch(stamp):
    """'12-20 12:07:13.974' (TV local time) -> epoch seconds."""
    t = dt.datetime.strptime(f'{year}-{stamp}', '%Y-%m-%d %H:%M:%S.%f').replace(tzinfo=tz)
    return t.timestamp()


# Kernel key events: "[  1796236391.123456] EV_KEY  KEY_RIGHT  DOWN"
keys = []
for m in re.finditer(r'\[\s*([\d.]+)\]\s+EV_KEY\s+(\S+)\s+(DOWN|UP)', read('getevent.txt')):
    keys.append((float(m.group(1)), m.group(2), m.group(3)))
downs = [(t, k) for t, k, s in keys if s == 'DOWN']
ups = {k: 0 for _, k in downs}
for _, k, s in keys:
    if s == 'UP':
        ups[k] = ups.get(k, 0) + 1

# BT stack HID reports (one per key down and one per key up, normally)
logl = read('logcat.txt').splitlines()
hid = [log_epoch(l[:18]) for l in logl if 'bta_hh_le_input_rpt_notify' in l]

print(f"foreground: {read('foreground.txt').strip().split(' ')[-2] if read('foreground.txt').strip() else '?'}")
print(f'kernel key events: {len(downs)} presses (DOWN), {sum(ups.values())} releases (UP)')
by_key = {}
for _, k in downs:
    by_key[k] = by_key.get(k, 0) + 1
for k, n in sorted(by_key.items(), key=lambda kv: -kv[1]):
    print(f'  {k:<16} {n:3d} presses  ({ups.get(k, 0)} releases)')
print(f'BT HID reports logged by bt stack: {len(hid)} (expect ~2 per press: down + up)')

if downs:
    epoch_kernel = downs[0][0] > 1e9
    print(f"kernel timestamps are {'wall-clock' if epoch_kernel else 'monotonic'}")
    gaps = [b[0] - a[0] for a, b in zip(downs, downs[1:])]
    if gaps:
        print(f'gap between presses: min {min(gaps)*1000:.0f} ms, median {statistics.median(gaps)*1000:.0f} ms, '
              f'max {max(gaps)*1000:.0f} ms')
        bunched = sum(1 for g in gaps if g < 0.08)
        print(f'presses arriving <80 ms after the previous one (possible bunched/late delivery): {bunched}')
    holds = []
    open_down = {}
    for t, k, s in keys:
        if s == 'DOWN':
            open_down[k] = t
        elif k in open_down:
            holds.append(t - open_down.pop(k))
    if holds:
        print(f'key hold time down->up: median {statistics.median(holds)*1000:.0f} ms, max {max(holds)*1000:.0f} ms'
              ' (very long holds can mean a lost UP report -> auto-repeat)')
    if epoch_kernel and hid:
        # Match each kernel DOWN to the nearest preceding HID report: BT stack -> kernel latency
        lat = []
        for t, _ in downs:
            prior = [h for h in hid if h <= t + 0.005]
            if prior:
                lat.append(t - prior[-1])
        if lat:
            print(f'BT-stack log -> kernel event: median {statistics.median(lat)*1000:.0f} ms, max {max(lat)*1000:.0f} ms')

cho = [l for l in logl if 'Choreographer' in l and 'Skipped' in l]
skipped = [int(m.group(1)) for l in cho for m in [re.search(r'Skipped (\d+) frames', l)] if m]
print(f'Choreographer "Skipped frames" warnings (main thread stalls): {len(cho)}'
      + (f', worst {max(skipped)} frames (~{max(skipped)*16.7/1000:.1f} s)' if skipped else ''))
anr = [l for l in logl if re.search(r'ANR|dispatching timed out|not responding', l)]
print(f'input ANR / dispatch timeouts: {len(anr)}')
for l in anr[:5]:
    print('   ', l[:200])
lmk = [l for l in logl if 'lowmemorykiller' in l]
ev = read('events.txt').splitlines()
print(f'memory-killer kills during test: {len(lmk)} (lmkd log), am_kill events: {sum("am_kill" in l for l in ev)}')
