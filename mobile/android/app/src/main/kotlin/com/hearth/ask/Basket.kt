package com.hearth.ask

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

/** [keys] with [more] added at the end, each record once. */
fun mergeKeys(keys: List<String>, more: List<String>): List<String> = (keys + more).distinct()

/**
 * What Ask AI carries from screen to screen (basket.ts): the question, the records already in the
 * context pack, and the records ticked on the screen that is open ([offered], by the list that
 * ticked them). Opening Ask moves the ticked ones into the pack. Kept in memory only: record keys
 * and a question; nothing here leaves the phone.
 */
class AskBasket {
    var question by mutableStateOf("")
    var keys by mutableStateOf(listOf<String>())
    var offered by mutableStateOf(mapOf<String, List<String>>())
        private set

    /** The pack as it will be once Ask opens: what is in it, then what is ticked on the screen. */
    val pending: List<String> get() = offered.values.fold(keys, ::mergeKeys)

    fun offer(source: String, ticked: List<String>) {
        if ((offered[source] ?: emptyList()) == ticked) return
        offered = if (ticked.isEmpty()) offered - source else offered + (source to ticked)
    }

    /** The ticked records join the pack; the screen keeps its ticks. */
    fun take() {
        keys = pending
    }
}
