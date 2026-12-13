package com.hearth.ask

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test
import java.net.URI
import java.net.URLDecoder

/** Mirrors frontend/src/ask/assistants.test.ts. */
class AssistantsTest {
    private fun by(id: String) = ASSISTANTS.first { it.id == id }

    @Test fun `puts the text, encoded, in the prefill parameter of each provider that has one`() {
        val text = "Person A: CYP2C19 *2/*2 & clopidogrel?\nПочему? (ok) it's ~fine!"
        for (a in ASSISTANTS.filter { it.prefill != null }) {
            val link = assistantLink(a, text)
            assertFalse(a.id, link.paste)
            val url = URI(link.url)
            assertEquals(a.id, "https", url.scheme)
            val q = url.rawQuery.split("&").last { it.startsWith("q=") }.removePrefix("q=")
            assertEquals(a.id, text, URLDecoder.decode(q.replace("+", "%2B"), "UTF-8"))
            assertEquals(a.id, -1, q.indexOf(' '))
        }
        assertEquals("https://www.google.com/search?udm=50&q=x", assistantLink(by("google"), "x").url)
        assertEquals("https://claude.ai/new?q=x", assistantLink(by("claude"), "x").url)
        assertEquals("https://www.perplexity.ai/search?q=x", assistantLink(by("perplexity"), "x").url)
    }

    @Test fun `opens an assistant without a prefill parameter on its own page, to paste into`() {
        assertEquals(AssistantLink("https://gemini.google.com/app", true), assistantLink(by("gemini"), "x"))
        for (a in ASSISTANTS) assertEquals(a.id, "https", URI(a.home).scheme)
    }

    @Test fun `encodes like encodeURIComponent`() {
        assertEquals("a%20b%26c!'()*~-_.", encodeURIComponent("a b&c!'()*~-_."))
        assertEquals("%D0%B6", encodeURIComponent("ж"))
    }

    @Test fun `pastes a text too long for an address`() {
        assertEquals(AssistantLink("https://chatgpt.com/", true), assistantLink(by("chatgpt"), "a".repeat(MAX_URL)))
        assertFalse(assistantLink(by("chatgpt"), "a".repeat(MAX_URL - 100)).paste)
    }
}
