package com.feranmi.mifi_battery

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/**
 * Fetches the MiFi status over the Wi-Fi network EXPLICITLY, so it works even
 * when mobile data or a VPN is the default route.
 *
 * It asks ConnectivityManager for a network with TRANSPORT_WIFI and
 * NOT_VPN, then opens the connection through that specific [Network] object
 * ([Network.openConnection]). This bypasses the default route / VPN.
 */
class WifiUnavailableException(msg: String) : IOException(msg)

object MifiFetcher {

    /**
     * Blocking fetch. Returns the response body on HTTP 200, else throws.
     * Safe to call on a background thread (WorkManager) — NOT the main thread.
     */
    @Throws(IOException::class)
    fun fetch(context: Context, url: String, timeoutMs: Int): String {
        val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE)
                as ConnectivityManager
        val wifi = acquireWifiNetwork(cm, timeoutMs)
            ?: throw WifiUnavailableException("no Wi-Fi network available")

        val conn = wifi.openConnection(URL(url)) as HttpURLConnection
        try {
            conn.connectTimeout = timeoutMs
            conn.readTimeout = timeoutMs
            conn.requestMethod = "GET"
            conn.useCaches = false
            conn.setRequestProperty("Accept", "*/*")
            conn.setRequestProperty("Connection", "close")
            val code = conn.responseCode
            if (code != 200) {
                throw IOException("HTTP $code")
            }
            return conn.inputStream.bufferedReader().use { it.readText() }
        } finally {
            conn.disconnect()
        }
    }

    /**
     * Request (and briefly wait for) a Wi-Fi network. Returns null if none
     * becomes available within the timeout. The callback is unregistered
     * before returning; we only need the Network handle to open one socket.
     */
    private fun acquireWifiNetwork(cm: ConnectivityManager, timeoutMs: Int): Network? {
        // Fast path (the normal case: phone already on the MiFi's Wi-Fi).
        // Enumerate current networks and pick a Wi-Fi, non-VPN one. Works even
        // if the Wi-Fi has no upstream internet (common for a MiFi on battery),
        // because we don't require NET_CAPABILITY_INTERNET.
        findExistingWifi(cm)?.let { return it }

        // Fallback: observe for a Wi-Fi network to appear. registerNetworkCallback
        // only needs ACCESS_NETWORK_STATE (no CHANGE_NETWORK_STATE), and does not
        // ask the system to bring up a new network — it just watches.
        val request = NetworkRequest.Builder()
            .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
            .build()

        val latch = CountDownLatch(1)
        val found = java.util.concurrent.atomic.AtomicReference<Network?>(null)
        val cb = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                val caps = cm.getNetworkCapabilities(network)
                if (caps == null || !caps.hasTransport(NetworkCapabilities.TRANSPORT_VPN)) {
                    found.set(network)
                    latch.countDown()
                }
            }
        }
        return try {
            cm.registerNetworkCallback(request, cb)
            latch.await(timeoutMs.toLong(), TimeUnit.MILLISECONDS)
            found.get() ?: findExistingWifi(cm)
        } catch (e: Exception) {
            null
        } finally {
            try {
                cm.unregisterNetworkCallback(cb)
            } catch (_: Exception) {
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun findExistingWifi(cm: ConnectivityManager): Network? =
        cm.allNetworks.firstOrNull { n ->
            cm.getNetworkCapabilities(n)?.let {
                it.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) &&
                    !it.hasTransport(NetworkCapabilities.TRANSPORT_VPN)
            } == true
        }
}
