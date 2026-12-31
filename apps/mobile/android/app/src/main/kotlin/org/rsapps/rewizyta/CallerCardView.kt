package org.rsapps.rewizyta

import android.content.Context
import android.content.res.Configuration
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.text.TextUtils
import android.view.ContextThemeWrapper
import android.view.Gravity
import android.view.View
import android.view.View.MeasureSpec
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

private const val MAX_FONT_SCALE = 1.4f

/** The card or the strip, with what [DraggableFrame] needs to know about it. */
class CardContent(
    val view: View,
    val close: View,
    val scrolls: (x: Float, y: Float, direction: Int) -> Boolean,
    /** The button that opens the client, when the card has one. */
    val open: View? = null,
)

fun callerCardContent(
    appContext: Context,
    caller: Caller,
    strip: Boolean,
    onClose: () -> Unit,
    onSwitch: (() -> Unit)?,
    /** Null on a locked phone: the card then has no button for the client. */
    onOpen: (() -> Unit)?,
): CardContent {
    // The text grows with the system font up to 1.4 times; past that the card would
    // have to cover the call screen's controls, or hide its own last lines.
    val configuration = Configuration(appContext.resources.configuration)
    configuration.fontScale = minOf(configuration.fontScale, MAX_FONT_SCALE)
    val context = ContextThemeWrapper(
        appContext.createConfigurationContext(configuration),
        android.R.style.Theme_DeviceDefault_DayNight,
    )
    val metrics = context.resources.displayMetrics
    fun dp(value: Float) = (value * metrics.density).toInt()
    fun colour(id: Int) = context.getColor(id)
    // The app's own fonts, as Flutter packs them.
    fun font(name: String) =
        Typeface.createFromAsset(context.assets, "flutter_assets/assets/fonts/$name.ttf")
    fun shape(fill: Int, radius: Float) = GradientDrawable().apply {
        setColor(colour(fill))
        cornerRadius = dp(radius).toFloat()
    }

    // With a large system font, one line each leaves room for the name.
    val large = configuration.fontScale >= 1.3f

    fun text(value: String, size: Float, typeface: String, colourId: Int, lines: Int = 1) =
        TextView(context).apply {
            text = value
            textSize = size
            this.typeface = font(typeface)
            setTextColor(colour(colourId))
            maxLines = lines
            ellipsize = TextUtils.TruncateAt.END
        }

    fun spaced(top: Float, width: Int = MATCH_PARENT) =
        LinearLayout.LayoutParams(width, WRAP_CONTENT).apply { topMargin = dp(top) }

    fun statusTag(): TextView? {
        val status = caller.status ?: return null
        val tag = caller.tag ?: return null
        return text(status, 13f, "IBMPlexSans-SemiBold", tag.text).apply {
            background = shape(tag.background, 5f)
            setPadding(dp(8f), dp(3f), dp(8f), dp(3f))
        }
    }

    val close = text("×", 26f, "IBMPlexSans-Regular", R.color.card_text).apply {
        gravity = Gravity.CENTER
        includeFontPadding = false
        contentDescription = context.getString(android.R.string.cancel)
        isClickable = true
        setOnClickListener { onClose() }
    }

    fun card() = LinearLayout(context).apply {
        orientation = LinearLayout.VERTICAL
        setPadding(dp(16f), dp(4f), 0, 0)
        background = shape(R.color.card_background, 14f).apply {
            setStroke(dp(1.5f), colour(R.color.card_border))
        }
    }

    if (strip) {
        val line = card().apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(16f), dp(4f), 0, dp(4f))
            addView(
                text(caller.name, 17f, "IBMPlexSans-Bold", R.color.card_text),
                LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f),
            )
            statusTag()?.let {
                addView(
                    it,
                    LinearLayout.LayoutParams(WRAP_CONTENT, WRAP_CONTENT).apply { marginStart = dp(8f) },
                )
            }
            addView(close, dp(48f), dp(48f))
        }
        return CardContent(line, close, { _, _, _ -> false })
    }

    val header = LinearLayout(context).apply {
        gravity = Gravity.CENTER_VERTICAL
        addView(
            text(
                context.applicationInfo.loadLabel(context.packageManager).toString(),
                13f,
                "IBMPlexSans-SemiBold",
                R.color.card_muted,
            ).apply {
                gravity = Gravity.CENTER_VERTICAL
                minHeight = dp(48f)
                if (onSwitch != null) {
                    setOnLongClickListener {
                        onSwitch()
                        true
                    }
                }
            },
            LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f),
        )
        addView(close, dp(48f), dp(48f))
    }

    val details = LinearLayout(context).apply {
        orientation = LinearLayout.VERTICAL
        setPadding(0, 0, dp(16f), dp(16f))
        addView(text(caller.name, 22f, "IBMPlexSans-Bold", R.color.card_text, 2))
        statusTag()?.let { addView(it, spaced(8f, WRAP_CONTENT)) }
        caller.equipment?.let {
            addView(
                text(it, 16f, "IBMPlexSans-SemiBold", R.color.card_text, if (large) 1 else 2),
                spaced(10f),
            )
        }
        if (caller.lastVisit != null || caller.address != null) {
            addView(
                View(context).apply { setBackgroundColor(colour(R.color.card_line)) },
                LinearLayout.LayoutParams(MATCH_PARENT, dp(1f)).apply { topMargin = dp(10f) },
            )
        }
        caller.lastVisit?.let { (label, date) ->
            addView(
                LinearLayout(context).apply {
                    isBaselineAligned = true
                    addView(text("$label ", 14f, "IBMPlexSans-Regular", R.color.card_muted))
                    addView(text(date, 14f, "IBMPlexMono-Medium", R.color.card_text))
                },
                spaced(10f),
            )
        }
        caller.address?.let {
            addView(
                text(it, 15f, "IBMPlexSans-Regular", R.color.card_text2, if (large) 1 else 2),
                spaced(4f),
            )
        }
    }

    // About a third of the screen at most; what does not fit scrolls.
    val scroll = object : ScrollView(context) {
        override fun onMeasure(widthSpec: Int, heightSpec: Int) {
            val limit = (metrics.heightPixels * 0.3).toInt()
            super.onMeasure(widthSpec, MeasureSpec.makeMeasureSpec(limit, MeasureSpec.AT_MOST))
        }
    }
    scroll.addView(details)

    // Outside the scroll, so it is there however long the details are.
    val open = caller.client?.let { (_, label) ->
        onOpen?.let {
            text(label, 16f, "IBMPlexSans-SemiBold", R.color.card_text).apply {
                gravity = Gravity.CENTER
                minHeight = dp(48f)
                setPadding(0, 0, dp(16f), 0)
                isClickable = true
                setOnClickListener { onOpen() }
            }
        }
    }

    val whole = card().apply {
        addView(header)
        addView(scroll)
        open?.let { addView(it, MATCH_PARENT, WRAP_CONTENT) }
    }
    // A drag that starts on overflowing text scrolls it; anywhere else it moves the card.
    val scrolls = { x: Float, y: Float, direction: Int ->
        isOn(scroll, x, y) && scroll.canScrollVertically(direction)
    }
    return CardContent(whole, close, scrolls, open)
}
