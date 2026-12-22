// tcl_tv v0.1.0 - https://github.com/andyb2000/tcl_tv
// Author: Andy Brown (https://github.com/andyb2000) and contributors
// SPDX-License-Identifier: GPL-3.0-or-later
package io.github.andyb2000.tvhelper;

import android.app.Activity;
import android.os.Bundle;
import android.widget.Toast;

/**
 * Invisible entry point for the helper:
 *   am start -n io.github.andyb2000.tvhelper/.OpenFreelyActivity --es action guide|live|home
 * Optional string extras startup_location / launch_location override the defaults (for testing).
 */
public class OpenFreelyActivity extends Activity {
    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        String what = getIntent().getStringExtra("action");
        if (what == null) what = "guide";
        String err = Freely.open(this, what, getIntent().getExtras());
        if (err != null) Toast.makeText(this, "TV Helper: " + err, Toast.LENGTH_LONG).show();
        finish();
    }
}
