package com.feranmi.mifi_battery

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Re-ensures the periodic refresh after a reboot or an app update. WorkManager
 * already restores its own queue, but this guarantees the job is present even
 * on OEMs that are aggressive about clearing background work.
 */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        when (intent?.action) {
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED -> {
                RefreshScheduler.schedulePeriodic(context)
            }
        }
    }
}
