// tcl_tv v0.1.0 - https://github.com/andyb2000/tcl_tv
// Author: Andy Brown (https://github.com/andyb2000) and contributors
// SPDX-License-Identifier: GPL-3.0-or-later
package io.github.andyb2000.tvhelper;

import java.io.IOException;
import java.io.InputStream;
import java.net.InetAddress;
import java.net.InetSocketAddress;
import java.net.ServerSocket;
import java.net.Socket;
import java.security.MessageDigest;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Waits for "show the camera" web requests: GET or POST http://tv:port/SECRET or /SECRET/101 (101 = NVR channel).
 * If the body is a Hikvision event (XML or JSON), only active motion-type events count, and its channel is used when the
 * address has none. One connection at a time, short time limits, small size limits. Sleeps in accept(): no polling.
 * No Android classes, so it can be tested on a computer.
 */
final class TriggerServer {
    interface Listener { void show(String cam); }

    static final int MAX_HEAD = 4096, KEEP_BODY = 8192, MAX_BODY = 4 * 1024 * 1024;
    private static final long TOTAL_MS = 5000;
    private static final Pattern TYPE = Pattern.compile("eventType\"?\\s*[>:]\\s*\"?([A-Za-z]+)");
    private static final Pattern STATE = Pattern.compile("eventState\"?\\s*[>:]\\s*\"?([A-Za-z]+)");
    private static final Pattern CHANNEL = Pattern.compile("(?:dynChannelID|channelID)\"?\\s*[>:]\\s*\"?([0-9]{1,3})");
    private static final String EVENTS = ",vmd,linedetection,fielddetection,regionentrance,regionexiting,pir,";

    private final ServerSocket server = new ServerSocket();
    private final byte[] secret;
    private final InetAddress from;   // null = any address
    private final long gapMs;
    private final Listener listener;
    private long last;
    private boolean fired;

    TriggerServer(int port, String secret, String from, long gapMs, Listener listener) throws IOException {
        if (!secret.matches("[A-Za-z0-9]{16,64}")) throw new IOException("secret must be 16-64 letters and digits");
        if (!from.isEmpty() && !from.matches("[0-9.]{7,15}")) throw new IOException("from must be an IPv4 address");
        this.secret = secret.getBytes("US-ASCII");
        this.from = from.isEmpty() ? null : InetAddress.getByName(from);
        this.gapMs = gapMs;
        this.listener = listener;
        server.setReuseAddress(true);
        server.bind(new InetSocketAddress(port), 4);
    }

    /** Runs until close(). */
    void run() {
        while (!server.isClosed()) {
            try {
                Socket s = server.accept();
                try { handle(s); } catch (IOException | RuntimeException badRequest) { /* drop it, wait for the next */ }
                finally { s.close(); }
            } catch (IOException e) {
                if (server.isClosed()) return;
                try { Thread.sleep(1000); } catch (InterruptedException i) { return; }   // never spin on an error
            }
        }
    }

    void close() {
        try { server.close(); } catch (IOException ignored) { }
    }

    private void handle(Socket s) throws IOException {
        if (from != null && !from.equals(s.getInetAddress())) return;
        long deadline = System.nanoTime() / 1000000 + TOTAL_MS;
        InputStream in = s.getInputStream();
        StringBuilder head = new StringBuilder();
        byte[] buf = new byte[1024];
        int end = -1;
        while (end < 0) {
            int n = read(s, in, buf, buf.length, deadline);
            if (n < 0 || head.length() + n > MAX_HEAD + buf.length) return;
            head.append(new String(buf, 0, n, "ISO-8859-1"));
            end = head.indexOf("\r\n\r\n");
        }
        String body = head.substring(end + 4);
        String[] line = head.substring(0, head.indexOf("\r\n")).split(" ");
        String[] path = line.length == 3 ? line[1].split("/") : new String[0];
        if (path.length < 2 || path.length > 3 || !(line[0].equals("GET") || line[0].equals("POST"))
                || !MessageDigest.isEqual(path[1].getBytes("ISO-8859-1"), secret)) {
            reply(s, "404 Not Found");
            return;
        }
        String cam = path.length == 3 ? path[2] : null;
        if (cam != null && !cam.matches("[0-9]{1,5}")) { reply(s, "404 Not Found"); return; }

        // Read the rest so the NVR doesn't log an error; only the start is kept (events can carry a picture).
        Matcher m = Pattern.compile("(?i)\r\ncontent-length: *([0-9]{1,8})\r\n").matcher(head.substring(0, end + 2));
        long left = (m.find() ? Math.min(MAX_BODY, Long.parseLong(m.group(1))) : 0) - body.length();
        StringBuilder text = new StringBuilder(body);
        while (left > 0) {
            int n = read(s, in, buf, (int) Math.min(buf.length, left), deadline);
            if (n < 0) break;
            left -= n;
            if (text.length() < KEEP_BODY) text.append(new String(buf, 0, n, "ISO-8859-1"));
        }
        reply(s, "200 OK");

        String type = find(TYPE, text), state = find(STATE, text), channel = find(CHANNEL, text);
        if (text.length() > 0 && type == null) return;   // a body that isn't an event
        if (type != null && !EVENTS.contains("," + type.toLowerCase(java.util.Locale.ROOT) + ",")) return;
        if (state != null && !state.equalsIgnoreCase("active")) return;
        if (cam == null) cam = channel != null ? channel + "01" : "101";
        long now = System.nanoTime() / 1000000;
        if (fired && now - last < gapMs) return;   // NVRs repeat an event about once a second while it lasts
        fired = true;
        last = now;
        listener.show(cam);
    }

    private static int read(Socket s, InputStream in, byte[] buf, int max, long deadline) throws IOException {
        long left = deadline - System.nanoTime() / 1000000;
        if (left <= 0) throw new IOException("too slow");
        s.setSoTimeout((int) left);
        return in.read(buf, 0, max);
    }

    private static String find(Pattern p, CharSequence s) {
        Matcher m = p.matcher(s);
        return m.find() ? m.group(1) : null;
    }

    private static void reply(Socket s, String status) throws IOException {
        s.getOutputStream().write(("HTTP/1.1 " + status + "\r\nContent-Length: 0\r\nConnection: close\r\n\r\n").getBytes("US-ASCII"));
    }
}
