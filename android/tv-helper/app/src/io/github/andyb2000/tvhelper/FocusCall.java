// tcl_tv v0.1.0 - https://github.com/andyb2000/tcl_tv
// Author: Andy Brown (https://github.com/andyb2000) and contributors
// SPDX-License-Identifier: GPL-3.0-or-later
package io.github.andyb2000.tvhelper;

/**
 * Prints the number of Android's setFocusedTask(int) call on this system, then ends. Not used by the app itself: the helper runs it
 * as the shell user, once per Fire OS build, because `service call` takes numbers and they can change with an update:
 *   CLASSPATH=<path of this APK> app_process /system/bin io.github.andyb2000.tvhelper.FocusCall
 * Prints nothing and exits with 1 if the call is missing or no longer takes exactly one int.
 */
public class FocusCall {
    public static void main(String[] args) {
        int n = 0;
        try {
            Class.forName("android.app.IActivityTaskManager").getMethod("setFocusedTask", int.class);
            java.lang.reflect.Field f = Class.forName("android.app.IActivityTaskManager$Stub")
                    .getDeclaredField("TRANSACTION_setFocusedTask");
            f.setAccessible(true);
            n = f.getInt(null);
        } catch (ReflectiveOperationException | RuntimeException e) {
            System.err.println(e);
        }
        if (n > 0) System.out.println(n);
        System.exit(n > 0 ? 0 : 1);
    }
}
