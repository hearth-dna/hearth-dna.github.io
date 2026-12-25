package com.hearth.backup

import com.hearth.data.Blobs
import com.hearth.data.JdbcSql
import com.hearth.data.Repo
import com.hearth.data.str
import java.nio.file.Files
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Deleting a person reaches the other devices (db/deletions.ts; the web's deletions.test.ts). */
class DeletionTest {
    private fun fixture(name: String) = javaClass.classLoader!!.getResource(name)!!.readBytes()
    private fun newRepo() = Repo(JdbcSql(), Blobs(Files.createTempDirectory("blobs").toFile()))
    private fun family() = newRepo().also { restore(it, openContainer(fixture("genomes.hearth"))) }
    private fun people(r: Repo) = r.listPersons().map { it.id }
    private fun rows(r: Repo, table: String) = r.sql.query("SELECT * FROM $table").size
    private fun load(from: Repo, to: Repo) = restoreBytes(to, snapshotBytes(from, "test"), null)

    @Test fun `takes everything about them and nothing about anyone else`() {
        val a = family()
        a.recordCopyOut("clipboard", listOf("p-alex", "p-sam"), "q", "pack")
        a.recordCopyOut("clipboard", listOf("p-sam"), "q", "pack")
        a.deletePerson("p-alex")
        assertEquals(listOf("p-sam"), people(a))
        assertEquals(mapOf("p-sam" to 7), a.genotypeCounts())
        assertEquals(1, a.blobs.list().size)
        assertEquals(1, rows(a, "chat"))
        assertEquals(0, rows(a, "relationship"))
        for ((table, column) in listOf("health_log" to "person_id", "attachment" to "person_id", "note" to "person_id", "consent" to "subject"))
            assertTrue(table, a.sql.query("SELECT $column AS who FROM $table").none { it.str("who") == "p-alex" })
        assertEquals(1, a.sql.query("SELECT 1 AS x FROM sqlite_master WHERE name = 'genotype_rsid'").size)
    }

    @Test fun `survives a backup that still has them, and reaches the device that wrote it`() {
        val a = family()
        val b = family()
        a.deletePerson("p-alex")
        val before = a.getMeta("generation")
        val r = load(b, a)
        assertEquals(listOf("p-sam"), people(a))
        assertEquals(listOf(PersonRef("p-alex", "Alex")), r.deleted)
        assertEquals(before, a.getMeta("generation"))
        assertEquals(emptyList<PersonRef>(), load(a, b).deleted)
        assertEquals(listOf("p-sam"), people(b))
        assertEquals(mapOf("p-sam" to 7), b.genotypeCounts())
        assertEquals(1, b.blobs.list().size)
    }

    @Test fun `is undone only by asking, and that travels too`() {
        val a = family()
        val b = family()
        a.deletePerson("p-alex")
        load(a, b)
        val file = listOf(NamedBytes("old.hearth", fixture("genomes.hearth")))
        val left = loadFiles(a, file, null)
        assertEquals(listOf(PersonRef("p-alex", "Alex")), left.deleted)
        a.bringBack(left.deleted.map { it.id })
        val back = loadFiles(a, file, null)
        assertEquals(1, back.people)
        assertEquals(1, back.genomes)
        assertEquals(emptyList<PersonRef>(), back.deleted)
        load(b, a)
        assertEquals(setOf("p-alex", "p-sam"), people(a).toSet())
        load(a, b)
        assertEquals(setOf("p-alex", "p-sam"), people(b).toSet())
        // And deleting them again wins over the earlier return.
        b.deletePerson("p-alex")
        load(b, a)
        assertEquals(listOf("p-sam"), people(a))
    }

    @Test fun `erasing everything forgets the deletions, so a backup restores in full`() {
        val a = family()
        a.deletePerson("p-alex")
        a.eraseEverything()
        restore(a, openContainer(fixture("genomes.hearth")))
        assertEquals(2, people(a).size)
    }

    /** The other two apps read what this one writes: the key and columns of the web's journal. */
    @Test fun `writes deletions the way the web does`() {
        val a = family()
        a.deletePerson("p-alex")
        val d = openContainer(snapshotBytes(a, "test")).journal.getJSONArray("deletions").getJSONObject(0)
        assertEquals("p-alex", d.getString("person_id"))
        assertEquals(1, d.getInt("n"))
    }
}
