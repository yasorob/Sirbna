package com.sirbna.sirbna

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.Shader
import android.graphics.Typeface
import android.graphics.drawable.Icon
import android.os.Build
import android.text.Layout
import android.text.StaticLayout
import android.text.TextDirectionHeuristics
import android.text.TextPaint
import android.text.TextUtils
import android.view.View
import android.widget.RemoteViews
import kotlin.math.ceil
import kotlin.math.roundToInt

// What the widgets draw. A home screen can't show words in the app's own font,
// and cuts off what has no room. So words are drawn here, as pictures of just
// the right size: one color, which the layout sets for day and for night.

private val fonts = HashMap<Int, Typeface>()

private fun font(context: Context, weight: Int): Typeface = fonts.getOrPut(weight) {
    try {
        Typeface.createFromAsset(context.assets, "fonts/alexandria_$weight.ttf")
    } catch (e: RuntimeException) {
        if (weight > 400) Typeface.DEFAULT_BOLD else Typeface.DEFAULT
    }
}

private fun dp(context: Context, value: Float): Float =
    value * context.resources.displayMetrics.density

/** Larger letters in the phone's settings count here too, as far as they fit. */
internal fun lettering(context: Context): Float =
    context.resources.configuration.fontScale.coerceIn(1f, 1.3f)

private fun canvasOf(context: Context, width: Int, height: Int): Bitmap = Bitmap.createBitmap(
    context.resources.displayMetrics, maxOf(1, width), maxOf(1, height), Bitmap.Config.ARGB_8888,
)

/** One line of words, smaller or shortened when it is wider than [room]. */
private fun line(
    context: Context, text: String, size: Float, weight: Int, room: Float, rtl: Boolean,
    color: Int = 0xFFFFFFFF.toInt(),
): StaticLayout {
    val paint = TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG)
    paint.typeface = font(context, weight)
    paint.color = color
    paint.textSize = dp(context, size * lettering(context))
    val most = maxOf(1f, dp(context, room))
    val wide = Layout.getDesiredWidth(text, paint)
    if (wide > most) paint.textSize *= maxOf(most / wide, 0.85f)
    val width = minOf(ceil(Layout.getDesiredWidth(text, paint)) + 1, most).toInt()
    return StaticLayout.Builder.obtain(text, 0, text.length, paint, maxOf(1, width))
        .setTextDirection(if (rtl) TextDirectionHeuristics.RTL else TextDirectionHeuristics.LTR)
        .setMaxLines(1)
        .setEllipsize(TextUtils.TruncateAt.END)
        .setEllipsizedWidth(maxOf(1, width))
        .setIncludePad(false)
        .build()
}

private fun picture(context: Context, words: StaticLayout): Bitmap {
    val out = canvasOf(context, words.width, words.height)
    words.draw(Canvas(out))
    return out
}

/** Emoji keep their colors, so they can't be drawn in one. */
private fun isColorful(text: String): Boolean =
    text.codePoints().anyMatch { it >= 0x1F000 || it in 0x2600..0x27BF || it == 0xFE0F }

/**
 * Puts words where the layout has a picture for them, and beside it one for
 * words with colors of their own.
 */
internal fun RemoteViews.words(
    context: Context, view: Int, colorful: Int, text: String, size: Float, weight: Int,
    room: Float, rtl: Boolean, color: Int,
) {
    val own = isColorful(text)
    setViewVisibility(view, if (own || text.isEmpty()) View.GONE else View.VISIBLE)
    setViewVisibility(colorful, if (own && text.isNotEmpty()) View.VISIBLE else View.GONE)
    if (text.isEmpty()) return
    val shown = if (own) colorful else view
    setContentDescription(shown, text)
    if (!own) {
        setImageViewBitmap(shown, picture(context, line(context, text, size, weight, room, rtl)))
        return
    }
    fun drawn(here: Context) =
        picture(context, line(context, text, size, weight, room, rtl, here.getColor(color)))
    if (Build.VERSION.SDK_INT >= 31) {
        setIcon(
            shown, "setImageIcon",
            Icon.createWithBitmap(drawn(at(context, false))),
            Icon.createWithBitmap(drawn(at(context, true))),
        )
    } else {
        setImageViewBitmap(shown, drawn(context))
    }
}

/** The same phone by day or by night. */
private fun at(context: Context, night: Boolean): Context {
    val config = android.content.res.Configuration(context.resources.configuration)
    val mode = if (night) {
        android.content.res.Configuration.UI_MODE_NIGHT_YES
    } else {
        android.content.res.Configuration.UI_MODE_NIGHT_NO
    }
    config.uiMode = mode or
        (config.uiMode and android.content.res.Configuration.UI_MODE_NIGHT_MASK.inv())
    return context.createConfigurationContext(config)
}

/**
 * An icon with its word, as large as there is room for: one over the other, or
 * side by side where it is low, or the word alone where it is very small.
 */
internal fun RemoteViews.button(
    context: Context, view: Int, icon: Int, text: String, wide: Float, high: Float,
    rtl: Boolean, big: Boolean = false, sideBySide: Boolean = false,
) {
    setContentDescription(view, text)
    val weight = if (big) 700 else 600
    val sizes = if (big) {
        listOf(36f to 20f, 30f to 18f, 26f to 16f, 22f to 14f, 18f to 13f)
    } else {
        listOf(32f to 16f, 28f to 15f, 24f to 14f, 20f to 13f, 18f to 12f)
    }
    // How wide and high each way of drawing it would be, in dp.
    val density = context.resources.displayMetrics.density
    fun measured(size: Float): Pair<Float, Float> {
        val one = line(context, text, size, weight, 1000f, rtl)
        return one.width / density to one.height / density
    }
    var pick: Triple<Float, Float, Boolean>? = null
    for (beside in if (sideBySide) listOf(true, false) else listOf(false, true)) {
        for ((mark, size) in sizes) {
            val (w, h) = measured(size)
            val fits = if (beside) {
                mark + 8 + w <= wide && maxOf(mark, h) <= high
            } else {
                w <= wide && mark + 2 + h <= high
            }
            if (fits) {
                pick = Triple(mark, size, beside)
                break
            }
        }
        if (pick != null) break
    }
    val (mark, size, beside) = pick
        // No room for both in full. The word matters most.
        ?: if (high >= 36) Triple(18f, 12f, false) else Triple(0f, 13f, false)
    val words = line(context, text, size, weight, if (beside) wide - mark - 8 else wide, rtl)
    val side = dp(context, mark).roundToInt()
    val gap = if (mark == 0f) 0 else dp(context, if (beside) 8f else 2f).roundToInt()
    val out = canvasOf(
        context,
        if (beside) side + gap + words.width else maxOf(side, words.width),
        if (beside) maxOf(side, words.height) else side + gap + words.height,
    )
    val canvas = Canvas(out)
    if (mark > 0) {
        val left = when {
            !beside -> (out.width - side) / 2
            rtl -> out.width - side
            else -> 0
        }
        val top = if (beside) (out.height - side) / 2 else 0
        context.getDrawable(icon)?.mutate()?.apply {
            setBounds(left, top, left + side, top + side)
            draw(canvas)
        }
    }
    canvas.translate(
        when {
            !beside -> (out.width - words.width) / 2f
            rtl -> 0f
            else -> (side + gap).toFloat()
        },
        if (beside) (out.height - words.height) / 2f else (side + gap).toFloat(),
    )
    words.draw(canvas)
    setImageViewBitmap(view, out)
}

/** Words alone, in the middle of the picture. */
internal fun RemoteViews.middle(
    context: Context, view: Int, text: String, size: Float, room: Float, rtl: Boolean,
) {
    setContentDescription(view, text)
    setImageViewBitmap(view, picture(context, line(context, text, size, 600, room, rtl)))
}

/**
 * The photo in a circle, or the letters on the person's color. [calls] adds a
 * small phone to it.
 */
internal fun face(
    context: Context, path: String?, letters: String, color: Int, size: Float,
    calls: Boolean = false, rtl: Boolean = true,
): Bitmap {
    val side = dp(context, size).roundToInt()
    val out = canvasOf(context, side, side)
    val canvas = Canvas(out)
    val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
    val half = side / 2f
    val photo = path?.let { BitmapFactory.decodeFile(it) }
    if (photo != null) {
        val scale = side.toFloat() / minOf(photo.width, photo.height)
        paint.shader = BitmapShader(photo, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply {
            setLocalMatrix(
                Matrix().apply {
                    setScale(scale, scale)
                    postTranslate((side - photo.width * scale) / 2, (side - photo.height * scale) / 2)
                },
            )
        }
        canvas.drawCircle(half, half, half, paint)
        paint.shader = null
    } else {
        paint.color = color
        canvas.drawCircle(half, half, half, paint)
        paint.color = 0xFFFFFFFF.toInt()
        paint.textSize = side * 0.36f
        paint.typeface = font(context, 700)
        paint.textAlign = Paint.Align.CENTER
        canvas.drawText(letters, half, half - (paint.ascent() + paint.descent()) / 2, paint)
    }
    if (calls) {
        val badge = side * 0.19f
        val x = if (rtl) badge else side - badge
        val y = side - badge
        paint.xfermode = PorterDuffXfermode(PorterDuff.Mode.CLEAR)
        canvas.drawCircle(x, y, badge + dp(context, 2f), paint)
        paint.xfermode = null
        paint.color = 0xFF077A72.toInt()
        canvas.drawCircle(x, y, badge, paint)
        val reach = badge * 0.62f
        context.getDrawable(R.drawable.w_ic_call)?.mutate()?.apply {
            setBounds(
                (x - reach).roundToInt(), (y - reach).roundToInt(),
                (x + reach).roundToInt(), (y + reach).roundToInt(),
            )
            draw(canvas)
        }
    }
    return out
}
