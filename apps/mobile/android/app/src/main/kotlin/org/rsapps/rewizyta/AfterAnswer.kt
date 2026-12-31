package org.rsapps.rewizyta

/**
 * What the card does once the call is answered. The owner tries both before choosing; debug builds
 * switch with a long press on the app's label.
 */
enum class AfterAnswer {
    /** One line with the name and the status; a tap opens and shrinks the card. */
    STRIP,

    /** The whole card stays. */
    FULL,
    ;

    fun other(): AfterAnswer = if (this == STRIP) FULL else STRIP

    companion object {
        val DEFAULT = STRIP

        fun of(name: String?): AfterAnswer = entries.firstOrNull { it.name == name } ?: DEFAULT
    }
}
