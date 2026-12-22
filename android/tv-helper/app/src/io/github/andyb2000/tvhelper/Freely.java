// tcl_tv v0.1.0 - https://github.com/andyb2000/tcl_tv
// Author: Andy Brown (https://github.com/andyb2000) and contributors
// SPDX-License-Identifier: GPL-3.0-or-later
package io.github.andyb2000.tvhelper;

import android.content.ActivityNotFoundException;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.os.Bundle;
import android.util.Log;

/**
 * Sends Freely (Vewd OpApp) the same OPEN_OPAPP request that Amazon's Live TV app sends when Guide or Live is pressed,
 * without going through that 140 MB relay. Values come from the Live TV app's and Freely's code on Fire OS 8.1.8.6;
 * see docs/adr/0001-tv-helper-app.md section 5.1.
 */
final class Freely {
    static final String TAG = "TVHelper";

    static final String PACKAGE = "com.vewd.core.opapp";
    static final String ACTIVITY = "com.vewd.core.opapp.OpAppActivity";
    static final String ACTION_OPEN = "com.amazon.tv.opappmanager.OPEN_OPAPP";

    static final int APP_ID = 400;
    static final int ORG_ID = 880;
    static final String INPUT_ID = "com.vewd.core.tis/.TerrestrialHbbTvInputService";

    private Freely() {}

    /** What the caller asked for: "guide" (default), "live" or "home". */
    static Intent buildIntent(String what, Bundle overrides) {
        Intent i = new Intent(ACTION_OPEN);
        i.setComponent(new ComponentName(PACKAGE, ACTIVITY));
        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        i.putExtra("app_id", APP_ID);
        i.putExtra("org_id", ORG_ID);
        i.putExtra("input_id", INPUT_ID);

        String startup;
        String launch;
        if ("live".equals(what)) {
            startup = null;               // Live: Freely resumes its player
            launch = "tv_rcu_key";
        } else if ("home".equals(what)) {
            startup = "opapp-homemenu";
            launch = "opapp_rcu_key";
        } else {
            startup = "opapp-epg";
            launch = "epg_rcu_key";
        }
        // Optional overrides, for testing other values without rebuilding (strings only).
        if (overrides != null) {
            if (overrides.containsKey("startup_location")) startup = overrides.getString("startup_location");
            if (overrides.containsKey("launch_location")) launch = overrides.getString("launch_location");
        }
        if (startup != null && !startup.isEmpty()) i.putExtra("startup_location", startup);
        if (launch != null && !launch.isEmpty()) i.putExtra("launch_location", launch);
        return i;
    }

    /** Returns null on success, or a short error message. */
    static String open(Context ctx, String what, Bundle overrides) {
        Intent i = buildIntent(what, overrides);
        try {
            ctx.startActivity(i);
            Log.i(TAG, "Freely " + what + ": sent " + i.getExtras());
            return null;
        } catch (SecurityException e) {
            Log.w(TAG, "Freely refused the request (LAUNCH_OPAPP not granted?)", e);
            return "Permission refused: " + e.getMessage();
        } catch (ActivityNotFoundException e) {
            Log.w(TAG, "Freely (" + PACKAGE + ") not found", e);
            return "Freely not found on this TV";
        }
    }
}
