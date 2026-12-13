import Foundation

/// A chat assistant a context pack can be opened in.
struct Assistant: Equatable, Identifiable {
    let id: String
    let name: String
    let home: String
    /// The address a message is appended to, where the assistant reads one from its address.
    var prefill: String?
}

/// Where an assistant opens: `paste` when the text is to be copied first and pasted there.
struct AssistantLink: Equatable {
    let url: URL
    let paste: Bool
}

/// A port of frontend/src/ask/assistants.ts. Where the assistant takes a prefilled message
/// (`prefill`), the text rides in the address (`?q=`), so it reaches the provider. Where it does
/// not, or the text is too long for an address, the pack is copied and the assistant's own page
/// (`home`) opened to paste it into. The preview confirms and logs each one like a copy. The address
/// is handed to the system browser (`openURL`), never opened by the app, so these do not pass
/// through Egress.
enum Assistants {
    static let all = [
        Assistant(id: "chatgpt", name: "ChatGPT", home: "https://chatgpt.com/", prefill: "https://chatgpt.com/?q="),
        Assistant(id: "claude", name: "Claude", home: "https://claude.ai/new", prefill: "https://claude.ai/new?q="),
        Assistant(id: "gemini", name: "Gemini", home: "https://gemini.google.com/app"),
        // Google search in AI Mode (udm=50).
        Assistant(id: "google", name: "Google AI Mode", home: "https://www.google.com/search?udm=50", prefill: "https://www.google.com/search?udm=50&q="),
        Assistant(id: "mistral", name: "Mistral", home: "https://chat.mistral.ai/chat", prefill: "https://chat.mistral.ai/chat?q="),
        Assistant(id: "perplexity", name: "Perplexity", home: "https://www.perplexity.ai/", prefill: "https://www.perplexity.ai/search?q="),
        Assistant(id: "copilot", name: "Copilot", home: "https://copilot.microsoft.com/", prefill: "https://copilot.microsoft.com/?q="),
        Assistant(id: "grok", name: "Grok", home: "https://grok.com/", prefill: "https://grok.com/?q="),
        Assistant(id: "deepseek", name: "DeepSeek", home: "https://chat.deepseek.com/"),
    ]

    /// Longer addresses are cut or refused by browsers and servers; such a pack is pasted instead.
    static let maxURL = 8000

    /// The address with the text already typed in, or the assistant's own page to paste it into;
    /// nil only if an address in the list above is malformed.
    static func link(_ a: Assistant, _ text: String) -> AssistantLink? {
        if let prefill = a.prefill {
            let s = prefill + encodeURIComponent(text)
            if s.utf16.count <= maxURL, let url = URL(string: s) { return AssistantLink(url: url, paste: false) }
        }
        return URL(string: a.home).map { AssistantLink(url: $0, paste: true) }
    }

    private static let unreserved = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.!~*'()"
    )

    /// JavaScript's encodeURIComponent: everything but letters, digits and `-_.!~*'()` as %XX of its UTF-8.
    static func encodeURIComponent(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: unreserved) ?? s
    }
}
