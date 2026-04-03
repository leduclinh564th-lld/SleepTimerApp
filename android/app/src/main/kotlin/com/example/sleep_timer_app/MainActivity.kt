package com.example.sleep_timer_app

import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private val METHOD_CHANNEL = "sleep_timer"
    private val EVENT_CHANNEL  = "sleep_timer_events"

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        // Request POST_NOTIFICATIONS permission on Android 13+
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            if (checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS)
                != PackageManager.PERMISSION_GRANTED
            ) {
                requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), 100)
            }
        }

    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // EventChannel: forward timer ticks from native service to Flutter
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    TimerForegroundService.onTick = { remaining ->
                        runOnUiThread { events?.success(mapOf("remaining" to remaining)) }
                    }
                    TimerForegroundService.onFinish = {
                        runOnUiThread { events?.success(mapOf("finished" to true)) }
                    }

                    val state = TimerForegroundService.getCurrentState()
                    if (state["isRunning"] == true) {
                        runOnUiThread { events?.success(mapOf("remaining" to state["remaining"])) }
                    }
                }

                override fun onCancel(arguments: Any?) {
                    TimerForegroundService.onTick = null
                    TimerForegroundService.onFinish = null
                }
            })

        // MethodChannel: start / stop the timer foreground service
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startTimer" -> {
                        val totalSeconds = call.argument<Int>("totalSeconds") ?: 0
                        val fadeSeconds = call.argument<Int>("fadeSeconds") ?: 30
                        val intent = Intent(this, TimerForegroundService::class.java).apply {
                            action = TimerForegroundService.ACTION_START
                            putExtra(TimerForegroundService.EXTRA_TOTAL_SECONDS, totalSeconds)
                            putExtra(TimerForegroundService.EXTRA_FADE_SECONDS, fadeSeconds)
                        }

                        try {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                startForegroundService(intent)
                            } else {
                                startService(intent)
                            }
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("START_TIMER_FAILED", e.message, null)
                        }
                    }

                    "stopTimer" -> {
                        try {
                            startService(Intent(this, TimerForegroundService::class.java).apply {
                                action = TimerForegroundService.ACTION_STOP
                            })
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("STOP_TIMER_FAILED", e.message, null)
                        }
                    }

                    "getTimerState" -> {
                        result.success(TimerForegroundService.getCurrentState())
                    }

                    else -> result.notImplemented()
                }
            }
    }
}