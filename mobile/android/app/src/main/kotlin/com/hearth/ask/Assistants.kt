package com.hearth.ask

import java.net.URLEncoder

/**
 * Chat assistants a context pack can be opened in: a port of frontend/src/ask/assistants.ts. Where
 * the assistant takes a prefilled message (`prefill`), the text rides in the address (`?q=`), so it
 * reaches the provider. Where it does not, or the text is too long for an address, the pack is
 * copied and the assistant's own page (`home`) opened to paste it into. The preview confirms and
 * logs each one like a copy. The address is handed to the system browser (an ACTION_VIEW intent),
 * never opened by the app, so these do not pass through Egress.
 */
data class Assistant(val id: String, val name: String, val home: String, val prefill: String? = null)

val ASSISTANTS = listOf(
    Assistant("chatgpt", "ChatGPT", "https://chatgpt.com/", "https://chatgpt.com/?q="),
    Assistant("claude", "Claude", "https://claude.ai/new", "https://claude.ai/new?q="),
    Assistant("gemini", "Gemini", "https://gemini.google.com/app"),
    // Google search in AI Mode (udm=50).
    Assistant("google", "Google AI Mode", "https://www.google.com/search?udm=50", "https://www.google.com/search?udm=50&q="),
    Assistant("mistral", "Mistral", "https://chat.mistral.ai/chat", "https://chat.mistral.ai/chat?q="),
    Assistant("perplexity", "Perplexity", "https://www.perplexity.ai/", "https://www.perplexity.ai/search?q="),
    Assistant("copilot", "Copilot", "https://copilot.microsoft.com/", "https://copilot.microsoft.com/?q="),
    Assistant("grok", "Grok", "https://grok.com/", "https://grok.com/?q="),
    Assistant("deepseek", "DeepSeek", "https://chat.deepseek.com/"),
)

/** Longer addresses are cut or refused by browsers and servers; such a pack is pasted instead. */
const val MAX_URL = 8000

/** Where an assistant opens: `paste` when the text is to be copied first and pasted there. */
data class AssistantLink(val url: String, val paste: Boolean)

/** The address with the text already typed in, or the assistant's own page to paste it into. */
fun assistantLink(a: Assistant, text: String): AssistantLink {
    val url = a.prefill?.let { it + encodeURIComponent(text) }
    return if (url != null && url.length <= MAX_URL) AssistantLink(url, false) else AssistantLink(a.home, true)
}

/** JavaScript's encodeURIComponent: everything but letters, digits and `-_.!~*'()` is %XX of its UTF-8. */
fun encodeURIComponent(s: String): String =
    URLEncoder.encode(s, "UTF-8").replace("+", "%20").replace("%21", "!").replace("%27", "'")
        .replace("%28", "(").replace("%29", ")").replace("%7E", "~")
