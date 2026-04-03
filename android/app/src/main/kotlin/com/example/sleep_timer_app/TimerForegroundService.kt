package com.example.sleep_timer_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.os.Build
import android.os.IBinder
import android.view.KeyEvent
import android.util.Log
import androidx.core.app.NotificationCompat
import java.util.Timer
import java.util.TimerTask

class TimerForegroundService : Service() {

    private val logTag = "TimerForegroundService"

    companion object {
        const val ACTION_START = "ACTION_START"
        const val ACTION_STOP  = "ACTION_STOP"
        const val EXTRA_TOTAL_SECONDS = "totalSeconds"
        const val EXTRA_FADE_SECONDS  = "fadeSeconds"
        const val CHANNEL_ID      = "sleep_timer_channel"
        const val NOTIFICATION_ID = 1001

        @Volatile var onTick: ((Int) -> Unit)? = null
        @Volatile var onFinish: (() -> Unit)? = null

        @Volatile private var isRunning: Boolean = false
        @Volatile private var endEpochMillis: Long = 0L
        @Volatile private var currentFadeSeconds: Int = 30

        fun getCurrentState(): Map<String, Any> {
            val remaining = getRemainingSeconds()
            val running = isRunning && remaining > 0
            if (!running) {
                isRunning = false
                endEpochMillis = 0L
            }

            return mapOf(
                "isRunning" to running,
                "remaining" to remaining,
                "fadeSeconds" to currentFadeSeconds
            )
        }

        private fun getRemainingSeconds(): Int {
            if (!isRunning) return 0
            val millisLeft = endEpochMillis - System.currentTimeMillis()
            if (millisLeft <= 0L) return 0
            return ((millisLeft + 999L) / 1000L).toInt()
        }

        private fun markStarted(totalSeconds: Int, fadeSeconds: Int) {
            isRunning = true
            currentFadeSeconds = fadeSeconds
            endEpochMillis = System.currentTimeMillis() + (totalSeconds * 1000L)
        }

        private fun markStopped() {
            isRunning = false
            endEpochMillis = 0L
        }
    }

    private var timer: Timer? = null
    private var remainingSeconds = 0
    private var fadeSeconds = 30

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_START -> {
                remainingSeconds = intent.getIntExtra(EXTRA_TOTAL_SECONDS, 0)
                fadeSeconds      = intent.getIntExtra(EXTRA_FADE_SECONDS, 30)
                if (remainingSeconds <= 0) {
                    stopCountdown()
                    markStopped()
                    stopForegroundCompat()
                    stopSelf()
                    return START_NOT_STICKY
                }

                markStarted(remainingSeconds, fadeSeconds)
                try {
                    startForeground(NOTIFICATION_ID, buildNotification(formatTime(remainingSeconds)))
                    startCountdown()
                } catch (e: Exception) {
                    Log.e(logTag, "Failed to start foreground timer", e)
                    markStopped()
                    stopSelf()
                }
            }
            ACTION_STOP -> {
                stopCountdown()
                markStopped()
                stopForegroundCompat()
                stopSelf()
            }
        }
        return START_NOT_STICKY
    }

    private fun startCountdown() {
        timer?.cancel()
        timer = Timer()
        timer!!.scheduleAtFixedRate(object : TimerTask() {
            override fun run() {
                remainingSeconds = getCurrentState()["remaining"] as Int

                if (remainingSeconds > 0) {
                    updateNotification(formatTime(remainingSeconds))
                    onTick?.invoke(remainingSeconds)
                } else {
                    timer?.cancel()
                    timer = null
                    markStopped()
                    fadeOutAndPause()
                    onFinish?.invoke()
                    stopForegroundCompat()
                    stopSelf()
                }
            }
        }, 1000L, 1000L)
    }

    private fun stopCountdown() {
        timer?.cancel()
        timer = null
    }

    private fun fadeOutAndPause() {
        val audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val originalVolume = audioManager.getStreamVolume(AudioManager.STREAM_MUSIC)

        if (fadeSeconds <= 0) {
            sendMediaPause(audioManager)
            return
        }

        Thread {
            try {
                val steps = fadeSeconds * 10   // step every 100 ms
                for (i in steps downTo 0) {
                    val newVol = (originalVolume * i / steps)
                    audioManager.setStreamVolume(AudioManager.STREAM_MUSIC, newVol, 0)
                    Thread.sleep(100)
                }
                sendMediaPause(audioManager)
                // Restore volume after a short pause
                Thread.sleep(1000)
                audioManager.setStreamVolume(AudioManager.STREAM_MUSIC, originalVolume, 0)
            } catch (e: Exception) {
                Log.e(logTag, "Fade out failed", e)
            }
        }.start()
    }

    private fun sendMediaPause(audioManager: AudioManager) {
        audioManager.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_MEDIA_PAUSE))
        Thread.sleep(100)
        audioManager.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_UP,   KeyEvent.KEYCODE_MEDIA_PAUSE))
    }

    private fun formatTime(sec: Int): String {
        val h = sec / 3600
        val m = (sec % 3600) / 60
        val s = sec % 60
        return "%02d:%02d:%02d".format(h, m, s)
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Sleep Timer",
                NotificationManager.IMPORTANCE_LOW
            ).apply { description = "Hiển thị thời gian đếm ngược" }
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        }
    }

    private fun buildNotification(timeText: String): Notification {
        val pendingIntent = PendingIntent.getActivity(
            this, 0,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("Sleep Timer")
            .setContentText(timeText)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentIntent(pendingIntent)
            .setOngoing(true)
            .setSilent(true)
            .build()
    }

    private fun updateNotification(timeText: String) {
        getSystemService(NotificationManager::class.java)
            .notify(NOTIFICATION_ID, buildNotification(timeText))
    }

    private fun stopForegroundCompat() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
    }

    override fun onDestroy() {
        stopCountdown()
        markStopped()
        super.onDestroy()
    }
}
