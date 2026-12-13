package com.hearth.ui

import android.content.ClipData
import android.content.ClipDescription
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PersistableBundle
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedCard
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.ClipEntry
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import com.hearth.ask.ASSISTANTS
import com.hearth.ask.Assistant
import com.hearth.ask.PackPerson
import com.hearth.ask.PackStats
import com.hearth.ask.assistantLink
import com.hearth.data.Repo
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * The context pack as it will leave the phone (PackPreview.tsx): the exact text, then one tap to
 * copy it, hand it to the system share sheet, or open an assistant in the system browser with it
 * already typed in. Opening an assistant copies the pack as well, so it can be pasted where the
 * assistant takes no prefilled message, the pack is too long for an address, or the assistant's own
 * app opens and drops it. The tap is the confirmation: what leaves is the text above, and a line
 * under the buttons says how much of it there is. Each one is recorded in the sharing log and the
 * chat history. Hearth sends nothing itself: the text goes where the user's own action takes it.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun PackPreview(
    repo: Repo,
    pack: String,
    stats: PackStats,
    packed: List<PackPerson>,
    question: String,
    realNames: Boolean,
    snackbar: SnackbarHostState,
) {
    val t = LocalStrings.current
    val context = LocalContext.current
    val clipboard = LocalClipboardManager.current
    val scope = rememberCoroutineScope()
    val ready = packed.isNotEmpty()

    // Marked sensitive so the keyboard's clipboard preview does not show health data.
    fun copy() {
        val clip = ClipData.newPlainText("Hearth", pack).apply {
            if (Build.VERSION.SDK_INT >= 33) description.extras = PersistableBundle().apply { putBoolean(ClipDescription.EXTRA_IS_SENSITIVE, true) }
        }
        clipboard.setClip(ClipEntry(clip))
    }

    fun finish(destination: String, message: String) {
        scope.launch {
            withContext(Dispatchers.IO) { repo.recordCopyOut(destination, packed.map { it.person.id }, question, pack) }
            snackbar.showSnackbar(message)
        }
    }

    fun open(a: Assistant) {
        val link = assistantLink(a, pack)
        copy()
        // The system browser opens it; the app opens no connection of its own.
        context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(link.url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        finish(a.id, t(if (link.paste) "askPage.pasted" else "askPage.openedCopied", "assistant" to a.name))
    }

    Column(Modifier.fillMaxWidth().padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(
            t("askPage.previewHeading", "chars" to stats.chars.grouped(), "tokens" to stats.tokens.grouped()),
            style = MaterialTheme.typography.titleLarge,
        )
        OutlinedCard(Modifier.fillMaxWidth()) {
            Text(
                pack,
                Modifier.padding(12.dp).heightIn(max = 480.dp).horizontalScroll(rememberScrollState()),
                fontFamily = FontFamily.Monospace,
                style = MaterialTheme.typography.bodySmall,
            )
        }
        Button(
            enabled = ready,
            onClick = {
                copy()
                finish("clipboard", t("askPage.copied", "destination" to "clipboard"))
            },
            modifier = Modifier.fillMaxWidth(),
        ) { Text(t("askPage.copyButton")) }
        OutlinedButton(
            enabled = ready,
            onClick = {
                val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, pack)
                context.startActivity(Intent.createChooser(send, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                finish("share", t("askPage.shared"))
            },
            modifier = Modifier.fillMaxWidth(),
        ) { Text(t("askPage.shareButton")) }
        Text(t("askPage.openIn"), style = MaterialTheme.typography.labelLarge)
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            for (a in ASSISTANTS) OutlinedButton(enabled = ready, onClick = { open(a) }) { Text(a.name) }
        }
        val muted = MaterialTheme.colorScheme.onSurfaceVariant
        if (ready) {
            val counts = t(
                "askPage.confirmCounts",
                "genotypes" to stats.genotypes,
                "healthEntries" to stats.healthEntries,
                "people" to packed.size,
                "peopleWord" to (if (packed.size == 1) t("askPage.person") else t("askPage.peopleWord")),
                "naming" to (if (realNames) t("askPage.withRealNames") else t("askPage.pseudonymised")),
            )
            Text("$counts. ${t("askPage.confirmLogged")}.", style = MaterialTheme.typography.bodySmall, color = muted)
            if (ASSISTANTS.any { it.prefill != null && assistantLink(it, pack).paste }) {
                Text(t("askPage.tooLong", "chars" to stats.chars.grouped()), style = MaterialTheme.typography.bodySmall, color = muted)
            }
        }
        Text(t("askPage.trainingNotice"), style = MaterialTheme.typography.bodySmall, color = muted)
    }
}
