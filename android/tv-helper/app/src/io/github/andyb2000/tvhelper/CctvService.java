// tcl_tv v0.1.0 - https://github.com/andyb2000/tcl_tv
// Author: Andy Brown (https://github.com/andyb2000) and contributors
// SPDX-License-Identifier: GPL-3.0-or-later
package io.github.andyb2000.tvhelper;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.Service;
import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.PixelFormat;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.os.Process;
import android.os.SystemClock;
import android.provider.Settings;
import android.util.Base64;
import android.util.Log;
import android.view.Gravity;
import android.view.WindowManager;
import android.widget.ImageView;
import java.io.File;
import java.io.BufferedReader;
import java.io.FileOutputStream;
import java.io.FileReader;

/**
 * Shows CCTV pictures in a corner, over whatever is on screen, then removes itself from memory:
 *   am start-foreground-service -n io.github.andyb2000.tvhelper/.CctvService --es cam 101 --ei count 6 --ei every 1000 --es pos br
 * pos: br, bl, tr or tl (bottom/top, right/left); bottom right if left out.
 * --ei opacity 80: 100 = solid, lower = more see-through (20-100, default 80).
 * --ei width 640: width on screen in pixels (160-1800, default 640); the height follows the picture's own shape,
 * unless --ei height is given too (90-1000), which stretches the picture to fit (for cameras that send it squashed).
 * NVR address and login: lines nvr=http://…, user=, pass=, sent once as base64 in --es conf and kept in the app's private
 * storage (cctv.conf), which other apps and adb can't read.
 */
public class CctvService extends Service {
    private final Handler ui = new Handler(Looper.getMainLooper());
    private ImageView view;
    private volatile int shows;   // pictures still to show; a new trigger tops it up instead of stacking windows
    private volatile String cam;
    private volatile int every, width, height;
    private int gravity;
    private float alpha;
    private static boolean running;   // main thread only; static so a trigger just after stopSelf() is seen too

    @Override public IBinder onBind(Intent i) { return null; }

    @Override public int onStartCommand(Intent i, int flags, int id) {
        NotificationManager nm = getSystemService(NotificationManager.class);
        nm.createNotificationChannel(new NotificationChannel("cctv", "CCTV", NotificationManager.IMPORTANCE_MIN));
        startForeground(1, new Notification.Builder(this, "cctv").setSmallIcon(R.drawable.ic_launcher).build());
        String conf = i == null ? null : i.getStringExtra("conf");
        if (conf != null) {
            try {
                FileOutputStream out = openFileOutput("cctv.conf", MODE_PRIVATE);
                try { out.write(Base64.decode(conf, Base64.DEFAULT)); } finally { out.close(); }
                Log.i("TVHelperCctv", "settings saved");
            } catch (Exception e) {
                Log.w("TVHelperCctv", "settings not saved: " + e.getMessage());
            }
            if (!running) finish();
            return START_NOT_STICKY;
        }
        if (!Settings.canDrawOverlays(this)) {
            Log.w("TVHelperCctv", "not allowed to show pictures over other apps. Run: adb shell appops set "
                    + getPackageName() + " SYSTEM_ALERT_WINDOW allow");
            finish();
            return START_NOT_STICKY;
        }
        String c = i == null ? null : i.getStringExtra("cam");
        cam = c != null && c.matches("[0-9]{1,5}") ? c : "101";
        String pos = i == null ? null : i.getStringExtra("pos");
        if (pos == null) pos = "br";
        gravity = (pos.startsWith("t") ? Gravity.TOP : Gravity.BOTTOM) | (pos.endsWith("l") ? Gravity.START : Gravity.END);
        alpha = Math.max(20, Math.min(100, i == null ? 80 : i.getIntExtra("opacity", 80))) / 100f;
        width = Math.max(160, Math.min(1800, i == null ? 640 : i.getIntExtra("width", 640)));
        height = i == null ? 0 : i.getIntExtra("height", 0);
        if (height != 0) height = Math.max(90, Math.min(1000, height));
        shows = Math.max(1, Math.min(30, i == null ? 4 : i.getIntExtra("count", 4)));
        every = Math.max(500, Math.min(5000, i == null ? 1000 : i.getIntExtra("every", 1000)));
        if (!running) {
            running = true;
            new Thread(new Runnable() { @Override public void run() { loop(); } }, "cctv").start();
        }
        return START_NOT_STICKY;
    }

    private void loop() {
        long hardStop = SystemClock.elapsedRealtime() + 60000;
        Bitmap[] pair = new Bitmap[2];   // drawn in turn, so memory doesn't grow with the number of pictures
        try {
            String nvr = "", user = "", pass = "";
            BufferedReader in = new BufferedReader(new FileReader(new File(getFilesDir(), "cctv.conf")));
            try {   // plain "name=value" lines; everything after the first = is the value, whatever characters it has
                for (String s; (s = in.readLine()) != null; ) {
                    if (s.startsWith("nvr=")) nvr = s.substring(4).trim();
                    else if (s.startsWith("user=")) user = s.substring(5);
                    else if (s.startsWith("pass=")) pass = s.substring(5);
                }
            } finally { in.close(); }
            SnapshotClient http = new SnapshotClient(user, pass);
            long begun = SystemClock.elapsedRealtime();
            boolean first = true;
            for (int n = 0; shows > 0 && SystemClock.elapsedRealtime() < hardStop; n ^= 1) {
                long t = SystemClock.elapsedRealtime();
                shows--;
                byte[] jpg = http.get(nvr + "/ISAPI/Streaming/channels/" + cam + "/picture");
                pair[n] = decode(jpg, pair[n], width);
                show(pair[n]);
                if (first) { first = false; Log.i("TVHelperCctv", "first picture after " + (SystemClock.elapsedRealtime() - begun) + " ms, " + pair[n].getWidth() + "x" + pair[n].getHeight()); }
                SystemClock.sleep(Math.max(0, every - (SystemClock.elapsedRealtime() - t)));
            }
            SystemClock.sleep(2000);
        } catch (Exception e) {
            Log.w("TVHelperCctv", "stopped: " + e.getMessage());
        }
        ui.post(new Runnable() { @Override public void run() {
            if (view != null) getSystemService(WindowManager.class).removeViewImmediate(view);
            view = null;
            running = false;
            finish();
        } });
    }

    private void finish() {
        stopForeground(true);
        stopSelf();
        ui.postDelayed(new Runnable() { @Override public void run() {
            if (!running) Process.killProcess(Process.myPid());
        } }, 200);   // hand the memory back now, not when Android gets round to it
    }

    private static Bitmap decode(byte[] jpg, Bitmap reuse, int width) throws Exception {
        BitmapFactory.Options o = new BitmapFactory.Options();
        o.inJustDecodeBounds = true;
        BitmapFactory.decodeByteArray(jpg, 0, jpg.length, o);
        o.inJustDecodeBounds = false;
        o.inSampleSize = 1;
        while (o.outWidth / (o.inSampleSize * 2) >= width) o.inSampleSize *= 2;
        o.inPreferredConfig = Bitmap.Config.RGB_565;
        o.inMutable = true;
        o.inBitmap = reuse;
        Bitmap b;
        try { b = BitmapFactory.decodeByteArray(jpg, 0, jpg.length, o); }
        catch (IllegalArgumentException sizeChanged) { o.inBitmap = null; b = BitmapFactory.decodeByteArray(jpg, 0, jpg.length, o); }
        if (b == null) throw new Exception("not a picture");
        return b;
    }

    private void show(final Bitmap b) {
        ui.post(new Runnable() { @Override public void run() {
            int h = height != 0 ? height : Math.min(1000, Math.round((float) width * b.getHeight() / b.getWidth()));
            if (view == null) {
                view = new ImageView(CctvService.this);
                view.setScaleType(ImageView.ScaleType.FIT_XY);   // the window already has the picture's shape
                WindowManager.LayoutParams lp = new WindowManager.LayoutParams(width, h,
                        WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
                        WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE | WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE,
                        PixelFormat.OPAQUE);
                lp.gravity = gravity;
                lp.alpha = alpha;   // blended by the system, no extra drawing here
                lp.x = lp.y = 48;
                getSystemService(WindowManager.class).addView(view, lp);
            }
            view.setImageBitmap(b);
        } });
    }
}
