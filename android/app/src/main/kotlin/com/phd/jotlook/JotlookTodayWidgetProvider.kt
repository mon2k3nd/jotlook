package com.phd.jotlook

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.graphics.BitmapFactory
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import java.io.File

class JotlookTodayWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {
        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_today)
            val imagePath = widgetData.getString("today_widget_image_path", null)
            val pendingIntent = HomeWidgetLaunchIntent.getActivity(
                context,
                MainActivity::class.java,
                Uri.parse("jotlook://open/camera")
            )
            views.setOnClickPendingIntent(R.id.widget_today_root, pendingIntent)

            if (imagePath != null) {
                val file = File(imagePath)
                if (file.exists()) {
                    val bitmap = BitmapFactory.decodeFile(file.absolutePath)
                    if (bitmap != null) {
                        views.setImageViewBitmap(R.id.widget_today_image, bitmap)
                        views.setViewVisibility(R.id.widget_today_image, View.VISIBLE)
                        views.setViewVisibility(R.id.widget_today_placeholder, View.GONE)
                        appWidgetManager.updateAppWidget(appWidgetId, views)
                        continue
                    }
                }
            }
            views.setViewVisibility(R.id.widget_today_image, View.GONE)
            views.setViewVisibility(R.id.widget_today_placeholder, View.VISIBLE)
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}
