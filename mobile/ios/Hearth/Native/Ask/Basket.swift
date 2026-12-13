import Foundation

/// What Ask AI carries from screen to screen (basket.ts): the question, the records already in the
/// context pack, and the records ticked on other screens (`offered`, by the list that ticked them).
/// Opening Ask moves the ticked ones into the pack. Kept in memory only: record keys and a
/// question; nothing here leaves the phone.
final class AskBasket: ObservableObject {
    @Published var question = ""
    @Published var keys: [String] = []
    @Published private(set) var offered: [String: [String]] = [:]

    /// `keys` with `more` added at the end, each record once.
    static func merge(_ keys: [String], _ more: [String]) -> [String] {
        var seen = Set(keys)
        return keys + more.filter { seen.insert($0).inserted }
    }

    /// The pack as it will be once Ask opens: what is in it, then what is ticked, list by list.
    var pending: [String] {
        offered.keys.sorted().reduce(keys) { AskBasket.merge($0, offered[$1] ?? []) }
    }

    func offer(_ source: String, _ ticked: [String]) {
        if (offered[source] ?? []) == ticked { return }
        offered[source] = ticked.isEmpty ? nil : ticked
    }

    /// The ticked records join the pack; the screens keep their ticks.
    func take() {
        let all = pending
        if all != keys { keys = all }
    }
}
