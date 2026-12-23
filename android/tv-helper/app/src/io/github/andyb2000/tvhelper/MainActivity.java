// tcl_tv v0.1.0 - https://github.com/andyb2000/tcl_tv
// Author: Andy Brown (https://github.com/andyb2000) and contributors
// SPDX-License-Identifier: GPL-3.0-or-later
package io.github.andyb2000.tvhelper;

import android.app.Activity;
import android.content.pm.PackageManager;
import android.graphics.Typeface;
import android.os.Bundle;
import android.view.Gravity;
import android.view.View;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

/**
 * Test buttons for the direct Freely requests, and what the helper is. The helper is installed and started over adb from
 * another machine (android/tv-helper/install.sh, or Home Assistant at boot): Fire OS refuses adb connections that start
 * on the TV itself, so the app can't start it.
 */
public class MainActivity extends Activity {
    private TextView status;

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        int pad = dp(32);

        LinearLayout col = new LinearLayout(this);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setPadding(pad, pad, pad, pad);

        TextView title = new TextView(this);
        title.setText("TV Helper " + versionName());
        title.setTextSize(28);
        title.setTypeface(Typeface.DEFAULT_BOLD);
        col.addView(title);

        TextView intro = new TextView(this);
        intro.setTextSize(16);
        intro.setPadding(0, dp(8), 0, dp(16));
        intro.setText("Opens Freely's guide and Live directly, instead of through Amazon's Live TV app. "
                + "Use the buttons to test. The remote-watching helper is installed and started over adb from "
                + "another machine (a computer or Home Assistant): Fire OS blocks adb from the TV itself. "
                + "See android/tv-helper/README.md.");
        col.addView(intro);

        LinearLayout row = new LinearLayout(this);
        row.setOrientation(LinearLayout.HORIZONTAL);
        row.addView(button("Freely guide", "guide"));
        row.addView(button("Freely (Live)", "live"));
        row.addView(button("Freely menu", "home"));
        col.addView(row);

        status = new TextView(this);
        status.setTextSize(16);
        status.setPadding(0, dp(16), 0, dp(16));
        status.setText(permissionLine());
        col.addView(status);

        TextView sec = new TextView(this);
        sec.setTextSize(14);
        sec.setText("Security: this app is sideloaded. The helper needs network adb left on, which lets approved "
                + "computers control the TV. Only use it on a network you trust. Details: "
                + "docs/adr/0001-tv-helper-app.md, section 6.");
        col.addView(sec);

        ScrollView scroll = new ScrollView(this);
        scroll.addView(col);
        setContentView(scroll);
        row.getChildAt(0).requestFocus();
    }

    private Button button(String label, final String what) {
        Button b = new Button(this);
        b.setText(label);
        b.setGravity(Gravity.CENTER);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        lp.setMarginEnd(dp(16));
        b.setLayoutParams(lp);
        b.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                String err = Freely.open(MainActivity.this, what, null);
                status.setText(err == null ? "Sent: Freely " + what : "Failed: " + err);
            }
        });
        return b;
    }

    private String permissionLine() {
        int r = checkSelfPermission("com.amazon.tv.permission.LAUNCH_OPAPP");
        return r == PackageManager.PERMISSION_GRANTED
                ? "Permission to open Freely: granted"
                : "Permission to open Freely: NOT granted (Fire OS may have changed)";
    }

    private String versionName() {
        try {
            return getPackageManager().getPackageInfo(getPackageName(), 0).versionName;
        } catch (PackageManager.NameNotFoundException e) {
            return "";
        }
    }

    private int dp(int v) {
        return Math.round(v * getResources().getDisplayMetrics().density);
    }
}
