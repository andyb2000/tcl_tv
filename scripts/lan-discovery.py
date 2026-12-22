#!/usr/bin/env python3
# tcl_tv v0.1.0 - https://github.com/andyb2000/tcl_tv
# Author: Andy Brown (https://github.com/andyb2000) and contributors
# SPDX-License-Identifier: GPL-3.0-or-later
"""List what devices on the LAN advertise as cast/AirPlay/Spotify/DIAL/Matter targets (read-only).

Sends mDNS PTR queries and an SSDP M-SEARCH, listens for a few seconds and prints responders grouped by IP.
Used to check before/after that the TV is no longer visible as a casting destination.

Usage: python3 -I scripts/lan-discovery.py [seconds=5] [--ip 192.168.55.241]
Standard library only. Run it with -I and from outside firmware/.
"""
import socket
import struct
import sys
import time

SERVICES = [
    "_airplay._tcp.local", "_raop._tcp.local",          # AirPlay video / audio (built-in AirPlay, AirScreen)
    "_googlecast._tcp.local",                           # Google Cast (AirScreen can emulate this)
    "_spotify-connect._tcp.local",                      # Spotify Connect
    "_amzn-wplay._tcp.local", "_amzn-alexa._tcp.local",  # Amazon WhisperPlay / Alexa
    "_matter._tcp.local", "_matterc._udp.local", "_matterd._udp.local",  # Matter (incl. Matter Casting)
    "_dlna._tcp.local", "_androidtvremote2._tcp.local", "_hap._tcp.local",
]


def mdns_query(names):
    """Build one DNS query packet with a PTR question per name (QU bit set so replies may be unicast)."""
    header = struct.pack(">HHHHHH", 0, 0, len(names), 0, 0, 0)
    body = b""
    for n in names:
        for label in n.split("."):
            body += bytes([len(label)]) + label.encode()
        body += b"\x00" + struct.pack(">HH", 12, 0x8001)
    return header + body


def read_name(data, off, depth=0):
    labels = []
    while off < len(data) and depth < 20:
        ln = data[off]
        if ln == 0:
            return ".".join(labels), off + 1
        if ln & 0xC0 == 0xC0:
            ptr = ((ln & 0x3F) << 8) | data[off + 1]
            name, _ = read_name(data, ptr, depth + 1)
            labels.append(name)
            return ".".join(labels), off + 2
        labels.append(data[off + 1:off + 1 + ln].decode(errors="replace"))
        off += 1 + ln
    return ".".join(labels), off


def parse_mdns(data):
    """Return (service, instance) pairs from PTR records in any section."""
    out = []
    try:
        _id, _fl, qd, an, ns, ar = struct.unpack(">HHHHHH", data[:12])
        off = 12
        for _ in range(qd):
            _, off = read_name(data, off)
            off += 4
        for _ in range(an + ns + ar):
            name, off = read_name(data, off)
            rtype, _cls, _ttl, rdlen = struct.unpack(">HHIH", data[off:off + 10])
            off += 10
            if rtype == 12:
                target, _ = read_name(data, off)
                out.append((name, target))
            off += rdlen
    except (struct.error, IndexError):
        pass
    return out


def main():
    secs = 5.0
    only_ip = None
    args = sys.argv[1:]
    if "--ip" in args:
        i = args.index("--ip")
        only_ip = args[i + 1]
        del args[i:i + 2]
    if args:
        secs = float(args[0])

    found = {}  # ip -> set of strings

    m = socket.socket(socket.AF_INET, socket.SOCK_DGRAM, socket.IPPROTO_UDP)
    m.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    m.setsockopt(socket.IPPROTO_IP, socket.IP_MULTICAST_TTL, 255)
    m.bind(("", 0))
    m.setblocking(False)
    for i in range(0, len(SERVICES), 4):
        m.sendto(mdns_query(SERVICES[i:i + 4]), ("224.0.0.251", 5353))

    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM, socket.IPPROTO_UDP)
    s.setsockopt(socket.IPPROTO_IP, socket.IP_MULTICAST_TTL, 4)
    s.bind(("", 0))
    s.setblocking(False)
    for st in ("ssdp:all", "urn:dial-multiscreen-org:service:dial:1"):
        msg = ("M-SEARCH * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\nMAN: \"ssdp:discover\"\r\n"
               f"MX: 2\r\nST: {st}\r\n\r\n").encode()
        s.sendto(msg, ("239.255.255.250", 1900))

    end = time.time() + secs
    while time.time() < end:
        for sock, kind in ((m, "mdns"), (s, "ssdp")):
            try:
                data, (ip, _port) = sock.recvfrom(9000)
            except BlockingIOError:
                continue
            if kind == "mdns":
                for svc, inst in parse_mdns(data):
                    if any(svc.startswith(x.split(".local")[0]) for x in SERVICES):
                        found.setdefault(ip, set()).add(f"mDNS {svc}")
            else:
                text = data.decode(errors="replace")
                st = next((ln.split(":", 1)[1].strip() for ln in text.split("\r\n")
                           if ln.lower().startswith("st:")), "?")
                server = next((ln.split(":", 1)[1].strip() for ln in text.split("\r\n")
                               if ln.lower().startswith("server:")), "")
                found.setdefault(ip, set()).add(f"SSDP {st}" + (f"  [{server[:60]}]" if server else ""))
        time.sleep(0.02)

    for ip in sorted(found, key=lambda a: tuple(int(x) for x in a.split("."))):
        if only_ip and ip != only_ip:
            continue
        print(ip)
        for item in sorted(found[ip]):
            print("   ", item)
    if only_ip and only_ip not in found:
        print(f"{only_ip}: nothing advertised")


if __name__ == "__main__":
    main()
