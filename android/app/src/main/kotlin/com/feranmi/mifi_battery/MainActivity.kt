package com.feranmi.mifi_battery

import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        // Wi-Fi-bound fetch (so it works even with mobile data / VPN on).
        MethodChannel(messenger, "mifi_battery/net").setMethodCallHandler { call, result ->
            when (call.method) {
                "fetch" -> {
                    val url = call.argument<String>("url")
                    val timeout = call.argument<Int>("timeoutMs") ?: MifiConfig.FETCH_TIMEOUT_MS
                    if (url == null) {
                        result.error("bad_args", "url required", null)
                        return@setMethodCallHandler
                    }
                    io.execute {
                        try {
                            val body = MifiFetcher.fetch(applicationContext, url, timeout)
                            main.post { result.success(body) }
                        } catch (e: WifiUnavailableException) {
                            main.post { result.error("no_wifi", e.message, null) }
                        } catch (e: Exception) {
                            main.post { result.error("fetch_failed", e.message ?: e.toString(), null) }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }

        // Background scheduling, driven from Flutter main() so alerts run with
        // no widget present.
        MethodChannel(messenger, "mifi_battery/bg").setMethodCallHandler { call, result ->
            when (call.method) {
                "scheduleRefresh" -> {
                    RefreshScheduler.schedulePeriodic(applicationContext)
                    result.success(true)
                }
                "refreshNow" -> {
                    RefreshScheduler.refreshNow(applicationContext)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }
}
