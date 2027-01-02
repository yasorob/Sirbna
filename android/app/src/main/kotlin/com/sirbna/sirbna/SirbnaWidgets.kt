package com.sirbna.sirbna

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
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
private fun isRtl(context: Context, prefs: SharedPreferences): Boolean =
    if (prefs.contains("w_rtl")) {
        prefs.getBoolean("w_rtl", true)
    } else {
        context.resources.configuration.layoutDirection == View.LAYOUT_DIRECTION_RTL
    }

private fun RemoteViews.turn(rtl: Boolean) = setInt(
    R.id.w_root, "setLayoutDirection",
    if (rtl) View.LAYOUT_DIRECTION_RTL else View.LAYOUT_DIRECTION_LTR,
)

/** Every widget is drawn for the room it has, and again when that changes. */
abstract class SirbnaWidget(private val wide: Int, private val high: Int) : AppWidgetProvider() {
    /** The widget for a place of this many dp. */
    abstract fun views(
        context: Context, prefs: SharedPreferences, rtl: Boolean, w: Float, h: Float,
    ): RemoteViews

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) draw(context, manager, id)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context, manager: AppWidgetManager, id: Int, options: Bundle,
    ) = draw(context, manager, id)

    private fun draw(context: Context, manager: AppWidgetManager, id: Int) {
        val prefs = data(context)
        val options = manager.getAppWidgetOptions(id)
        // On an upright phone. Some home screens don't tell.
        val w = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0)
        val h = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0)
        val views = views(
            context, prefs, isRtl(context, prefs),
            (if (w > 0) w else wide).toFloat(), (if (h > 0) h else high).toFloat(),
        )
        manager.updateAppWidget(id, views)
    }

    fun drawAll(context: Context) {
        val manager = AppWidgetManager.getInstance(context)
        val ids = manager.getAppWidgetIds(ComponentName(context, javaClass))
        for (id in ids) draw(context, manager, id)
    }
}

private fun word(context: Context, prefs: SharedPreferences, key: String, other: Int): String =
    prefs.getString(key, null) ?: context.getString(other)

private fun faceOf(
    context: Context, prefs: SharedPreferences, person: JSONObject, size: Float,
    calls: Boolean = false, rtl: Boolean = true,
) = face(
    context,
    prefs.getString("w_photo_" + person.optString("id"), null),
    person.optString("letters"),
    person.optLong("color", 0xFF0A8F86L).toInt(),
    size, calls, rtl,
)

class FamilyWidget : SirbnaWidget(250, 160) {
    override fun views(
        context: Context, prefs: SharedPreferences, rtl: Boolean, w: Float, h: Float,
    ): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_family)
        views.turn(rtl)
        views.setOnClickPendingIntent(R.id.w_root, open(context, "map"))
        // The others first: where I am I know.
        val people = list(prefs, "w_people").sortedBy { it.optBoolean("me") }
        views.removeAllViews(R.id.w_rows)
        views.setViewVisibility(R.id.w_empty, if (people.isEmpty()) View.VISIBLE else View.GONE)
        if (people.isEmpty()) {
            views.setViewVisibility(R.id.w_head, View.GONE)
            views.middle(
                context, R.id.w_empty, word(context, prefs, "w_open", R.string.w_open), 16f,
                w - 24, rtl,
            )
            return views
        }
        val step = 48 * lettering(context)
        val rows = room(h, step, people.size)
        val shown = minOf(rows.second, people.size)
        views.setViewVisibility(R.id.w_head, if (rows.first) View.VISIBLE else View.GONE)
        if (rows.first) {
            views.words(
                context, R.id.w_title, R.id.w_title_color,
                word(context, prefs, "w_title", R.string.w_family), 15f, 700, w - 72, rtl,
                R.color.w_accent,
            )
            views.words(
                context, R.id.w_more, R.id.w_more_color,
                if (people.size > shown) "+${people.size - shown}" else "", 14f, 600, 40f, false,
                R.color.w_muted,
            )
        }
        // So low that only one would show: side by side there is room for more.
        val across = ((w - 28) / (100 * lettering(context))).toInt()
        if (shown == 1 && people.size > 1 && across > 1) {
            val strip = RemoteViews(context.packageName, R.layout.widget_strip)
            strip.removeAllViews(R.id.w_strip)
            val some = people.take(across)
            for (person in some) {
                strip.addView(
                    R.id.w_strip,
                    row(context, prefs, person, rtl, (w - 28) / some.size, R.layout.widget_cell),
                )
            }
            views.addView(R.id.w_rows, strip)
            return views
        }
        for (person in people.take(shown)) {
            views.addView(R.id.w_rows, row(context, prefs, person, rtl, w - 28))
        }
        return views
    }

    private fun row(
        context: Context, prefs: SharedPreferences, person: JSONObject, rtl: Boolean, w: Float,
        layout: Int = R.layout.widget_row,
    ): RemoteViews {
        val row = RemoteViews(context.packageName, layout)
        val battery = person.optInt("battery", -1)
        val isLow = battery in 0..15
        // In a narrow place only a battery that is nearly empty is worth it.
        val isNarrow = w < 190 * lettering(context)
        val left = if (battery < 0 || (isNarrow && !isLow) || w < 120 * lettering(context)) "" else "$battery%"
        val side = if (isNarrow) 36f else 44f
        val text = w - side - 10 - 8 - if (left.isEmpty()) 0f else 44 * lettering(context)
        // The time goes first when there is no room for all of it.
        val where = person.optString("line").let {
            if (fits(context, it, 14f, text)) it else it.substringBefore(" · ")
        }
        row.words(
            context, R.id.w_name, R.id.w_name_color, person.optString("name"), 16f, 600, text, rtl,
            R.color.w_ink,
        )
        row.words(
            context, R.id.w_line, R.id.w_line_color, where, 14f, 400, text, rtl,
            R.color.w_muted,
        )
        row.words(
            context, R.id.w_battery, R.id.w_battery_color, if (isLow) "" else left, 14f, 600, 52f,
            false, R.color.w_muted,
        )
        row.words(
            context, R.id.w_low, R.id.w_low_color, if (isLow) left else "", 14f, 600, 52f, false,
            R.color.w_low,
        )
        row.setImageViewBitmap(R.id.w_face, faceOf(context, prefs, person, side))
        row.setOnClickPendingIntent(
            R.id.w_row, open(context, "member?id=" + Uri.encode(person.optString("id"))),
        )
        return row
    }
}

/** Whether the title has room too, and for how many lines there is. */
private fun room(h: Float, step: Float, wanted: Int): Pair<Boolean, Int> {
    val bare = ((h - 16) / step).toInt().coerceIn(1, 8)
    val titled = ((h - 46) / step).toInt().coerceIn(0, 8)
    // A line more says more than the title does.
    return if (titled >= wanted || titled >= 3) true to titled else false to bare
}

class AskWidget : SirbnaWidget(150, 70) {
    override fun views(
        context: Context, prefs: SharedPreferences, rtl: Boolean, w: Float, h: Float,
    ): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_ask)
        views.button(
            context, R.id.w_ask_text, R.drawable.w_ic_ask,
            word(context, prefs, word, R.string.w_ask), w - 20, h - 16, rtl,
            big = true, sideBySide = true,
        )
        views.setOnClickPendingIntent(R.id.w_root, ask(context))
        return views
    }

    companion object {
        /** What the button says now: the question, or how it went. */
        @Volatile
        var word = "w_ask"

        /** On both widgets that have the button. */
        fun show(context: Context, now: String) {
            word = now
            AskWidget().drawAll(context)
            BarWidget().drawAll(context)
        }
    }
}

class BarWidget : SirbnaWidget(250, 70) {
    override fun views(
        context: Context, prefs: SharedPreferences, rtl: Boolean, w: Float, h: Float,
    ): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_bar)
        views.turn(rtl)
        val wide = (w - 12) / 4 - 10
        val high = h - 20
        // Less room here than on the button of its own.
        val now = AskWidget.word.let { if (it == "w_ask") "w_ask_short" else it }
        val words = listOf(
            word(context, prefs, now, R.string.w_ask_short),
            word(context, prefs, "w_way", R.string.w_way),
            word(context, prefs, "w_meet", R.string.w_meet),
            word(context, prefs, "w_sos_word", R.string.w_sos_word),
        )
        fun one(view: Int, icon: Int, key: String, other: Int) = views.button(
            context, view, icon, word(context, prefs, key, other), wide, high, rtl, beside = words,
        )
        one(R.id.w_ask_text, R.drawable.w_ic_ask, now, R.string.w_ask_short)
        one(R.id.w_way_text, R.drawable.w_ic_way, "w_way", R.string.w_way)
        one(R.id.w_meet_text, R.drawable.w_ic_meet, "w_meet", R.string.w_meet)
        one(R.id.w_sos_text, R.drawable.w_ic_help, "w_sos_word", R.string.w_sos_word)
        views.setOnClickPendingIntent(R.id.w_ask, ask(context))
        views.setOnClickPendingIntent(R.id.w_way, open(context, "way"))
        views.setOnClickPendingIntent(R.id.w_meet, open(context, "meet"))
        views.setOnClickPendingIntent(R.id.w_sos, open(context, "sos"))
        return views
    }
}

/**
 * Opens the button in the app, where it is held for three seconds. A pocket
 * that touches the home screen must not call the whole family for help.
 */
class SosWidget : SirbnaWidget(70, 70) {
    override fun views(
        context: Context, prefs: SharedPreferences, rtl: Boolean, w: Float, h: Float,
    ): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_sos)
        views.button(
            context, R.id.w_sos_text, R.drawable.w_ic_help,
            word(context, prefs, "w_sos_word", R.string.w_sos_word), w - 16, h - 16, rtl,
            big = true,
        )
        views.setOnClickPendingIntent(R.id.w_root, open(context, "sos"))
        return views
    }
}

/** Asks "Where are you?" without opening the app. */
class AskReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val prefs = data(context)
        if (!prefs.contains("w_key")) {
            // Not in a family yet, or the alerts while closed are off.
            open(context, "map").send()
            return
        }
        val pending = goAsync()
        AskWidget.show(context, "w_asking")
        Thread {
            try {
                AskWidget.show(context, if (post(prefs, "device_ask")) "w_asked" else "w_failed")
                Thread.sleep(3500)
            } finally {
                AskWidget.show(context, "w_ask")
                pending.finish()
            }
        }.start()
    }
}

/** Runs one of the server's functions with this phone's own key. */
private fun post(prefs: SharedPreferences, name: String, extra: JSONObject = JSONObject()): Boolean {
    val key = prefs.getString("w_key", null) ?: return false
    val url = prefs.getString("w_url", null) ?: return false
    val api = prefs.getString("w_api", null) ?: return false
    return try {
        val line = URL("$url/rest/v1/rpc/$name").openConnection() as HttpURLConnection
        line.requestMethod = "POST"
        line.connectTimeout = 4000
        line.readTimeout = 4000
        line.doOutput = true
        line.setRequestProperty("apikey", api)
        line.setRequestProperty("Content-Type", "application/json")
        line.outputStream.use { it.write(extra.put("device_key", key).toString().toByteArray()) }
        // The answer is null for a key that is no longer good.
        val ok = line.responseCode == 200 &&
            line.inputStream.bufferedReader().readText().contains("\"")
        line.disconnect()
        ok
    } catch (e: java.io.IOException) {
        false
    }
}

/** A ready answer with one tap: all good, at home, or I arrived. */
class FineWidget : SirbnaWidget(250, 80) {
    override fun views(
        context: Context, prefs: SharedPreferences, rtl: Boolean, w: Float, h: Float,
    ): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_fine)
        views.turn(rtl)
        // How it went takes the place of the buttons, so it is seen at any size.
        val isAsking = word == "w_fine"
        views.setViewVisibility(R.id.w_rows, if (isAsking) View.VISIBLE else View.GONE)
        views.setViewVisibility(R.id.w_status, if (isAsking) View.GONE else View.VISIBLE)
        val titled = isAsking && h >= 104
        views.setViewVisibility(R.id.w_title, if (titled) View.VISIBLE else View.GONE)
        if (titled) {
            views.middle(
                context, R.id.w_title, word(context, prefs, "w_fine", R.string.w_fine), 15f,
                w - 32, rtl,
            )
        }
        if (!isAsking) {
            views.middle(
                context, R.id.w_status, word(context, prefs, word, R.string.w_fine), 18f, w - 32,
                rtl,
            )
            return views
        }
        val words = listOf(
            word(context, prefs, "w_say_fine", R.string.w_say_fine),
            word(context, prefs, "w_say_home", R.string.w_say_home),
            word(context, prefs, "w_say_arrived", R.string.w_say_arrived),
        )
        for ((ids, icon, key) in listOf(
            Triple(R.id.w_say1 to R.id.w_say1_text, R.drawable.w_ic_fine, "fine" to R.string.w_say_fine),
            Triple(R.id.w_say2 to R.id.w_say2_text, R.drawable.w_ic_home, "home" to R.string.w_say_home),
            Triple(
                R.id.w_say3 to R.id.w_say3_text, R.drawable.w_ic_arrived,
                "arrived" to R.string.w_say_arrived,
            ),
        )) {
            views.button(
                context, ids.second, icon, word(context, prefs, "w_say_${key.first}", key.second),
                (w - 12) / 3 - 14, h - 20 - (if (titled) 30 else 0), rtl, beside = words,
            )
            views.setOnClickPendingIntent(
                ids.first,
                PendingIntent.getBroadcast(
                    context, 0,
                    Intent(context, SayReceiver::class.java)
                        .setData(Uri.parse("sirbna://say/${key.first}")),
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                ),
            )
        }
        return views
    }

    companion object {
        @Volatile
        var word = "w_fine"

        fun show(context: Context, now: String) {
            word = now
            FineWidget().drawAll(context)
        }
    }
}

class SayReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val word = intent.data?.lastPathSegment ?: return
        val prefs = data(context)
        if (!prefs.contains("w_key")) {
            open(context, "map").send()
            return
        }
        val pending = goAsync()
        FineWidget.show(context, "w_saying")
        Thread {
            try {
                val said = post(prefs, "device_say", JSONObject().put("word", "#$word"))
                if (said) addLine(context, prefs, word)
                FineWidget.show(context, if (said) "w_said" else "w_failed")
                Thread.sleep(3500)
            } finally {
                FineWidget.show(context, "w_fine")
                pending.finish()
            }
        }.start()
    }
}

/** Shows what was just said on the chat widget, before the server tells. */
private fun addLine(context: Context, prefs: SharedPreferences, word: String) {
    val lines = JSONArray()
    for (line in list(prefs, "w_lines").takeLast(3)) lines.put(line)
    lines.put(
        JSONObject()
            .put("name", prefs.getString("w_me", ""))
            .put("text", prefs.getString("w_say_$word", ""))
            .put(
                "time",
                java.text.SimpleDateFormat("HH:mm", java.util.Locale.US).format(java.util.Date()),
            ),
    )
    prefs.edit().putString("w_lines", lines.toString()).apply()
    ChatWidget().drawAll(context)
}

/** The faces of the family. Tapping one calls them. */
class CallWidget : SirbnaWidget(250, 80) {
    override fun views(
        context: Context, prefs: SharedPreferences, rtl: Boolean, w: Float, h: Float,
    ): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_call)
        views.turn(rtl)
        views.setOnClickPendingIntent(R.id.w_root, open(context, "map"))
        views.removeAllViews(R.id.w_rows)
        val people = list(prefs, "w_people").filter { !it.optBoolean("me") }
        views.setViewVisibility(R.id.w_empty, if (people.isEmpty()) View.VISIBLE else View.GONE)
        if (people.isEmpty()) {
            views.middle(
                context, R.id.w_empty, word(context, prefs, "w_open", R.string.w_open), 16f,
                w - 24, rtl,
            )
            return views
        }
        // So low that the name has no room under the face: then beside it.
        val isLow = h - 16 - 24 * lettering(context) < 34
        val least = if (isLow) 92 * lettering(context) else 68f
        val shown = people.take(((w - 16) / least).toInt().coerceIn(1, 6))
        val each = (w - 16) / shown.size
        // The name keeps its line, and the face gets the rest.
        val name = 24 * lettering(context)
        val size = minOf(h - 16 - name, each - 12, 72f)
            .let { if (isLow) minOf(h - 16, 40f) else it }
        val spare = ((h - size - (if (isLow) 0f else name)) / 2).coerceAtLeast(6f)
        val edge = (spare * context.resources.displayMetrics.density).toInt()
        val side = (8 * context.resources.displayMetrics.density).toInt()
        views.setViewPadding(R.id.w_rows, side, edge, side, edge)
        for (person in shown) {
            val one = RemoteViews(
                context.packageName,
                if (isLow) R.layout.widget_person_low else R.layout.widget_person,
            )
            one.words(
                context, R.id.w_name, R.id.w_name_color, person.optString("name"), 14f, 600,
                if (isLow) each - size - 14 else each - 8, rtl, R.color.w_ink,
            )
            one.setImageViewBitmap(
                R.id.w_face, faceOf(context, prefs, person, size, calls = true, rtl = rtl),
            )
            one.setOnClickPendingIntent(
                R.id.w_row, open(context, "call?id=" + Uri.encode(person.optString("id"))),
            )
            views.addView(R.id.w_rows, one)
        }
        return views
    }
}

/** The last lines of the family chat. */
class ChatWidget : SirbnaWidget(250, 160) {
    override fun views(
        context: Context, prefs: SharedPreferences, rtl: Boolean, w: Float, h: Float,
    ): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_family)
        views.turn(rtl)
        views.setOnClickPendingIntent(R.id.w_root, open(context, "chat"))
        val lines = list(prefs, "w_lines").takeLast(4)
        val (titled, most) = room(h, 46 * lettering(context), maxOf(1, lines.size))
        views.setViewVisibility(R.id.w_head, if (titled) View.VISIBLE else View.GONE)
        if (titled) {
            views.words(
                context, R.id.w_title, R.id.w_title_color,
                word(context, prefs, "w_chat", R.string.w_chat), 15f, 700, w - 40, rtl,
                R.color.w_accent,
            )
        }
        views.setViewVisibility(R.id.w_more, View.GONE)
        views.removeAllViews(R.id.w_rows)
        val text = w - 28 - 8 - 44 * lettering(context)
        for (line in lines.takeLast(most)) {
            val row = RemoteViews(context.packageName, R.layout.widget_line)
            row.words(
                context, R.id.w_name, R.id.w_name_color, line.optString("name"), 13f, 600, text,
                rtl, R.color.w_muted,
            )
            row.words(
                context, R.id.w_line, R.id.w_line_color, line.optString("text"), 15f, 400, text,
                rtl, R.color.w_ink,
            )
            row.words(
                context, R.id.w_battery, R.id.w_battery_color, line.optString("time"), 13f, 400,
                60f, false, R.color.w_muted,
            )
            views.addView(R.id.w_rows, row)
        }
        views.setViewVisibility(R.id.w_empty, if (lines.isEmpty()) View.VISIBLE else View.GONE)
        if (lines.isEmpty()) {
            views.middle(
                context, R.id.w_empty,
                word(context, prefs, if (prefs.contains("w_key")) "w_no_lines" else "w_open", R.string.w_open),
                16f, w - 24, rtl,
            )
        }
        return views
    }
}

private fun list(prefs: SharedPreferences, key: String): List<JSONObject> = try {
    val all = JSONArray(prefs.getString(key, "[]"))
    (0 until all.length()).map { all.getJSONObject(it) }
} catch (e: org.json.JSONException) {
    emptyList()
}
