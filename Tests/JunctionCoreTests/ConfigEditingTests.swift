import XCTest
@testable import JunctionCore

final class ConfigEditingTests: XCTestCase {
    private func rule(_ name: String) -> Rule {
        Rule(name: name, match: Match(patterns: ["\(name).example.com/*"]), action: .open(app: "com.apple.Safari", profile: nil))
    }
    private let tracker = Rewriter(id: "tracker", name: "Tracker", patterns: ["^https?://tracker\\.example\\.com/([^?#]*)"],
                                   template: "tracker://$1", scheme: "tracker")

    func testRulesAreAddedLastUnlessPositioned() throws {
        var config = Config(rules: [rule("a"), rule("b")])
        try config.insertRule(rule("c"))
        try config.insertRule(rule("first"), at: 1)
        XCTAssertEqual(config.rules.map(\.name), ["first", "a", "b", "c"])
        XCTAssertThrowsError(try config.insertRule(rule("x"), at: 6))
        XCTAssertThrowsError(try config.insertRule(rule("x"), at: 0))
    }

    func testReplaceRemoveAndToggleByPosition() throws {
        var config = Config(rules: [rule("a"), rule("b")])
        try config.replaceRule(at: 2, with: rule("c"))
        try config.setRule(at: 1, enabled: false)
        XCTAssertEqual(try config.removeRule(at: 2).name, "c")
        XCTAssertEqual(config.rules.map(\.name), ["a"])
        XCTAssertFalse(config.rules[0].enabled)
        XCTAssertThrowsError(try config.removeRule(at: 2))
    }

    func testNewRewriterIsSwitchedOnAndReplacedByID() {
        var config = Config()
        config.upsertRewriter(tracker)
        XCTAssertEqual(config.enabledRewriters, ["tracker"])
        config.enabledRewriters = []
        config.upsertRewriter(Rewriter(id: "tracker", name: "Tracker 2", patterns: tracker.patterns, template: "tracker://x/$1", scheme: "tracker"))
        XCTAssertEqual(config.customRewriters.map(\.name), ["Tracker 2"])
        XCTAssertEqual(config.enabledRewriters, [], "replacing keeps the user's off switch")
    }

    func testRemovingARewriterARuleUsesIsRefused() throws {
        var config = Config(rules: [Rule(name: "Tracker → app", match: Match(patterns: ["tracker.example.com/*"]), action: .deepLink("tracker"))])
        config.upsertRewriter(tracker)
        XCTAssertThrowsError(try config.removeRewriter(id: "tracker"))
        XCTAssertThrowsError(try config.removeRewriter(id: "zoom"), "built-ins can't be removed")
        config.rules = []
        try config.removeRewriter(id: "tracker")
        XCTAssertTrue(config.customRewriters.isEmpty)
        XCTAssertTrue(config.enabledRewriters.isEmpty)
    }

    func testSwitchingRewritersNeedsAKnownID() throws {
        var config = Config()
        try config.setRewriter(id: "zoom", enabled: true, known: ["zoom"])
        try config.setRewriter(id: "zoom", enabled: true, known: ["zoom"])
        XCTAssertEqual(config.enabledRewriters, ["zoom"])
        try config.setRewriter(id: "zoom", enabled: false, known: ["zoom"])
        XCTAssertEqual(config.enabledRewriters, [])
        XCTAssertThrowsError(try config.setRewriter(id: "nope", enabled: true, known: ["zoom"]))
    }

    func testEditSavesValidChangesAndRefusesABrokenFile() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("config.json")

        try ConfigStore.edit(at: url) { try $0.insertRule(self.rule("a")) }
        XCTAssertEqual(try ConfigStore.load(from: url).rules.map(\.name), ["a"])

        // An invalid change is refused and the file keeps its contents.
        XCTAssertThrowsError(try ConfigStore.edit(at: url) {
            try $0.insertRule(Rule(name: "empty", match: Match(), action: .prompt))
        })
        XCTAssertEqual(try ConfigStore.load(from: url).rules.map(\.name), ["a"])

        try Data("{ not json".utf8).write(to: url)
        XCTAssertThrowsError(try ConfigStore.edit(at: url) { try $0.insertRule(self.rule("b")) })
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "{ not json")
    }
}
