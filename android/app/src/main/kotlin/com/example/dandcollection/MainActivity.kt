package com.example.dandcollection

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createNotificationChannel()
    }

    // The backend sends every push on channel "dand_default" (android.notification.channel_id).
    // Android 8+ only shows pushes on a channel that exists, so it's created here; creating it
    // again is a no-op. It's also the default channel in AndroidManifest.xml.
    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            "dand_default",
            "Trades, bids and messages",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Outbid alerts, trade and order updates, and new messages"
        }
        getSystemService(NotificationManager::class.java)?.createNotificationChannel(channel)
    }
}
