package com.hearth.health

import com.hearth.data.HealthKind
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/** The presets are a hand-kept copy of frontend/src/health/presets.ts; this keeps them in step. */
class PresetsTest {
    private val web = File("../../../frontend/src/health/presets.ts").readText()
    private val synonyms = JSONObject(File("../../../frontend/src/health/synonyms.json").readText())

    private fun webIds(call: String) = Regex("""\b$call\(\s*'([a-z0-9-]+)'""").findAll(web).map { it.groupValues[1] }.toList()

    @Test fun `has the web's measurement, symptom and procedure presets in the web's order`() {
        assertEquals(webIds("m"), MEASUREMENT_PRESETS.map { it.id })
        assertEquals(webIds("s"), SYMPTOM_PRESETS.map { it.id })
        assertEquals(webIds("proc"), PROCEDURE_PRESETS.map { it.id })
        assertEquals(webIds("ill"), ILLNESS_PRESETS.map { it.id })
        assertEquals(webIds("med"), MEDICATION_PRESETS.map { it.id })
    }

    @Test fun `has the web's symptom and procedure synonyms`() {
        for (p in SYMPTOM_PRESETS + ILLNESS_PRESETS + PROCEDURE_PRESETS + MEDICATION_PRESETS + EVENT_PRESETS.filter { it.kind == HealthKind.SYMPTOM }) {
            val want = synonyms.optJSONArray(p.id)?.let { a -> (0 until a.length()).map { a.getString(it) } } ?: emptyList()
            assertEquals(p.id, want, p.synonyms)
        }
    }

    private fun e(kind: HealthKind, title: String) = com.hearth.data.HealthEntry("x", "p", "2026-09-14", "", kind, title, "", "", "", null, emptyList(), null, null, "", "")
    private val t = { key: String -> "T($key)" }

    @Test fun `names an entry by its preset in the UI language, whatever name it was saved under`() {
        assertEquals("T(preset.headache)", entryTitle(e(HealthKind.SYMPTOM, "Headache"), t))
        assertEquals("T(preset.headache)", entryTitle(e(HealthKind.SYMPTOM, "  ГОЛОВНАЯ боль "), t))
        assertEquals("T(preset.eye-irritation)", entryTitle(e(HealthKind.SYMPTOM, "Eye irritation"), t))
        assertEquals("T(preset.weight)", entryTitle(e(HealthKind.MEASUREMENT, "вес"), t))
        assertEquals("T(preset.injury)", entryTitle(e(HealthKind.SYMPTOM, "Injury"), t))
        // A medicine is its ingredient, whichever brand it was typed as.
        assertEquals("T(preset.ibuprofen)", entryTitle(e(HealthKind.MEDICATION, "Нурофен"), t))
        assertEquals("Paracetamol", presetOf(HealthKind.MEDICATION, "Tylenol")?.title)
        // Another kind's preset does not claim the entry, and an unknown title stays as typed.
        assertEquals("Headache", entryTitle(e(HealthKind.OTHER, "Headache"), t))
        assertEquals("Knee clicks", entryTitle(e(HealthKind.SYMPTOM, "Knee clicks"), t))
        assertNull(presetOf(HealthKind.SYMPTOM, ""))
    }

    @Test fun `searches and sorts by the shown name`() {
        val a = e(HealthKind.SYMPTOM, "Headache").copy(id = "a")
        val b = e(HealthKind.SYMPTOM, "Fever").copy(id = "b")
        val shown = { x: com.hearth.data.HealthEntry -> if (x.id == "a") "Zzz" else "Aaa" }
        assertEquals(listOf("a"), filterHealthLog(listOf(a, b), HealthFilter(text = "zz"), shown).map { it.id })
        assertEquals(listOf("a"), filterHealthLog(listOf(a, b), HealthFilter(text = "headache"), shown).map { it.id })
        assertEquals(listOf("b", "a"), sortHealthLog(listOf(a, b), SortKey.TITLE, SortDir.ASC, title = shown).map { it.id })
        assertTrue(presetsFor(HealthKind.SYMPTOM).size > 60)
    }

    @Test fun `finds a preset by any of its names and says which one found it`() {
        val bar = presetOrder(listOf(HealthKind.SYMPTOM, HealthKind.ILLNESS, HealthKind.MEDICATION, HealthKind.PROCEDURE), emptyList())
        val shown = { p: HealthPreset -> if (p.id == "cough") "Кашель" else p.title }
        assertEquals(listOf("paracetamol"), searchPresets(bar, "pana", shown).map { it.id })
        assertEquals(listOf("cough"), searchPresets(bar, "каш", shown).map { it.id })
        assertEquals("flu", searchPresets(bar, "flu", shown).first().id)
        assertEquals(bar, searchPresets(bar, " ", shown))
        assertEquals(emptyList<HealthPreset>(), searchPresets(bar, "zzzz", shown))
        assertEquals("ibuprofen", presetNamed(bar, " Nurofen ", shown)?.id)
        assertEquals("cough", presetNamed(bar, "кашель", shown)?.id)
        assertNull(presetNamed(bar, "Nurofen Plus", shown))
        assertNull(presetNamed(bar, "", shown))
        val ibuprofen = MEDICATION_PRESETS[1]
        assertEquals("nurofen", foundBy(ibuprofen, "nuro", shown))
        assertEquals("", foundBy(ibuprofen, "ibu", shown))
        assertEquals("", foundBy(ibuprofen, "", shown))
    }

    @Test fun `rates sleep, mood, stress and energy from 1 to 10 with the ends in words`() {
        assertEquals(listOf("mood", "stress", "sleep-quality", "energy"), MEASUREMENT_PRESETS.filter { it.scale != null }.map { it.id })
        assertTrue(MEASUREMENT_PRESETS.filter { it.scale != null }.all { it.unit == "/10" })
        val scale = findPreset("sleep-quality")!!.scale!!
        val step = { n: Int -> scaleStep(scale, n, { "$it/10" }, t) }
        assertEquals(listOf("1/10 · T(scale.bad)", "7/10", "10/10 · T(scale.good)"), listOf(step(1), step(7), step(10)))
        assertEquals("T(preset.sleep-quality)", entryTitle(e(HealthKind.MEASUREMENT, "Качество сна"), t))
    }

    @Test fun `offers the ratings in the quick symptom row, and picks a range of entries`() {
        val kinds = listOf(HealthKind.SYMPTOM, HealthKind.ILLNESS, HealthKind.MEDICATION, HealthKind.PROCEDURE)
        val bar = presetOrder(kinds, emptyList(), ratings = true)
        assertEquals(RATING_PRESETS, bar.takeLast(RATING_PRESETS.size))
        assertEquals("sleep-quality", presetNamed(bar, "Sleep quality") { it.title }?.id)
        for (p in RATING_PRESETS) for (n in listOf(p.title) + p.synonyms) assertEquals(n, p.id, presetNamed(bar, n) { it.title }?.id)
        assertEquals(presetOrder(kinds, emptyList()).size + RATING_PRESETS.size, bar.size)

        val shown = listOf("a", "b", "c", "d", "e")
        assertEquals(setOf("c"), pickRange(shown, emptySet(), null, "c"))
        assertEquals(setOf("e"), pickRange(shown, setOf("c", "e"), null, "c"))
        assertEquals(setOf("b", "z"), pickRange(shown, setOf("z"), "z", "b"))
        assertEquals(setOf("b", "c", "d"), pickRange(shown, setOf("b"), "b", "d"))
        assertEquals(setOf("a", "b", "c", "d"), pickRange(shown, setOf("d"), "d", "a"))
        assertEquals(setOf("a", "e"), pickRange(shown, shown.toSet(), "b", "d"))
    }

    @Test fun `orders the quick symptom list by what was recorded, under any name, events left out`() {
        val kinds = listOf(HealthKind.SYMPTOM, HealthKind.PROCEDURE)
        val all = (SYMPTOM_PRESETS + PROCEDURE_PRESETS).map { it.id }
        assertEquals(all, presetOrder(kinds, emptyList()).map { it.id })
        // Newest first; a Russian title counts as the preset it names.
        val order = presetOrder(kinds, listOf(e(HealthKind.PROCEDURE, "чистка зубов"), e(HealthKind.SYMPTOM, "кашель"), e(HealthKind.SYMPTOM, "Fever"), e(HealthKind.SYMPTOM, "Cough"))).map { it.id }
        assertEquals(listOf("teeth-cleaning", "cough", "fever"), order.take(3))
        assertEquals(all.sorted(), order.sorted())
        // Events, other kinds and unknown titles do not reorder it.
        val ignored = listOf(e(HealthKind.SYMPTOM, "Injury"), e(HealthKind.SYMPTOM, "Fainting"), e(HealthKind.MEASUREMENT, "Weight"), e(HealthKind.OTHER, "Headache"), e(HealthKind.SYMPTOM, "Knee clicks"))
        assertEquals(all, presetOrder(kinds, ignored).map { it.id })
        assertEquals("weight", presetOrder(listOf(HealthKind.MEASUREMENT), ignored).first().id)
    }
}
