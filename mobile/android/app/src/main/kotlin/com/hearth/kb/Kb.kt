package com.hearth.kb

import com.hearth.data.Call
import org.json.JSONObject
import java.text.Collator

/**
 * The bundled knowledge base (frontend/public/kb.json, built by kb/build_kb.py) and the logic over
 * it: a port of frontend/src/kb/kb.ts and sortFindings.ts. The file ships inside the app, copied in
 * by `make mobile-assets`; nothing is fetched.
 */
data class KbGenotype(val label: String, val magnitude: Double)

data class KbEntry(
    val rsid: String,
    val gene: String,
    val name: String,
    val riskAllele: String,
    val evidence: String,
    val summary: String,
    val genotypes: Map<String, KbGenotype>,
    val sources: List<String>,
    val drugs: List<String>,
    val conditions: List<String>,
    val topic: String,
    val generatedBy: String,
    /** Area ids ([Kb.areas]), at least one in the shipped file. */
    val areas: List<String> = emptyList(),
)

/** An area of medicine the DNA tab filters by (kb/reviewed/areas.json); `en` is always present. */
data class KbArea(val id: String, val names: Map<String, String>) {
    fun name(lang: String = "en"): String = names[lang] ?: names.getValue("en")
}

/**
 * An entry of the condition catalogue (kb/reviewed/conditions.json): names and synonyms in several
 * languages. The kb's entries and the health log refer to a condition by [id]. `en` is always present.
 */
data class KbCondition(val id: String, val names: Map<String, String>, val synonyms: Map<String, List<String>> = emptyMap()) {
    fun name(lang: String = "en"): String = names[lang] ?: names.getValue("en")

    /** Every name and synonym of the condition, in every language. */
    fun allNames(): List<String> = names.values + synonyms.values.flatten()
}

/** A topic and its category (`clinical` or `lifestyle`), which ranks the DNA tab. */
data class KbTopic(val id: String, val category: String)

/** One month of a WHO growth curve: the LMS parameters (kb.ts `LmsRows`, without the month column). */
data class Lms(val l: Double, val m: Double, val s: Double)

/** One growth indicator, monthly from month 0, for each sex (kb/build_growth.py). */
data class KbGrowthCurve(val boys: List<Lms>, val girls: List<Lms>)

/** A dashed threshold of a reference range ("overweight"), named by `charts.ref.<label>`. */
data class KbRangeLine(val value: Double, val label: String)

/** A reference range for one chart metric (kb/reviewed/ranges.json); ages in years, max exclusive. */
data class KbRange(
    val metric: String,
    val ageMin: Double?,
    val ageMax: Double?,
    val low: Double,
    val high: Double,
    val lines: List<KbRangeLine> = emptyList(),
    val label: String = "",
)

data class Kb(
    val version: String,
    val entries: List<KbEntry>,
    val topics: List<KbTopic> = emptyList(),
    val areas: List<KbArea> = emptyList(),
    val conditions: List<KbCondition> = emptyList(),
    /** WHO growth curves by indicator: `wfa`, `lhfa`, `bfa`, `hcfa`. */
    val growth: Map<String, KbGrowthCurve> = emptyMap(),
    val ranges: List<KbRange> = emptyList(),
) {
    fun condition(id: String): KbCondition? = conditions.firstOrNull { it.id == id }

    /** The English name for a condition id, or the id itself when the kb does not know it. */
    fun conditionLabel(id: String): String = condition(id)?.name() ?: id

    /** Every name and synonym of the conditions an entry is linked to. */
    fun conditionNames(e: KbEntry): List<String> = e.conditions.flatMap { id -> condition(id)?.allNames() ?: emptyList() }

    companion object {
        fun parse(json: String): Kb {
            val o = JSONObject(json)
            val a = o.getJSONArray("entries")
            fun strings(e: JSONObject, key: String) = e.optJSONArray(key)?.let { l -> (0 until l.length()).map { l.getString(it) } } ?: emptyList()
            val entries = (0 until a.length()).map { i ->
                val e = a.getJSONObject(i)
                val g = e.getJSONObject("genotypes")
                KbEntry(
                    rsid = e.getString("rsid"),
                    gene = e.getString("gene"),
                    name = e.optString("name"),
                    riskAllele = e.optString("risk_allele"),
                    evidence = e.optString("evidence"),
                    summary = e.optString("summary"),
                    genotypes = g.keys().asSequence().associateWith { k ->
                        g.getJSONObject(k).let { KbGenotype(it.optString("label"), it.optDouble("magnitude", 0.0)) }
                    },
                    sources = strings(e, "sources"),
                    drugs = strings(e, "drugs"),
                    conditions = strings(e, "conditions"),
                    topic = e.optString("topic"),
                    generatedBy = e.optString("generated_by"),
                    areas = strings(e, "areas"),
                )
            }
            val topics = o.optJSONArray("topics")?.let { l ->
                (0 until l.length()).map { l.getJSONObject(it).let { t -> KbTopic(t.getString("id"), t.optString("category")) } }
            } ?: emptyList()
            val areas = o.optJSONArray("areas")?.let { l ->
                (0 until l.length()).map {
                    val a = l.getJSONObject(it)
                    val n = a.getJSONObject("names")
                    KbArea(a.getString("id"), n.keys().asSequence().associateWith { k -> n.getString(k) })
                }
            } ?: emptyList()
            val conditions = o.optJSONArray("conditions")?.let { l ->
                (0 until l.length()).map {
                    val c = l.getJSONObject(it)
                    val n = c.getJSONObject("names")
                    val syn = c.optJSONObject("synonyms")
                    KbCondition(
                        c.getString("id"),
                        n.keys().asSequence().associateWith { k -> n.getString(k) },
                        syn?.keys()?.asSequence()?.associateWith { k -> strings(syn, k) } ?: emptyMap(),
                    )
                }
            } ?: emptyList()
            fun lms(rows: org.json.JSONArray) = (0 until rows.length()).map { i ->
                rows.getJSONArray(i).let { Lms(it.getDouble(1), it.getDouble(2), it.getDouble(3)) }
            }
            val growth = o.optJSONObject("growth")?.optJSONObject("indicators")?.let { g ->
                g.keys().asSequence().associateWith { k ->
                    g.getJSONObject(k).let { KbGrowthCurve(lms(it.getJSONArray("boys")), lms(it.getJSONArray("girls"))) }
                }
            } ?: emptyMap()
            val ranges = o.optJSONArray("ranges")?.let { l ->
                (0 until l.length()).map {
                    val r = l.getJSONObject(it)
                    val normal = r.getJSONArray("normal")
                    val lines = r.optJSONArray("lines")
                    KbRange(
                        metric = r.getString("metric"),
                        ageMin = if (r.has("age_min")) r.getDouble("age_min") else null,
                        ageMax = if (r.has("age_max")) r.getDouble("age_max") else null,
                        low = normal.getDouble(0),
                        high = normal.getDouble(1),
                        lines = lines?.let { ls -> (0 until ls.length()).map { i -> ls.getJSONObject(i).let { x -> KbRangeLine(x.getDouble("value"), x.getString("label")) } } } ?: emptyList(),
                        label = r.optString("label"),
                    )
                }
            } ?: emptyList()
            return Kb(o.optString("version"), entries, topics, areas, conditions, growth, ranges)
        }
    }
}

fun normGenotype(a1: String, a2: String): String = listOf(a1, a2).sorted().joinToString("")

data class Finding(val entry: KbEntry, val genotype: String, val call: Call, val match: KbGenotype?, val riskCopies: Int)

/** "12.0" → "12", "2.5" → "2.5": magnitudes shown the way JavaScript prints numbers. */
fun Double.plain(): String = if (this == Math.floor(this) && !isInfinite()) toLong().toString() else toString()

/** Joins a person's calls against the kb. A genotype the kb does not describe still gives a finding, with no match. */
fun computeFindings(kb: Kb, calls: Iterable<Call>): List<Finding> {
    val byRsid = kb.entries.associateBy { it.rsid }
    val out = mutableListOf<Finding>()
    for (c in calls) {
        val entry = byRsid[c.rsid] ?: continue
        if (c.a1 == "-") continue
        val genotype = normGenotype(c.a1, if (c.a2 == "-") c.a1 else c.a2)
        val riskCopies = (if (c.a1 == entry.riskAllele) 1 else 0) + (if (c.a2 == entry.riskAllele) 1 else 0)
        out.add(Finding(entry, genotype, c, entry.genotypes[genotype], riskCopies))
    }
    val collator = Collator.getInstance()
    return out.sortedWith { a, b ->
        (b.match?.magnitude ?: 0.0).compareTo(a.match?.magnitude ?: 0.0).takeIf { it != 0 }
            ?: collator.compare(a.entry.evidence, b.entry.evidence)
    }
}

/** Text search over the kb: rsid, gene, name, summary, drugs, and every name of the linked conditions. */
fun searchKb(kb: Kb, q: String): List<KbEntry> {
    val needle = q.trim().lowercase()
    if (needle.isEmpty()) return emptyList()
    return kb.entries.filter { e ->
        (listOf(e.rsid, e.gene, e.name, e.summary) + e.drugs + kb.conditionNames(e)).any { it.lowercase().contains(needle) }
    }
}

enum class FindingSortKey(val defaultAscending: Boolean) {
    GENE(true), RISK_COPIES(false), TOPIC(true), EVIDENCE(true), MAGNITUDE(false)
}

private fun Finding.magnitude() = match?.magnitude ?: -1.0

/** Stable sort by [key]; ties fall back to impact (desc) then gene, so the order is deterministic. */
fun sortFindings(findings: List<Finding>, key: FindingSortKey, ascending: Boolean): List<Finding> {
    val collator = Collator.getInstance()
    val gene = Comparator<Finding> { a, b -> collator.compare(a.entry.gene, b.entry.gene).takeIf { it != 0 } ?: collator.compare(a.entry.rsid, b.entry.rsid) }
    val by: Comparator<Finding> = when (key) {
        FindingSortKey.GENE -> gene
        FindingSortKey.TOPIC -> Comparator { a, b -> collator.compare(a.entry.topic, b.entry.topic) }
        FindingSortKey.EVIDENCE -> Comparator { a, b -> collator.compare(a.entry.evidence, b.entry.evidence) }
        FindingSortKey.RISK_COPIES -> compareBy { it.riskCopies }
        FindingSortKey.MAGNITUDE -> compareBy { it.magnitude() }
    }
    val directed = if (ascending) by else by.reversed()
    return findings.sortedWith(directed.thenComparator { a, b -> b.magnitude().compareTo(a.magnitude()) }.then(gene))
}
