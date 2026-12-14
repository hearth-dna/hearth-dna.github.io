package com.hearth.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.unit.dp
import com.hearth.data.ConsentKind
import com.hearth.data.HealthEntry
import com.hearth.data.HealthKind
import com.hearth.data.NewHealthEntry
import com.hearth.data.Person
import com.hearth.data.Repo
import com.hearth.health.HealthPreset
import com.hearth.health.detailsWithTeeth
import com.hearth.health.foundBy
import com.hearth.health.localDate
import com.hearth.health.presetNamed
import com.hearth.health.presetOrder
import com.hearth.health.scaleStep
import com.hearth.health.searchPresets
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.time.LocalTime

/** The kinds the row saves: its lists, in this order, and what typed text can be. */
private val QUICK_KINDS = listOf(HealthKind.SYMPTOM, HealthKind.ILLNESS, HealthKind.MEDICATION, HealthKind.PROCEDURE)

/**
 * The presets that match what is being typed, to tap (PresetSearch.tsx): one found by another
 * name than the one shown says which beside it.
 */
@Composable
fun PresetSuggestions(presets: List<HealthPreset>, typed: String, shown: (HealthPreset) -> String, onPick: (HealthPreset) -> Unit) {
    Column(Modifier.fillMaxWidth().heightIn(max = 220.dp).verticalScroll(rememberScrollState())) {
        for (p in searchPresets(presets, typed, shown)) {
            Row(
                Modifier.fillMaxWidth().clickable { onPick(p) }.padding(vertical = 10.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Text(shown(p))
                foundBy(p, typed, shown).takeIf { it.isNotEmpty() }?.let { Text(it, color = MaterialTheme.colorScheme.onSurfaceVariant) }
            }
        }
    }
}

/**
 * One line for how someone feels right now (QuickSymptom.tsx) — a runny nose, a cough, red eyes —
 * for what they are down with (a cold, "feeling unwell"), for a medicine they took (listed by
 * ingredient; a typed brand counts as its ingredient), or for a treatment or checkup they had; a
 * rating of how something was (sleep quality, mood) is found here too and saved as a measurement.
 * Type to search the lists by any name (the ones this person already records come first; a pick,
 * or a whole name typed, decides symptom, illness, medication or procedure; one found by another
 * name than the one shown says which beside it) or type
 * another and say which it is, optionally rate a symptom and add a note, save. Date and time are
 * now. The symptom's structured details and anything else (another date, the side of the body)
 * belong in the full form.
 */
@Composable
fun QuickSymptom(repo: Repo, persons: List<Person>, initialPerson: String, entries: List<HealthEntry>, onSaved: () -> Unit) {
    val t = LocalStrings.current
    val scope = rememberCoroutineScope()
    var personId by remember(initialPerson) { mutableStateOf(initialPerson) }
    val order = remember(entries, personId) {
        presetOrder(QUICK_KINDS, entries.filter { personId.isEmpty() || it.personId == personId }, ratings = true)
    }
    var typed by remember { mutableStateOf("") }
    var focused by remember { mutableStateOf(false) }
    // What text that names no preset is saved as; a preset brings its own kind.
    var custom by remember { mutableStateOf(HealthKind.SYMPTOM) }
    var severity by remember { mutableStateOf("") }
    var rate by remember { mutableStateOf("") }
    var note by remember { mutableStateOf("") }
    var teeth by remember { mutableStateOf(emptyList<Int>()) }
    var asking by remember { mutableStateOf(false) }
    var saved by remember { mutableStateOf<String?>(null) }

    // A typed name that is a known one, or one of its synonyms, is saved as that preset.
    val shown = { p: HealthPreset -> t("preset.${p.id}") }
    val preset = presetNamed(order, typed, shown)
    val kind = preset?.kind ?: custom
    // A rating (sleep quality, mood) is found here too and saved as the measurement it is.
    val scale = preset?.scale
    val finalTitle = preset?.title ?: typed.trim()
    val shownName = preset?.let { t("preset.${it.id}") } ?: finalTitle
    val valid = personId.isNotEmpty() && finalTitle.isNotEmpty() && (scale == null || rate.isNotEmpty())

    fun save() = scope.launch {
        if (!valid) return@launch
        if (!withContext(Dispatchers.IO) { repo.hasConsent(ConsentKind.IMPORT_DOCUMENT, personId) }) {
            asking = true
            return@launch
        }
        withContext(Dispatchers.IO) {
            repo.addHealthEntry(
                NewHealthEntry(
                    personId, localDate(), LocalTime.now().let { "%02d:%02d".format(it.hour, it.minute) }, kind,
                    finalTitle, note.trim(), preset?.bodyPart ?: "", severity.toIntOrNull()?.takeIf { kind == HealthKind.SYMPTOM }, preset?.tags ?: emptyList(), rate.toDoubleOrNull()?.takeIf { scale != null }, null, if (scale != null) preset?.unit ?: "" else "",
                    details = if (preset?.teeth == true) detailsWithTeeth(teeth) else "",
                ),
            )
        }
        saved = if (scale != null) "$shownName $rate${preset?.unit ?: ""}" else shownName
        typed = ""
        severity = ""
        rate = ""
        note = ""
        teeth = emptyList()
        onSaved()
    }

    QuickBar(t("quickSymptom.label")) {
        if (persons.size > 1) {
            Picker(t("healthPage.colPerson"), personId, listOf("" to t("healthForm.pickPerson")) + persons.map { it.id to it.displayName }, modifier = Modifier.fillMaxWidth()) { personId = it }
        }
        OutlinedTextField(
            typed,
            {
                if (presetNamed(order, it, shown) != preset) {
                    teeth = emptyList()
                    rate = ""
                }
                typed = it
            },
            label = { Text(t("quickSymptom.symptom")) },
            placeholder = { Text(t("quickSymptom.placeholder")) },
            singleLine = true,
            modifier = Modifier.fillMaxWidth().onFocusChanged { focused = it.isFocused },
        )
        // The list under the box, until a whole name is in it.
        if (focused && preset == null) {
            PresetSuggestions(order, typed, shown) { typed = shown(it); teeth = emptyList(); rate = "" }
        }
        if (typed.isNotBlank() && preset == null) {
            Picker(t("healthLog.kind"), custom.id, QUICK_KINDS.map { it.id to t("kind.${it.id}") }, modifier = Modifier.fillMaxWidth()) { id -> custom = QUICK_KINDS.first { it.id == id } }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            if (scale != null) {
                Picker(t("healthLog.value"), rate, listOf("" to "—") + (1..10).map { n -> n.toString() to scaleStep(scale, n, { t("healthLog.outOfTen", "n" to it) }, { t(it) }) }, modifier = Modifier.weight(1f)) { rate = it }
            } else if (kind == HealthKind.SYMPTOM) {
                Picker(t("healthLog.severity"), severity, listOf("" to "—") + (1..10).map { it.toString() to t("healthLog.outOfTen", "n" to it) }, modifier = Modifier.weight(1f)) { severity = it }
            } else {
                Spacer(Modifier.weight(1f))
            }
            Button(enabled = valid, onClick = { save() }) { Text(t("quick.save")) }
        }
        if (preset?.teeth == true) ToothPicker(teeth, preset.milkFirst) { teeth = it }
        OutlinedTextField(note, { note = it }, placeholder = { Text(t("quick.note")) }, singleLine = true, modifier = Modifier.fillMaxWidth())
        saved?.let { Text(t("quick.saved", "what" to it), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.primary) }
    }

    if (asking) {
        val ticked = rememberTicks(ConsentKind.IMPORT_DOCUMENT)
        AlertDialog(
            onDismissRequest = { asking = false },
            title = { Text(t(ConsentKind.IMPORT_DOCUMENT.titleKey)) },
            text = { ConsentChecks(ConsentKind.IMPORT_DOCUMENT, ticked) },
            confirmButton = {
                TextButton(enabled = ticked.all { it }, onClick = {
                    asking = false
                    scope.launch {
                        withContext(Dispatchers.IO) { repo.grantConsent(ConsentKind.IMPORT_DOCUMENT, personId) }
                        save()
                    }
                }) { Text(t("consentForm.confirm")) }
            },
            dismissButton = { TextButton(onClick = { asking = false }) { Text(t("common.cancel")) } },
        )
    }
}
