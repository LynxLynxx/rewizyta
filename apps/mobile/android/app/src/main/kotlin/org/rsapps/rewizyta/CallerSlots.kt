package org.rsapps.rewizyta

/**
 * Which call the card belongs to: at most one call is being looked up and at most one has the
 * card. A call moves from the first place to the second when its client is found.
 */
class CallerSlots<T : Any> {
    var lookedUp: T? = null
        private set
    var shown: T? = null
        private set

    /** [call] is looked up now. Returns the call whose lookup it takes over. */
    fun ring(call: T): T? = lookedUp.also { lookedUp = call }

    /**
     * The client of [call] is found, so it takes the card from [shown]. False, and nothing changes,
     * when [call] is no longer looked up.
     */
    fun found(call: T): Boolean {
        if (lookedUp !== call) return false
        lookedUp = null
        shown = call
        return true
    }

    /** [call] is over, closed or unknown. The other call keeps its place. */
    fun end(call: T) {
        if (lookedUp === call) lookedUp = null
        if (shown === call) shown = null
    }

    fun holds(call: T) = lookedUp === call || shown === call
}
