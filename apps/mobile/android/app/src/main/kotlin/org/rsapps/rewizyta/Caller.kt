package org.rsapps.rewizyta

/**
 * What the card shows. Sample data for now; #189 and #127 fill it from the database. The texts are
 * ready to show. A field the client does not have is null and its line is left out.
 */
data class Caller(
    val name: String,
    val status: String,
    val tag: DueTag,
    val equipment: String?,
    /** The label and the date, such as `clientFormLastVisit` and `18.12.2025`. */
    val lastVisit: Pair<String, String>?,
    val address: String?,
)

/** The colours of the status tag (docs/DESIGN_BRIEF.md, "Status"). */
enum class DueTag(val background: Int, val text: Int) {
    OVERDUE(R.color.card_overdue_background, R.color.card_overdue_text),
    SOON(R.color.card_soon_background, R.color.card_soon_text),
    LATER(R.color.card_later_background, R.color.card_later_text),
}
