package org.rsapps.rewizyta

/**
 * Where the card sits: its top as a share of the usable screen height, so that turning the phone
 * or another font size cannot push it off.
 */
object CardPlace {
    /** Below the call banner and the caller's number, above the controls that answer. */
    const val DEFAULT_SHARE = 0.23f

    /** The top in pixels, with the whole card on the screen. */
    fun top(share: Float, screenHeight: Int, cardHeight: Int): Int =
        clamp((share * screenHeight).toInt(), screenHeight, cardHeight)

    fun clamp(top: Int, screenHeight: Int, cardHeight: Int): Int =
        top.coerceIn(0, maxOf(0, screenHeight - cardHeight))

    fun share(top: Int, screenHeight: Int): Float = top.toFloat() / screenHeight
}
