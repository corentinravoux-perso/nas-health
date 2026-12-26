package io.nashealth.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.View
import android.widget.RemoteViews

/**
 * Two buttons that wake the NAS up or switch it off without opening the app: [NasOrder] does the
 * work. Switching off takes a second press, on another button. The widget shows no state: it would
 * have to ask the NAS all day. It only tells how the last order goes.
 */
class NasWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        if (!NasOrder.running) buttons(context)
    }

    /** After an update of the app, Samsung drops onUpdate and only sends this; without it, a press opens the app. */
    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) =
        onUpdate(context, manager, intArrayOf(id))

    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            ASK -> if (!NasOrder.running) {
                question(context)
                val asked = turn
                val pending = goAsync()
                Handler(Looper.getMainLooper()).postDelayed({
                    if (turn == asked) buttons(context)
                    pending.finish()
                }, QUESTION_MS)
            }
            BUTTONS -> if (!NasOrder.running) buttons(context)
            else -> super.onReceive(context, intent)
        }
    }

    companion object {
        const val WAKE = "wake"
        const val SWITCH_OFF = "switchOff"
        const val ASKED_AT = "askedAt"
        const val QUESTION_MS = 6000L
        private const val ASK = "io.nashealth.app.ASK"
        private const val BUTTONS = "io.nashealth.app.BUTTONS"

        /** Changes with what is shown: an old question must not wipe out what came after it. */
        private var turn = 0

        fun buttons(context: Context) = show(context) {
            setTextViewText(R.id.wake, context.getString(R.string.widget_wake))
            setTextViewText(R.id.switch_off, context.getString(R.string.widget_switch_off))
            setOnClickPendingIntent(R.id.wake, order(context, WAKE))
            setOnClickPendingIntent(R.id.switch_off, press(context, ASK))
        }

        private fun question(context: Context) = show(context) {
            setTextViewText(R.id.wake, context.getString(R.string.widget_keep))
            setTextViewText(R.id.switch_off, context.getString(R.string.widget_confirm))
            setOnClickPendingIntent(R.id.wake, press(context, BUTTONS))
            setOnClickPendingIntent(R.id.switch_off, order(context, SWITCH_OFF))
        }

        /** How the order goes. A press brings the buttons back, once it is over. */
        fun message(context: Context, text: String, busy: Boolean) = show(context, message = true, busy) {
            setTextViewText(R.id.message, text)
            setOnClickPendingIntent(R.id.message, press(context, BUTTONS))
        }

        private fun show(context: Context, message: Boolean = false, busy: Boolean = false, fill: RemoteViews.() -> Unit) {
            turn++
            val views = RemoteViews(context.packageName, R.layout.nas_widget)
            val app = Intent(context, MainActivity::class.java).setAction(Intent.ACTION_MAIN).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            views.setOnClickPendingIntent(R.id.nas, PendingIntent.getActivity(context, 0, app, FLAGS))
            // All of them each time: the widget on the screen keeps what it is not told.
            fun visible(id: Int, on: Boolean) = views.setViewVisibility(id, if (on) View.VISIBLE else View.GONE)
            visible(R.id.wake, !message)
            visible(R.id.switch_off, !message)
            visible(R.id.message, message)
            visible(R.id.busy, busy)
            views.fill()
            AppWidgetManager.getInstance(context).updateAppWidget(ComponentName(context, NasWidget::class.java), views)
        }

        private const val FLAGS = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE

        private fun press(context: Context, action: String) =
            PendingIntent.getBroadcast(context, 0, Intent(context, NasWidget::class.java).setAction(action), FLAGS)

        private fun order(context: Context, action: String): PendingIntent {
            val intent = Intent(context, NasOrder::class.java).setAction(action).putExtra(ASKED_AT, SystemClock.elapsedRealtime())
            return if (android.os.Build.VERSION.SDK_INT >= 26) PendingIntent.getForegroundService(context, 0, intent, FLAGS)
            else PendingIntent.getService(context, 0, intent, FLAGS)
        }
    }
}
