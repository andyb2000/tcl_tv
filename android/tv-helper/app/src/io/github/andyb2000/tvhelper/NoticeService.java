// tcl_tv v0.1.0 - https://github.com/andyb2000/tcl_tv
// Author: Andy Brown (https://github.com/andyb2000) and contributors
// SPDX-License-Identifier: GPL-3.0-or-later
package io.github.andyb2000.tvhelper;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.Service;
import android.content.Intent;
import android.graphics.Color;
import android.graphics.PixelFormat;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.os.Process;
import android.provider.Settings;
import android.util.Log;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.WindowManager;
import android.widget.TextView;

/**
 * Shows a short message at the top of the screen, over whatever is on, then removes itself from memory:
 *   am start-foreground-service -n io.github.andyb2000.tvhelper/.NoticeService --es text "Switching to HDMI 1" --ei secs 12
 * Used by the helper's "notice" action. A new message replaces the one on screen and restarts the time (secs: 2-30, default 12).
 */
public class NoticeService extends Service {
    private static final Handler ui = new Handler(Looper.getMainLooper());
    private TextView view;
    private final Runnable done = new Runnable() { @Override public void run() {
        if (view != null) getSystemService(WindowManager.class).removeViewImmediate(view);
        view = null;
        stopForeground(true);
        stopSelf();
        ui.postDelayed(exit, 200);
    } };
    private static final Runnable exit = new Runnable() { @Override public void run() {
        Process.killProcess(Process.myPid());   // hand the memory back now, not when Android gets round to it
    } };

    @Override public IBinder onBind(Intent i) { return null; }

    @Override public int onStartCommand(Intent i, int flags, int id) {
        ui.removeCallbacks(done);
        ui.removeCallbacks(exit);   // a message that arrives just as the last one is closing
        NotificationManager nm = getSystemService(NotificationManager.class);
        nm.createNotificationChannel(new NotificationChannel("notice", "Messages", NotificationManager.IMPORTANCE_MIN));
        startForeground(2, new Notification.Builder(this, "notice").setSmallIcon(R.drawable.ic_launcher).build());
        String text = i == null ? null : i.getStringExtra("text");
        if (text == null || text.isEmpty() || !Settings.canDrawOverlays(this)) {
            Log.w("TVHelperNotice", "nothing shown: no text, or not allowed to draw over other apps (adb shell appops set "
                    + getPackageName() + " SYSTEM_ALERT_WINDOW allow)");
            done.run();
            return START_NOT_STICKY;
        }
        if (view == null) {
            view = new TextView(this);
            view.setTextColor(Color.WHITE);
            view.setBackgroundColor(0xE0202020);
            view.setTextSize(TypedValue.COMPLEX_UNIT_PX, 44);
            view.setPadding(48, 24, 48, 24);
            view.setMaxLines(2);
            WindowManager.LayoutParams lp = new WindowManager.LayoutParams(
                    WindowManager.LayoutParams.WRAP_CONTENT, WindowManager.LayoutParams.WRAP_CONTENT,
                    WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
                    WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE | WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE,
                    PixelFormat.TRANSLUCENT);
            lp.gravity = Gravity.TOP | Gravity.CENTER_HORIZONTAL;
            lp.y = 64;
            getSystemService(WindowManager.class).addView(view, lp);
        }
        view.setText(text.length() > 80 ? text.substring(0, 80) : text);
        Log.i("TVHelperNotice", "shown");
        ui.postDelayed(done, 1000L * Math.max(2, Math.min(30, i.getIntExtra("secs", 12))));
        return START_NOT_STICKY;
    }
}
