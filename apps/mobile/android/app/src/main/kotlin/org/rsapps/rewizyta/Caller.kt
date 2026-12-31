package org.rsapps.rewizyta

/**
 * What the card shows, as texts ready to show. A field the client does not have is null and its
 * line is left out; [status] and [tag] are both there or neither.
 */
data class Caller(
    val name: String,
    val status: String?,
    val tag: DueTag?,
    val equipment: String?,
    /** The label and the date, such as `clientFormLastVisit` and `18.12.2025`. */
    val lastVisit: Pair<String, String>?,
    val address: String?,
    /** The client's id and the text of the button that opens it; only when one client has the number. */
    val client: Pair<String, String>? = null,
)

/** The card in what `callerCard` in Dart answers, or null without a name. */
fun callerFrom(data: Map<*, *>): Caller? {
    fun text(key: String) = data[key] as? String
    val name = text("name") ?: return null
    val status = text("status")
    val tag = DueTag.entries.firstOrNull { it.name.lowercase() == text("tag") }
    val label = text("lastVisitLabel")
    val date = text("lastVisit")
    val id = text("clientId")
    val open = text("openLabel")
    return Caller(
        name = name,
        status = status.takeIf { tag != null },
        tag = tag.takeIf { status != null },
        equipment = text("equipment"),
        lastVisit = if (label != null && date != null) label to date else null,
        address = text("address"),
        client = if (id != null && open != null) id to open else null,
    )
}

/** The colours of the status tag (docs/DESIGN_BRIEF.md, "Status"). */
enum class DueTag(val background: Int, val text: Int) {
    OVERDUE(R.color.card_overdue_background, R.color.card_overdue_text),
    SOON(R.color.card_soon_background, R.color.card_soon_text),
    LATER(R.color.card_later_background, R.color.card_later_text),
}
