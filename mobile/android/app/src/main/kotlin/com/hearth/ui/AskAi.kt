package com.hearth.ui

import androidx.compose.material3.Badge
import androidx.compose.material3.BadgedBox
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.staticCompositionLocalOf
import com.hearth.ask.AskBasket

/** Ask AI as every screen sees it: the basket to tick records into, and the way to the Ask tab. */
class AskAi(val basket: AskBasket, val open: () -> Unit)

val LocalAskAi = staticCompositionLocalOf<AskAi> { error("AskAi not provided") }

/**
 * The top bars' Ask AI button (App.tsx): it counts the records it would take, those already in the
 * pack and those ticked on this screen, and opens Ask with them.
 */
@Composable
fun AskAiAction() {
    val t = LocalStrings.current
    val ask = LocalAskAi.current
    val n = ask.basket.pending.size
    IconButton(onClick = ask.open) {
        BadgedBox(badge = { if (n > 0) Badge { Text("$n") } }) {
            Icon(HearthIcons.Ai, contentDescription = if (n > 0) t("app.askAiSelected", "n" to n) else t("app.askAi"))
        }
    }
}
