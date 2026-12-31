package com.feranmi.mifi_battery

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase

/**
 * Logs background readings to the SAME SQLite database the Flutter side uses
 * (sqflite's `ReadingLog`, file `mifi_readings.db` in the app's databases dir).
 * The headless worker has no Flutter engine, so it writes directly with
 * Android's SQLite. Schema MUST match lib/src/reading_log.dart.
 */
object RefreshLog {
    private const val DB = "mifi_readings.db"
    private const val TABLE = "readings"
    private const val RETENTION_DAYS = 30L

    private fun open(context: Context): SQLiteDatabase {
        // Same path sqflite uses: context.getDatabasePath(name).
        val path = context.getDatabasePath(DB)
        path.parentFile?.mkdirs()
        val db = SQLiteDatabase.openOrCreateDatabase(path, null)
        // WAL + busy timeout so concurrent writes from sqflite (foreground) and
        // this worker (background) don't collide with "database is locked".
        try {
            db.enableWriteAheadLogging()
            db.rawQuery("PRAGMA busy_timeout=3000", null).use { it.moveToFirst() }
        } catch (_: Exception) {
        }
        db.execSQL(
            "CREATE TABLE IF NOT EXISTS $TABLE (" +
                "ts INTEGER PRIMARY KEY, percent INTEGER NOT NULL, " +
                "charging INTEGER NOT NULL, reachable INTEGER NOT NULL)"
        )
        db.execSQL("CREATE INDEX IF NOT EXISTS idx_ts ON $TABLE(ts)")
        return db
    }

    fun log(
        context: Context,
        ts: Long,
        percent: Int,
        charging: Boolean,
        reachable: Boolean,
    ) {
        try {
            open(context).use { db ->
                val cv = ContentValues().apply {
                    put("ts", ts)
                    put("percent", percent)
                    put("charging", if (charging) 1 else 0)
                    put("reachable", if (reachable) 1 else 0)
                }
                db.insertWithOnConflict(
                    TABLE, null, cv, SQLiteDatabase.CONFLICT_REPLACE,
                )
                val cutoff = ts - RETENTION_DAYS * 24 * 3600 * 1000
                db.delete(TABLE, "ts < ?", arrayOf(cutoff.toString()))
            }
        } catch (_: Exception) {
            // Logging must never crash the worker.
        }
    }
}
