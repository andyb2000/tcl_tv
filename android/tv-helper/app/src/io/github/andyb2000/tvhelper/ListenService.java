// tcl_tv v0.1.0 - https://github.com/andyb2000/tcl_tv
// Author: Andy Brown (https://github.com/andyb2000) and contributors
// SPDX-License-Identifier: GPL-3.0-or-later
package io.github.andyb2000.tvhelper;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.Service;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.os.IBinder;
import android.os.PowerManager;
import android.util.Base64;
import android.util.Log;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.util.Properties;

/**
 * OPTIONAL, off unless turned on: keeps the app running and listens for the NVR's own alerts (TriggerServer), for people with
 * no Home Assistant. While off, nothing here ever runs: BootReceiver is disabled in the manifest, so Android doesn't start it.
 *   on:  am start-foreground-service -n io.github.andyb2000.tvhelper/.ListenService --es conf BASE64
 *        (lines port=, secret=, from=, gap=, and the CctvService options count= every= opacity= width= height= pos=)
 *   off: am start-foreground-service -n io.github.andyb2000.tvhelper/.ListenService --es do off
 */
public class ListenService extends Service {
    private static final String TAG = "TVHelperListen", CONF = "listen.conf";
    private TriggerServer server;

    @Override public IBinder onBind(Intent i) { return null; }

    @Override public int onStartCommand(Intent i, int flags, int id) {
        NotificationManager nm = getSystemService(NotificationManager.class);
        nm.createNotificationChannel(new NotificationChannel("listen", "CCTV listener", NotificationManager.IMPORTANCE_MIN));
        startForeground(2, new Notification.Builder(this, "listen").setSmallIcon(R.drawable.ic_launcher).build());
        String conf = i == null ? null : i.getStringExtra("conf");
        try {
            if (i != null && "off".equals(i.getStringExtra("do"))) {
                new File(getFilesDir(), CONF).delete();
                Log.i(TAG, "turned off");
                return stop();
            }
            if (conf != null) {
                FileOutputStream out = openFileOutput(CONF, MODE_PRIVATE);
                try { out.write(Base64.decode(conf, Base64.DEFAULT)); } finally { out.close(); }
            }
            if (server != null) { server.close(); server = null; }
            listen();
            startAtBoot(true);
            return START_STICKY;
        } catch (Exception e) {
            Log.w(TAG, "not listening: " + e.getMessage());
            return stop();
        }
    }

    private int stop() {
        startAtBoot(false);
        if (server != null) { server.close(); server = null; }
        stopForeground(true);
        stopSelf();
        return START_NOT_STICKY;
    }

    private void startAtBoot(boolean on) {
        getPackageManager().setComponentEnabledSetting(new ComponentName(this, BootReceiver.class),
                on ? PackageManager.COMPONENT_ENABLED_STATE_ENABLED : PackageManager.COMPONENT_ENABLED_STATE_DEFAULT,
                PackageManager.DONT_KILL_APP);
    }

    private void listen() throws Exception {
        final Properties p = new Properties();
        FileInputStream in = new FileInputStream(new File(getFilesDir(), CONF));
        try { p.load(in); } finally { in.close(); }
        int port = Integer.parseInt(p.getProperty("port", "8970"));
        long gap = Long.parseLong(p.getProperty("gap", "10")) * 1000;
        final TriggerServer s = new TriggerServer(port, p.getProperty("secret", ""), p.getProperty("from", ""), gap,
                new TriggerServer.Listener() { @Override public void show(String cam) { popUp(cam, p); } });
        server = s;
        new Thread(new Runnable() { @Override public void run() { s.run(); } }, "listen").start();
        Log.i(TAG, "listening on port " + port);
    }

    private void popUp(String cam, Properties p) {
        if (!((PowerManager) getSystemService(Context.POWER_SERVICE)).isInteractive()) return;   // TV asleep
        Intent i = new Intent(this, CctvService.class).putExtra("cam", cam);
        for (String k : new String[] {"count", "every", "opacity", "width", "height"}) {
            String v = p.getProperty(k);
            if (v != null && v.matches("[0-9]{1,4}")) i.putExtra(k, Integer.parseInt(v));
        }
        if (p.getProperty("pos") != null) i.putExtra("pos", p.getProperty("pos"));
        startForegroundService(i);
    }

    @Override public void onDestroy() {
        if (server != null) server.close();
        android.os.Process.killProcess(android.os.Process.myPid());   // hand the memory back straight away
    }
}
