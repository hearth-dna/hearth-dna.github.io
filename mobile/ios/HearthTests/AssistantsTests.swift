import XCTest
@testable import Hearth

/// Mirrors frontend/src/ask/assistants.test.ts (through the Android AssistantsTest).
final class AssistantsTests: XCTestCase {
    private func by(_ id: String) -> Assistant { Assistants.all.first { $0.id == id }! }

    func testPutsTheTextEncodedInThePrefillParameterOfEachProviderThatHasOne() throws {
        let text = "Person A: CYP2C19 *2/*2 & clopidogrel?\nПочему? (ok) it's ~fine!"
        for a in Assistants.all where a.prefill != nil {
            let link = try XCTUnwrap(Assistants.link(a, text), a.id)
            XCTAssertFalse(link.paste, a.id)
            XCTAssertEqual(link.url.scheme, "https", a.id)
            let items = try XCTUnwrap(URLComponents(url: link.url, resolvingAgainstBaseURL: false)?.queryItems)
            XCTAssertEqual(items.last { $0.name == "q" }?.value, text, a.id)
        }
        XCTAssertEqual(Assistants.link(by("google"), "x")?.url.absoluteString, "https://www.google.com/search?udm=50&q=x")
        XCTAssertEqual(Assistants.link(by("claude"), "x")?.url.absoluteString, "https://claude.ai/new?q=x")
        XCTAssertEqual(Assistants.link(by("perplexity"), "x")?.url.absoluteString, "https://www.perplexity.ai/search?q=x")
    }

    func testOpensAnAssistantWithoutAPrefillParameterOnItsOwnPageToPasteInto() {
        let link = Assistants.link(by("gemini"), "x")
        XCTAssertEqual(link?.url.absoluteString, "https://gemini.google.com/app")
        XCTAssertEqual(link?.paste, true)
        for a in Assistants.all { XCTAssertEqual(URL(string: a.home)?.scheme, "https", a.id) }
    }

    func testEncodesLikeEncodeURIComponent() {
        XCTAssertEqual(Assistants.encodeURIComponent("a b&c!'()*~-_."), "a%20b%26c!'()*~-_.")
        XCTAssertEqual(Assistants.encodeURIComponent("ж"), "%D0%B6")
    }

    func testPastesATextTooLongForAnAddress() {
        let long = Assistants.link(by("chatgpt"), String(repeating: "a", count: Assistants.maxURL))
        XCTAssertEqual(long?.url.absoluteString, "https://chatgpt.com/")
        XCTAssertEqual(long?.paste, true)
        XCTAssertEqual(Assistants.link(by("chatgpt"), String(repeating: "a", count: Assistants.maxURL - 100))?.paste, false)
    }
}
