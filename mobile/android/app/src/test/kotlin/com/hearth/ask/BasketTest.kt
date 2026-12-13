package com.hearth.ask

import org.junit.Assert.assertEquals
import org.junit.Test

/** Mirrors frontend/src/ask/basket.test.ts. */
class BasketTest {
    @Test fun `adds records once, in the order they came`() {
        assertEquals(listOf("h:a:1", "f:a:rs1", "h:a:2"), mergeKeys(listOf("h:a:1", "f:a:rs1"), listOf("f:a:rs1", "h:a:2")))
    }

    @Test fun `counts what is ticked on the screen with what is already in the pack`() {
        val b = AskBasket()
        b.keys = listOf("h:a:1")
        b.offer("log", listOf("h:a:1", "h:a:2"))
        b.offer("dna", listOf("f:a:rs1"))
        assertEquals(listOf("h:a:1", "h:a:2", "f:a:rs1"), b.pending)
        assertEquals(listOf("h:a:1"), b.keys)
    }

    @Test fun `replaces a list's ticks and forgets a list with none`() {
        val b = AskBasket()
        b.offer("log", listOf("h:a:1"))
        b.offer("log", listOf("h:a:2"))
        assertEquals(mapOf("log" to listOf("h:a:2")), b.offered)
        b.offer("log", emptyList())
        assertEquals(emptyMap<String, List<String>>(), b.offered)
    }

    @Test fun `takes the ticked records into the pack when Ask opens`() {
        val b = AskBasket()
        b.keys = listOf("h:a:1")
        b.offer("log", listOf("h:a:2"))
        b.take()
        b.offer("log", emptyList())
        assertEquals(listOf("h:a:1", "h:a:2"), b.keys)
    }
}
