package com.feranmi.mifi_battery

import android.content.Context
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import java.util.concurrent.TimeUnit

/**
 * Owns the WorkManager scheduling.
 *
 * WorkManager persists its queue to disk and restores it after a reboot, which
 * covers the spec's "survive a reboot" requirement; BootReceiver re-ensures it
 * as a belt-and-braces. Periodic work has a hard 15-min minimum on Android,
 * which matches the spec. The job is NOT tied to the widget's lifecycle, so it
 * keeps running with no widget present.
 */
object RefreshScheduler {
    const val PERIODIC_NAME = "mifi_refresh_periodic"
    const val ONESHOT_NAME = "mifi_refresh_oneshot"
    private const val PERIOD_MINUTES = 15L

    /** Ensure the periodic worker exists. KEEP = don't reset the cadence if
     *  it's already scheduled (so repeated app launches don't churn it). */
    fun schedulePeriodic(context: Context) {
        val req = PeriodicWorkRequestBuilder<RefreshWorker>(
            PERIOD_MINUTES, TimeUnit.MINUTES,
        ).build()
        WorkManager.getInstance(context).enqueueUniquePeriodicWork(
            PERIODIC_NAME,
            ExistingPeriodicWorkPolicy.KEEP,
            req,
        )
    }

    /** Fire a single immediate refresh (widget tap / manual). */
    fun refreshNow(context: Context) {
        val req = OneTimeWorkRequestBuilder<RefreshWorker>().build()
        WorkManager.getInstance(context).enqueueUniqueWork(
            ONESHOT_NAME,
            ExistingWorkPolicy.REPLACE,
            req,
        )
    }
}
