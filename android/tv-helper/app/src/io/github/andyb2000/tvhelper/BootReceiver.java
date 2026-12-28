// tcl_tv v0.1.0 - https://github.com/andyb2000/tcl_tv
// Author: Andy Brown (https://github.com/andyb2000) and contributors
// SPDX-License-Identifier: GPL-3.0-or-later
package io.github.andyb2000.tvhelper;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

/** Starts the optional listener after a restart or an app update. Disabled in the manifest; ListenService enables it. */
public class BootReceiver extends BroadcastReceiver {
    @Override public void onReceive(Context c, Intent i) {
        String a = i.getAction();
        if (Intent.ACTION_BOOT_COMPLETED.equals(a) || Intent.ACTION_MY_PACKAGE_REPLACED.equals(a))
            c.startForegroundService(new Intent(c, ListenService.class));
    }
}
