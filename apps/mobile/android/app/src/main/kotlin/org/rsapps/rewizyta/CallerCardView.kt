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

/** What the card shows; #189 and #127 fill it from the database. */
class Caller(
    val name: String,
    val status: String,
    val equipment: String,
    val lastVisitLabel: String,
    val lastVisit: String,
    val address: String,
)

/** Invented, like supabase/seed.sql. The texts are the app's `dueOverdue` and `clientFormLastVisit`. */
val SampleCaller = Caller(
    name = "Małgorzata Lewandowska",
    status = "po terminie 12 dni",
    equipment = "Kocioł kondensacyjny, komin spalinowy",
    lastVisitLabel = "Ostatnia wizyta",
    lastVisit = "18.12.2025",
    address = "ul. Leśna 21, Zabierzów",
)

private const val MAX_FONT_SCALE = 1.4f

fun callerCardView(appContext: Context, caller: Caller, onClose: () -> Unit): View {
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

    val header = LinearLayout(context).apply {
        gravity = Gravity.CENTER_VERTICAL
        addView(
            text(
                context.applicationInfo.loadLabel(context.packageManager).toString(),
                13f,
                "IBMPlexSans-SemiBold",
                R.color.card_muted,
            ),
            LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f),
        )
        addView(
            text("×", 26f, "IBMPlexSans-Regular", R.color.card_text).apply {
                gravity = Gravity.CENTER
                includeFontPadding = false
                contentDescription = context.getString(android.R.string.cancel)
                isClickable = true
                setOnClickListener { onClose() }
            },
            LinearLayout.LayoutParams(dp(48f), dp(48f)),
        )
    }

    val details = LinearLayout(context).apply {
        orientation = LinearLayout.VERTICAL
        setPadding(0, 0, dp(16f), dp(16f))
        addView(text(caller.name, 22f, "IBMPlexSans-Bold", R.color.card_text, 2))
        addView(
            text(caller.status, 13f, "IBMPlexSans-SemiBold", R.color.card_overdue_text).apply {
                background = shape(R.color.card_overdue_background, 5f)
                setPadding(dp(8f), dp(3f), dp(8f), dp(3f))
            },
            spaced(8f, WRAP_CONTENT),
        )
        addView(
            text(caller.equipment, 16f, "IBMPlexSans-SemiBold", R.color.card_text, if (large) 1 else 2),
            spaced(10f),
        )
        addView(
            View(context).apply { setBackgroundColor(colour(R.color.card_line)) },
            LinearLayout.LayoutParams(MATCH_PARENT, dp(1f)).apply { topMargin = dp(10f) },
        )
        addView(
            LinearLayout(context).apply {
                isBaselineAligned = true
                addView(text("${caller.lastVisitLabel} ", 14f, "IBMPlexSans-Regular", R.color.card_muted))
                addView(text(caller.lastVisit, 14f, "IBMPlexMono-Medium", R.color.card_text))
            },
            spaced(10f),
        )
        addView(
            text(caller.address, 15f, "IBMPlexSans-Regular", R.color.card_text2, if (large) 1 else 2),
            spaced(4f),
        )
    }

    // About a third of the screen at most; what does not fit scrolls.
    val scroll = object : ScrollView(context) {
        override fun onMeasure(widthSpec: Int, heightSpec: Int) {
            val limit = (metrics.heightPixels * 0.3).toInt()
            super.onMeasure(widthSpec, MeasureSpec.makeMeasureSpec(limit, MeasureSpec.AT_MOST))
        }
    }
    scroll.addView(details)

    return LinearLayout(context).apply {
        orientation = LinearLayout.VERTICAL
        setPadding(dp(16f), dp(4f), 0, 0)
        background = shape(R.color.card_background, 14f).apply {
            setStroke(dp(1.5f), colour(R.color.card_border))
        }
        addView(header)
        addView(scroll)
    }
}
