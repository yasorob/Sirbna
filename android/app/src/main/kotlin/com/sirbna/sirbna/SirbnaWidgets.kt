package com.sirbna.sirbna

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Shader
import android.graphics.Typeface
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import java.net.HttpURLConnection
import java.net.URL
import org.json.JSONArray
import org.json.JSONObject

// The home screen widgets. The app, and its service while the app is closed,
// leave what to show in the preferences. See lib/data/home_widgets_io.dart.

private fun data(context: Context): SharedPreferences = HomeWidgetPlugin.getData(context)

private fun open(context: Context, path: String): PendingIntent =
    HomeWidgetLaunchIntent.getActivity(
        context, MainActivity::class.java, Uri.parse("sirbna://$path"),
    )

private fun ask(context: Context): PendingIntent = PendingIntent.getBroadcast(
    context, 7, Intent(context, AskReceiver::class.java),
    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
)

/** The app's own language, which can differ from the phone's. */
private fun RemoteViews.say(prefs: SharedPreferences, view: Int, key: String) {
    prefs.getString(key, null)?.let { setTextViewText(view, it) }
}

private fun RemoteViews.turn(prefs: SharedPreferences) {
    if (!prefs.contains("w_rtl")) return
    setInt(
        R.id.w_root, "setLayoutDirection",
        if (prefs.getBoolean("w_rtl", true)) View.LAYOUT_DIRECTION_RTL else View.LAYOUT_DIRECTION_LTR,
    )
}

class FamilyWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) draw(context, manager, id)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context, manager: AppWidgetManager, id: Int, options: Bundle,
    ) = draw(context, manager, id)

    private fun draw(context: Context, manager: AppWidgetManager, id: Int) {
        val prefs = data(context)
        val views = RemoteViews(context.packageName, R.layout.widget_family)
        views.turn(prefs)
        views.setOnClickPendingIntent(R.id.w_root, open(context, "map"))
        val people = try {
            JSONArray(prefs.getString("w_people", "[]"))
        } catch (e: org.json.JSONException) {
            JSONArray()
        }
        views.removeAllViews(R.id.w_rows)
        views.setViewVisibility(R.id.w_empty, if (people.length() == 0) View.VISIBLE else View.GONE)
        views.say(prefs, R.id.w_empty, "w_open")
        views.say(prefs, R.id.w_title, "w_title")
        val high = manager.getAppWidgetOptions(id)
            .getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 160)
        val room = ((high - 44) / 48).coerceIn(1, 8)
        val shown = minOf(room, people.length())
        for (i in 0 until shown) {
            views.addView(R.id.w_rows, row(context, prefs, people.getJSONObject(i)))
        }
        val more = people.length() - shown
        views.setTextViewText(R.id.w_more, if (more > 0) "+$more" else "")
        manager.updateAppWidget(id, views)
    }

    private fun row(context: Context, prefs: SharedPreferences, person: JSONObject): RemoteViews {
        val row = RemoteViews(context.packageName, R.layout.widget_row)
        row.setTextViewText(R.id.w_name, person.optString("name"))
        row.setTextViewText(R.id.w_line, person.optString("line"))
        val battery = person.optInt("battery", -1)
        row.setTextViewText(R.id.w_battery, if (battery < 0) "" else "$battery%")
        row.setTextColor(
            R.id.w_battery,
            context.getColor(if (battery in 0..15) R.color.w_low else R.color.w_muted),
        )
        row.setImageViewBitmap(
            R.id.w_face,
            face(
                prefs.getString("w_photo_" + person.optString("id"), null),
                person.optString("letters"),
                person.optLong("color", 0xFF0A8F86L).toInt(),
            ),
        )
        row.setOnClickPendingIntent(
            R.id.w_row, open(context, "member?id=" + Uri.encode(person.optString("id"))),
        )
        return row
    }

    /** The photo in a circle, or the letters on the person's color. */
    private fun face(path: String?, letters: String, color: Int): Bitmap {
        val side = 114
        val out = Bitmap.createBitmap(side, side, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(out)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
        val half = side / 2f
        val photo = path?.let { BitmapFactory.decodeFile(it) }
        if (photo != null) {
            val scale = side.toFloat() / minOf(photo.width, photo.height)
            paint.shader = BitmapShader(photo, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply {
                setLocalMatrix(Matrix().apply { setScale(scale, scale) })
            }
            canvas.drawCircle(half, half, half, paint)
        } else {
            paint.color = color
            canvas.drawCircle(half, half, half, paint)
            paint.color = 0xFFFFFFFF.toInt()
            paint.textSize = 42f
            paint.typeface = Typeface.DEFAULT_BOLD
            paint.textAlign = Paint.Align.CENTER
            canvas.drawText(letters, half, half - (paint.ascent() + paint.descent()) / 2, paint)
        }
        return out
    }
}

class AskWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) =
        show(context, "w_ask")

    companion object {
        /** On both widgets that have the button. */
        fun show(context: Context, word: String) {
            val prefs = data(context)
            val manager = AppWidgetManager.getInstance(context)
            val button = RemoteViews(context.packageName, R.layout.widget_ask)
            button.turn(prefs)
            button.say(prefs, R.id.w_ask_text, word)
            button.setOnClickPendingIntent(R.id.w_root, ask(context))
            manager.updateAppWidget(ComponentName(context, AskWidget::class.java), button)
            BarWidget.show(context, word)
        }
    }
}

class BarWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) =
        show(context, "w_ask")

    companion object {
        fun show(context: Context, word: String) {
            val prefs = data(context)
            val bar = RemoteViews(context.packageName, R.layout.widget_bar)
            bar.turn(prefs)
            // Less room here than on the button of its own.
            bar.say(prefs, R.id.w_ask_text, if (word == "w_ask") "w_ask_short" else word)
            bar.say(prefs, R.id.w_way_text, "w_way")
            bar.say(prefs, R.id.w_meet_text, "w_meet")
            bar.say(prefs, R.id.w_sos_text, "w_sos_word")
            bar.setOnClickPendingIntent(R.id.w_ask, ask(context))
            bar.setOnClickPendingIntent(R.id.w_way, open(context, "way"))
            bar.setOnClickPendingIntent(R.id.w_meet, open(context, "meet"))
            bar.setOnClickPendingIntent(R.id.w_sos, open(context, "sos"))
            AppWidgetManager.getInstance(context)
                .updateAppWidget(ComponentName(context, BarWidget::class.java), bar)
        }
    }
}

/**
 * Opens the button in the app, where it is held for three seconds. A pocket
 * that touches the home screen must not call the whole family for help.
 */
class SosWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val button = RemoteViews(context.packageName, R.layout.widget_sos)
        button.setOnClickPendingIntent(R.id.w_root, open(context, "sos"))
        manager.updateAppWidget(ids, button)
    }
}

/** Asks "Where are you?" without opening the app. */
class AskReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val prefs = data(context)
        val key = prefs.getString("w_key", null)
        val url = prefs.getString("w_url", null)
        val api = prefs.getString("w_api", null)
        if (key == null || url == null || api == null) {
            // Not in a family yet, or the alerts while closed are off.
            open(context, "map").send()
            return
        }
        val pending = goAsync()
        AskWidget.show(context, "w_asking")
        Thread {
            try {
                AskWidget.show(context, if (post(url, api, key)) "w_asked" else "w_failed")
                Thread.sleep(3500)
            } finally {
                AskWidget.show(context, "w_ask")
                pending.finish()
            }
        }.start()
    }

    private fun post(url: String, api: String, key: String): Boolean = try {
        val line = URL("$url/rest/v1/rpc/device_ask").openConnection() as HttpURLConnection
        line.requestMethod = "POST"
        line.connectTimeout = 4000
        line.readTimeout = 4000
        line.doOutput = true
        line.setRequestProperty("apikey", api)
        line.setRequestProperty("Content-Type", "application/json")
        line.outputStream.use {
            it.write(JSONObject().put("device_key", key).toString().toByteArray())
        }
        val ok = line.responseCode == 200 &&
            line.inputStream.bufferedReader().readText().contains("asked")
        line.disconnect()
        ok
    } catch (e: java.io.IOException) {
        false
    }
}
