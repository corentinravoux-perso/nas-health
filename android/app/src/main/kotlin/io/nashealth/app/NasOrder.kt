package io.nashealth.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/** One order of the widget: runs widgetMain of the app, without any screen, and shows on the widget how it goes. */
class NasOrder : Service() {
    private var engine: FlutterEngine? = null
    private var awake: PowerManager.WakeLock? = null
    private val later = Handler(Looper.getMainLooper())

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startForeground(1, notification())
        if (running) return START_NOT_STICKY
        val order = intent?.action
        val age = SystemClock.elapsedRealtime() - (intent?.getLongExtra(NasWidget.ASKED_AT, 0) ?: 0)
        // A question left on the screen is not an answer to this press.
        if (order == null || order == NasWidget.SWITCH_OFF && age > 2 * NasWidget.QUESTION_MS) {
            NasWidget.buttons(this)
            stopSelf()
            return START_NOT_STICKY
        }
        running = true
        later.removeCallbacksAndMessages(null)
        NasWidget.message(this, getString(if (order == NasWidget.WAKE) R.string.widget_waking else R.string.widget_switching_off), busy = true)
        awake = getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "$packageName:order").apply { acquire(LIMIT_MS) }
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(applicationContext)
        loader.ensureInitializationComplete(applicationContext, null)
        engine = FlutterEngine(applicationContext).apply {
            MethodChannel(dartExecutor.binaryMessenger, "nas/widget").setMethodCallHandler { call, result ->
                when (call.method) {
                    "take" -> result.success(order)
                    "done" -> {
                        result.success(null)
                        later.post { over(call.argument<String>("text")!!, call.argument<Boolean>("ok")!!) }
                    }
                    else -> result.notImplemented()
                }
            }
            dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "widgetMain"))
        }
        later.postDelayed({ over(getString(R.string.widget_no_end), false) }, LIMIT_MS)
        return START_NOT_STICKY
    }

    /** A success leaves by itself; a failure waits to be read. */
    private fun over(text: String, ok: Boolean) {
        if (!running) return
        running = false
        later.removeCallbacksAndMessages(null)
        engine?.destroy()
        engine = null
        awake?.takeIf { it.isHeld }?.release()
        NasWidget.message(this, text, busy = false)
        if (ok) {
            later.postDelayed({
                NasWidget.buttons(this)
                stopSelf()
            }, 8000)
        } else {
            stopSelf()
        }
    }

    override fun onTimeout(startId: Int) {
        over(getString(R.string.widget_no_end), false)
        stopSelf()
    }

    override fun onDestroy() {
        over(getString(R.string.widget_no_end), false)
        later.removeCallbacksAndMessages(null)
        super.onDestroy()
    }

    private fun notification(): Notification {
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel("order", getString(R.string.widget_channel), NotificationManager.IMPORTANCE_LOW))
            Notification.Builder(this, "order")
        } else {
            @Suppress("DEPRECATION") Notification.Builder(this)
        }
        return builder.setSmallIcon(R.drawable.widget_power).setContentTitle(getString(R.string.widget_channel)).build()
    }

    companion object {
        /** Android stops such a service after three minutes. */
        const val LIMIT_MS = 170_000L

        @JvmStatic
        var running = false
            private set
    }
}
