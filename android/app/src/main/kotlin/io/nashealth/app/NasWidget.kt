package io.nashealth.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

/**
 * Two buttons that open the app and start the order there. The widget shows no
 * state: it would have to ask the NAS in the background, or show an old answer.
 */
class NasWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val views = RemoteViews(context.packageName, R.layout.nas_widget).apply {
            setOnClickPendingIntent(R.id.nas, open(context, Intent.ACTION_MAIN))
            setOnClickPendingIntent(R.id.wake, open(context, WAKE))
            setOnClickPendingIntent(R.id.switch_off, open(context, SWITCH_OFF))
        }
        manager.updateAppWidget(ids, views)
    }

    private fun open(context: Context, action: String): PendingIntent = PendingIntent.getActivity(
        context,
        0,
        Intent(context, MainActivity::class.java).setAction(action).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    companion object {
        const val WAKE = "io.nashealth.app.WAKE"
        const val SWITCH_OFF = "io.nashealth.app.SWITCH_OFF"
    }
}
