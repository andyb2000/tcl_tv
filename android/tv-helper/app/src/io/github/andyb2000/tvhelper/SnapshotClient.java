// tcl_tv v0.1.0 - https://github.com/andyb2000/tcl_tv
// Author: Andy Brown (https://github.com/andyb2000) and contributors
// SPDX-License-Identifier: GPL-3.0-or-later
package io.github.andyb2000.tvhelper;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.security.MessageDigest;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/** Fetches a JPEG over HTTP with Digest login (what Hikvision uses). Never sends the password itself. No Android classes. */
final class SnapshotClient {
    static final int MAX_BYTES = 2 * 1024 * 1024;
    private final String user, pass;
    private String challenge;   // reused, so only the first picture needs the extra round trip
    private int nc;

    SnapshotClient(String user, String pass) { this.user = user; this.pass = pass; }

    byte[] get(String url) throws IOException {
        for (int attempt = 0; attempt < 2; attempt++) {
            URL u = new URL(url);
            HttpURLConnection c = (HttpURLConnection) u.openConnection();
            try {
                c.setConnectTimeout(3000);
                c.setReadTimeout(3000);
                c.setInstanceFollowRedirects(false);
                if (challenge != null) c.setRequestProperty("Authorization", answer(u.getFile()));
                int code = c.getResponseCode();
                if (code == 401 && attempt == 0) {
                    challenge = c.getHeaderField("WWW-Authenticate");
                    nc = 0;
                    if (challenge == null || !challenge.startsWith("Digest")) throw new IOException("no Digest login offered");
                    continue;
                }
                if (code != 200) throw new IOException("HTTP " + code);
                return read(c.getInputStream());
            } finally {
                c.disconnect();
            }
        }
        throw new IOException("login refused");
    }

    private static byte[] read(InputStream in) throws IOException {
        ByteArrayOutputStream out = new ByteArrayOutputStream(64 * 1024);
        byte[] buf = new byte[8192];
        for (int n; (n = in.read(buf)) > 0; ) {
            if (out.size() + n > MAX_BYTES) throw new IOException("picture too big");
            out.write(buf, 0, n);
        }
        return out.toByteArray();
    }

    private String answer(String uri) throws IOException {
        String realm = field("realm"), nonce = field("nonce"), opaque = field("opaque");
        String count = String.format("%08x", ++nc), cnonce = Long.toHexString(System.nanoTime());
        String a = md5(user + ":" + realm + ":" + pass), b = md5("GET:" + uri);
        boolean qop = field("qop") != null;
        String r = md5(qop ? a + ":" + nonce + ":" + count + ":" + cnonce + ":auth:" + b : a + ":" + nonce + ":" + b);
        return "Digest username=\"" + user + "\", realm=\"" + realm + "\", nonce=\"" + nonce + "\", uri=\"" + uri
                + "\", response=\"" + r + "\"" + (qop ? ", qop=auth, nc=" + count + ", cnonce=\"" + cnonce + "\"" : "")
                + (opaque != null ? ", opaque=\"" + opaque + "\"" : "");
    }

    private String field(String name) {
        Matcher m = Pattern.compile("[ ,]" + name + "=\"?([^\",]*)").matcher(challenge);
        return m.find() ? m.group(1) : null;
    }

    private static String md5(String s) throws IOException {
        try {
            StringBuilder h = new StringBuilder();
            for (byte x : MessageDigest.getInstance("MD5").digest(s.getBytes("UTF-8"))) h.append(String.format("%02x", x));
            return h.toString();
        } catch (java.security.NoSuchAlgorithmException e) {
            throw new IOException(e);
        }
    }
}
