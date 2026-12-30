package org.rsapps.rewizyta

import android.app.Activity
import android.os.Bundle
import android.util.TypedValue
import android.view.Gravity
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.WindowManager
import android.widget.ImageButton
import android.widget.LinearLayout
import android.widget.TextView

/** A card at the top of the screen; what is below it stays visible and takes touches. */
class CallerCardActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val padding = dp(16)
        val title = TextView(this).apply {
            text = applicationInfo.loadLabel(packageManager)
            textSize = 20f
        }
        val background = TypedValue()
        theme.resolveAttribute(android.R.attr.selectableItemBackgroundBorderless, background, true)
        val close = ImageButton(this).apply {
            setImageResource(android.R.drawable.ic_menu_close_clear_cancel)
            setColorFilter(title.currentTextColor)
            setBackgroundResource(background.resourceId)
            contentDescription = getString(android.R.string.cancel)
            setOnClickListener { finish() }
        }
        val card = LinearLayout(this).apply {
            gravity = Gravity.CENTER_VERTICAL
            setPadding(padding, padding, padding, padding)
            theme.resolveAttribute(android.R.attr.colorBackground, background, true)
            setBackgroundColor(background.data)
            addView(title, LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f))
            addView(close, dp(48), dp(48))
        }
        setContentView(card)

        // A window only as big as the card, so the phone's answer button still gets its touches.
        window.setLayout(MATCH_PARENT, WRAP_CONTENT)
        window.setGravity(Gravity.TOP)
        window.addFlags(WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL)
        setFinishOnTouchOutside(false)
    }

    // Gone once another screen covers it or the screen goes off; a turned phone recreates it.
    override fun onStop() {
        super.onStop()
        if (!isChangingConfigurations) finish()
    }

    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()
}
