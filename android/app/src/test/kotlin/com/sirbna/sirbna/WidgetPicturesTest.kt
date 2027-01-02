package com.sirbna.sirbna

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Rect
import android.graphics.drawable.BitmapDrawable
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.ImageView
import androidx.test.core.app.ApplicationProvider
import es.antonborri.home_widget.HomeWidgetPlugin
import java.io.File
import org.json.JSONArray
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Draws every widget at several sizes, and checks that no word is cut off. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], application = android.app.Application::class)
class WidgetPicturesTest {
    private val out = File(System.getProperty("user.dir"), "../../test/screens/widgets")
    private val wrong = mutableListOf<String>()

    /** All the pictures are drawn first, and then it is said what is wrong. */
    private fun expect(what: String, isSo: Boolean) {
        if (!isSo) wrong += what
    }

    @After
    fun tell() = assertTrue(wrong.joinToString("\n"), wrong.isEmpty())

    private val ar = listOf("أمي", "سارة", "أبوي", "عبدالرحمن", "أنا")
    private val en = listOf("Mom", "Sara", "Dad", "Abdulrahman", "Me")

    private fun fill(context: Context, english: Boolean, people: Int = 5) {
        val names = if (english) en else ar
        val lines = if (english) {
            listOf("Home · 14:05", "School · 14:02", "On the way to Home · 14:04", "Last seen 13:40", "Home · 14:05")
        } else {
            listOf("البيت · 14:05", "المدرسة · 14:02", "بالطريق إلى البيت · 14:04", "آخر ظهور 13:40", "البيت · 14:05")
        }
        val colors = listOf(0xFF0A8F86, 0xFF7A3E8E, 0xFF12304A, 0xFFB5446E, 0xFF2F5FB3)
        val batteries = listOf(76, 14, 52, 100, 88)
        val all = JSONArray()
        for (i in 5 - people until 5) {
            all.put(
                JSONObject().put("id", "$i").put("name", names[i]).put("letters", names[i].take(2))
                    .put("line", lines[i]).put("color", colors[i]).put("battery", batteries[i])
                    .put("me", i == 4),
            )
        }
        val chat = JSONArray()
        for ((name, text, time) in if (english) {
            listOf(
                Triple("Mom", "Dinner is ready", "14:01"), Triple("Me", "On my way 🚗", "14:02"),
                Triple("Dad", "Bring bread and some milk on your way back please", "14:03"),
                Triple("Sara", "All good", "14:04"),
            )
        } else {
            listOf(
                Triple("أمي", "العشاء جاهز", "14:01"), Triple("أنا", "بالطريق 🚗", "14:02"),
                Triple("أبوي", "جيبوا معكم خبز وحليب من البقالة اللي جنب البيت", "14:03"),
                Triple("سارة", "كل شي تمام", "14:04"),
            )
        }) chat.put(JSONObject().put("name", name).put("text", text).put("time", time))
        HomeWidgetPlugin.getData(context).edit().clear()
            .putBoolean("w_rtl", !english)
            .putString("w_key", "k")
            .putString("w_title", if (english) "The Khalids" else "عائلة أبو خالد")
            .putString("w_people", all.toString())
            .putString("w_lines", chat.toString())
            .commit()
    }

    private fun draw(context: Context, widget: SirbnaWidget, w: Int, h: Int, name: String, rtl: Boolean) {
        val density = context.resources.displayMetrics.density
        val prefs = HomeWidgetPlugin.getData(context)
        val parent = FrameLayout(context)
        val view = widget.views(context, prefs, rtl, w.toFloat(), h.toFloat()).apply(context, parent)
        parent.addView(view, FrameLayout.LayoutParams(-1, -1))
        val wide = (w * density).toInt()
        val high = (h * density).toInt()
        parent.measure(
            View.MeasureSpec.makeMeasureSpec(wide, View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(high, View.MeasureSpec.EXACTLY),
        )
        parent.layout(0, 0, wide, high)
        val picture = Bitmap.createBitmap(wide, high, Bitmap.Config.ARGB_8888)
        parent.draw(Canvas(picture))
        out.mkdirs()
        File(out, "$name.png").outputStream().use { picture.compress(Bitmap.CompressFormat.PNG, 100, it) }
        check(parent, parent, name, wide, high)
        if (widget is FamilyWidget) expect("$name runs the wrong way", view.layoutDirection == if (rtl) 1 else 0)
    }

    private fun check(root: ViewGroup, view: View, name: String, wide: Int, high: Int) {
        if (view.visibility != View.VISIBLE) return
        if (view is ImageView && view.drawable != null) {
            val box = Rect(0, 0, view.width, view.height)
            root.offsetDescendantRectToMyCoords(view, box)
            val what = "$name: ${view.contentDescription} $box"
            expect("$what has no room", box.width() > 0 && box.height() > 0)
            expect("$what is cut off", box.left >= 0 && box.top >= 0 && box.right <= wide && box.bottom <= high)
            val words = (view.drawable as? BitmapDrawable)?.bitmap
            if (words != null && view.contentDescription != null) {
                val last = (0 until words.width).all { words.getPixel(it, words.height - 1) ushr 24 == 0 }
                expect("$what loses its dots", last)
            }
            // Drawn in full, and not much smaller than meant.
            val scale = minOf(
                box.width().toFloat() / view.drawable.intrinsicWidth,
                box.height().toFloat() / view.drawable.intrinsicHeight,
            )
            expect("$what is only $scale of its size", scale > 0.9f)
        }
        if (view is ViewGroup) for (i in 0 until view.childCount) check(root, view.getChildAt(i), name, wide, high)
    }

    private fun widgets() = listOf(
        Triple("family", FamilyWidget(), listOf(320 to 180, 320 to 76, 260 to 300, 180 to 130)),
        Triple("fine", FineWidget(), listOf(320 to 84, 320 to 56, 250 to 70, 180 to 130)),
        Triple("call", CallWidget(), listOf(320 to 84, 320 to 60, 250 to 120, 160 to 76)),
        Triple("chat", ChatWidget(), listOf(320 to 180, 320 to 76, 260 to 240, 180 to 130)),
        Triple("ask", AskWidget(), listOf(150 to 84, 120 to 50, 76 to 84, 320 to 60)),
        Triple("sos", SosWidget(), listOf(70 to 84, 58 to 56, 150 to 60, 150 to 150)),
        Triple("bar", BarWidget(), listOf(320 to 84, 320 to 56, 250 to 64, 320 to 150)),
    )

    private fun all(look: String, english: Boolean, people: Int = 5) {
        val context = ApplicationProvider.getApplicationContext<Context>()
        fill(context, english, people)
        for ((name, widget, sizes) in widgets()) {
            for ((i, size) in sizes.withIndex()) {
                draw(context, widget, size.first, size.second, "$look-$name-$i", !english)
            }
        }
    }

    @Test
    @Config(qualifiers = "ar-w400dp-h800dp-xxhdpi")
    fun arabic() = all("ar", english = false)

    @Test
    @Config(qualifiers = "ar-w400dp-h800dp-night-xxhdpi")
    fun arabicByNight() = all("night", english = false, people = 3)

    @Test
    @Config(qualifiers = "en-w400dp-h800dp-xxhdpi")
    fun english() = all("en", english = true)

    @Test
    @Config(qualifiers = "ar-w400dp-h800dp-xxhdpi")
    fun largeLetters() {
        RuntimeEnvironment.setFontScale(1.5f)
        all("large", english = false)
    }

    @Test
    @Config(qualifiers = "ar-w400dp-h800dp-xxhdpi")
    fun howItWent() {
        val context = ApplicationProvider.getApplicationContext<Context>()
        fill(context, false)
        HomeWidgetPlugin.getData(context).edit().putString("w_asked", "سألناهم")
            .putString("w_said", "وصلتهم").commit()
        AskWidget.word = "w_asked"
        FineWidget.word = "w_said"
        try {
            draw(context, AskWidget(), 150, 84, "went-ask", true)
            draw(context, BarWidget(), 320, 84, "went-bar", true)
            draw(context, FineWidget(), 320, 84, "went-fine", true)
        } finally {
            AskWidget.word = "w_ask"
            FineWidget.word = "w_fine"
        }
    }

    /** What the phone shows in its list of widgets. Copied to res by hand. */
    @Test
    @Config(qualifiers = "ar-w400dp-h800dp-xhdpi")
    fun previews() = preview("ar")

    @Test
    @Config(qualifiers = "en-w400dp-h800dp-xhdpi")
    fun previewsInEnglish() = preview("en")

    private fun preview(language: String) {
        val context = ApplicationProvider.getApplicationContext<Context>()
        fill(context, language == "en")
        for ((name, size) in mapOf(
            "family" to (320 to 200), "fine" to (320 to 84), "call" to (320 to 96),
            "chat" to (320 to 200), "ask" to (160 to 84), "sos" to (84 to 84), "bar" to (320 to 84),
        )) {
            val widget = widgets().first { it.first == name }.second
            draw(context, widget, size.first, size.second, "preview-$language-w_preview_$name", language != "en")
        }
    }
}
