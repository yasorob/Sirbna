package com.sirbna.sirbna

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Person
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.Uri
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.util.Log
import io.flutter.plugin.common.MethodChannel

/**
 * Tells Android that a call is on. Without this it silences the microphone as
 * soon as another app is in front. The notification shows how long the call
 * has been, opens it, and can end it. See lib/data/call_keeper.dart.
 */
class CallService : Service() {
    private var awake: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == END) {
            channel?.invokeMethod("hangUp", null)
            return START_NOT_STICKY
        }
        val call = call
        if (call == null) {
            stopSelf()
            return START_NOT_STICKY
        }
        current = this
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                startForeground(ID, note(call), ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE)
            } else {
                startForeground(ID, note(call))
            }
            if (awake == null) {
                awake = getSystemService(PowerManager::class.java)
                    .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "sirbna:call")
                    .apply { acquire(3 * 60 * 60 * 1000L) }
            }
            Log.i("Sirbna", "call kept")
        } catch (e: RuntimeException) {
            // Not allowed now. The call goes on while the app is in front.
            Log.w("Sirbna", "call not kept", e)
            stopSelf()
        }
        return START_NOT_STICKY
    }

    private fun note(call: Call): Notification {
        val manager = getSystemService(NotificationManager::class.java)
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val made = NotificationChannel(CHANNEL, call.channel, NotificationManager.IMPORTANCE_DEFAULT)
            made.setSound(null, null)
            made.enableVibration(false)
            manager.createNotificationChannel(made)
            Notification.Builder(this, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val fixed = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val open = PendingIntent.getActivity(
            this, 11,
            Intent(this, MainActivity::class.java)
                .setAction(Intent.ACTION_VIEW)
                .setData(Uri.parse("sirbna://call")),
            fixed,
        )
        val end = PendingIntent.getService(
            this, 12, Intent(this, CallService::class.java).setAction(END), fixed,
        )
        builder.setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(call.name)
            .setContentText(call.line)
            .setColor(0xFF0A8F86.toInt())
            .setCategory(Notification.CATEGORY_CALL)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            // Not folded together with the app's other notifications.
            .setGroup("call")
            .setColorized(true)
            .setContentIntent(open)
        if (call.since > 0) {
            builder.setWhen(call.since).setShowWhen(true).setUsesChronometer(true)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
            val name = call.name.ifEmpty { call.line }
            builder.setStyle(
                Notification.CallStyle.forOngoingCall(Person.Builder().setName(name).build(), end),
            )
        } else {
            @Suppress("DEPRECATION")
            builder.addAction(R.drawable.ic_notification, call.end, end)
        }
        return builder.build()
    }

    /** Swiping the app away ends its call: nothing is left to carry it. */
    override fun onTaskRemoved(rootIntent: Intent?) = stopSelf()

    override fun onDestroy() {
        awake?.let { if (it.isHeld) it.release() }
        awake = null
        if (current === this) current = null
        super.onDestroy()
    }

    class Call(
        val name: String, val line: String, val end: String, val channel: String, val since: Long,
    )

    companion object {
        private const val ID = 503
        private const val CHANNEL = "call_on_1"
        private const val END = "com.sirbna.sirbna.END_CALL"
        private var call: Call? = null
        private var current: CallService? = null
        var channel: MethodChannel? = null

        val isOn: Boolean get() = call != null

        fun show(context: Context, next: Call) {
            call = next
            val running = current
            if (running != null) {
                running.getSystemService(NotificationManager::class.java).notify(ID, running.note(next))
                return
            }
            val intent = Intent(context, CallService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun hide(context: Context) {
            call = null
            context.stopService(Intent(context, CallService::class.java))
        }
    }
}
