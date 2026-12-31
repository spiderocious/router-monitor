package com.feranmi.mifi_battery

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat

/**
 * Native notifications for the background worker. Creates the SAME channel id
 * the Flutter side uses, so whichever path runs first, the channel exists.
 * If POST_NOTIFICATIONS was refused, notify() is simply swallowed.
 */
object Notifier {
    fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val mgr = context.getSystemService(NotificationManager::class.java)
            if (mgr.getNotificationChannel(MifiConfig.CHANNEL_ID) == null) {
                val channel = NotificationChannel(
                    MifiConfig.CHANNEL_ID,
                    MifiConfig.CHANNEL_NAME,
                    NotificationManager.IMPORTANCE_HIGH,
                ).apply { description = "Low and full battery alerts for the MiFi" }
                mgr.createNotificationChannel(channel)
            }
        }
    }

    fun showLow(context: Context, percent: Int) {
        show(context, MifiConfig.NOTIF_LOW_ID, "MiFi battery low",
            "Battery at $percent% and not charging — plug it in.")
    }

    fun showFull(context: Context) {
        show(context, MifiConfig.NOTIF_FULL_ID, "MiFi fully charged",
            "Battery at 100% — you can unplug it.")
    }

    private fun show(context: Context, id: Int, title: String, text: String) {
        ensureChannel(context)
        val n = NotificationCompat.Builder(context, MifiConfig.CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_lock_idle_low_battery)
            .setContentTitle(title)
            .setContentText(text)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setCategory(NotificationCompat.CATEGORY_STATUS)
            .setAutoCancel(true)
            .build()
        try {
            NotificationManagerCompat.from(context).notify(id, n)
        } catch (_: SecurityException) {
            // POST_NOTIFICATIONS not granted — keep everything else working.
        }
    }
}
