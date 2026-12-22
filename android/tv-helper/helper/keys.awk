# tcl_tv v0.1.0 - https://github.com/andyb2000/tcl_tv
# Author: Andy Brown (https://github.com/andyb2000) and contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# TV Helper key matcher. Reads `getevent -qt` (numeric) on stdin and the rules file named by -v rules=...
# Prints, one per line (flushed):
#   LOG <text>      a key press or a raw IR scancode, for the remote log
#   ACT <action>    a rule matched; the shell runs the action
# Portable POSIX awk (Android's one-true-awk): no strtonum/gensub.
#
# Rules handled here (others are ignored):
#   key  <linux key code, decimal>  <action...>
#   scan <IR scancode, hex>         <action...>     (checked first; matches mapped and unmapped codes)

function hex(s,    i, c, n) {
    n = 0; s = tolower(s)
    for (i = 1; i <= length(s); i++) {
        c = index("0123456789abcdef", substr(s, i, 1)) - 1
        if (c < 0) return -1
        n = n * 16 + c
    }
    return n
}
function strip0(s) { s = tolower(s); sub(/^0x/, "", s); sub(/^0+/, "", s); return (s == "" ? "0" : s) }
function fire(act, ts) {
    # Debounce: the same action within 0.6 s (key bounce, double press) runs once.
    if ((act in lastrun) && ts - lastrun[act] < 0.6) return
    lastrun[act] = ts
    print "ACT " act; fflush()
}

BEGIN {
    while ((getline line < rules) > 0) {
        sub(/#.*/, "", line)
        n = split(line, f, " ")
        if (n < 3) continue
        a = f[3]; for (i = 4; i <= n; i++) a = a " " f[i]
        if (f[1] == "key" && f[2] ~ /^[0-9]+$/) keyact[f[2] + 0] = a
        else if (f[1] == "scan") scanact[strip0(f[2])] = a
    }
    close(rules)
}

# "[   38533.895121] /dev/input/event5: 0001 016a 00000001"  (the device prefix appears when several are watched)
NF >= 3 {
    type = $(NF - 2); code = $(NF - 1); val = $NF
    if (type !~ /^[0-9a-fA-F]+$/ || code !~ /^[0-9a-fA-F]+$/ || val !~ /^[0-9a-fA-F]+$/) next
    s = $0; sub(/^\[ */, "", s); ts = s + 0
    dev = "?"; for (i = 1; i <= NF; i++) if ($i ~ /^\/dev\/input\/event[0-9]+:$/) { dev = $i; sub(/:$/, "", dev) }
    t = hex(type)

    if (t == 4 && hex(code) == 4) {             # EV_MSC / MSC_SCAN: raw scancode, comes before the key
        scan[dev] = strip0(val); haskey[dev] = 0
        next
    }
    if (t == 1) {                                # EV_KEY
        kc = hex(code); v = hex(val)
        if (v != 1) next                         # only key down (0 = up, 2 = auto-repeat)
        haskey[dev] = 1
        sc = (dev in scan) ? scan[dev] : ""
        print "LOG key " kc (sc != "" ? " scan " sc : "") " " dev; fflush()
        if (sc != "" && (sc in scanact)) fire(scanact[sc], ts)
        else if (kc in keyact) fire(keyact[kc], ts)
        next
    }
    if (t == 0) {                                # EV_SYN: end of one event frame
        if ((dev in scan) && scan[dev] != "" && !haskey[dev]) {
            print "LOG scan " scan[dev] " (no key mapped) " dev; fflush()
            if (scan[dev] in scanact) fire(scanact[scan[dev]], ts)
        }
        scan[dev] = ""; haskey[dev] = 0
    }
}
