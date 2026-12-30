#if canImport(AppKit)
import XCTest
import JunctionCore
@testable import JunctionMacKit
@testable import JunctionApp

final class RuleSketchTests: XCTestCase {
    private let chrome = Browser(
        bundleID: "com.google.Chrome", name: "Google Chrome", appURL: URL(fileURLWithPath: "/Applications/Google Chrome.app"),
        profiles: [BrowserProfile(directory: "Profile 1", displayName: "Work")]
    )
    private let apps = ["slack": "com.tinyspeck.slackmacgap"]
    private func lookup(_ name: String) -> String? { apps[name.lowercased()] }

    func testResolvesNamesToWhatThisMacHas() {
        let sketch = RuleSketch(name: "Figma at work", hosts: ["https://www.Figma.com/file"], sourceApps: ["Slack"],
                                browser: "chrome", profile: "work")
        let (rule, missing) = sketch.resolve(browsers: [chrome], bundleID: lookup)
        XCTAssertEqual(rule.match.patterns, ["*.figma.com/*"])
        XCTAssertEqual(rule.match.sourceApps, ["com.tinyspeck.slackmacgap"])
        XCTAssertEqual(rule.action, .open(app: "com.google.Chrome", profile: "Work"))
        XCTAssertEqual(missing, [])
    }

    func testUnknownNamesAreLeftEmptyAndReported() {
        let sketch = RuleSketch(hosts: ["figma"], sourceApps: ["Nope"], browser: "Netscape", profile: "Work")
        let (rule, missing) = sketch.resolve(browsers: [chrome], bundleID: lookup)
        XCTAssertTrue(rule.match.isEmpty)
        XCTAssertEqual(rule.action, .open(app: "", profile: nil))
        XCTAssertEqual(missing, ["the app Nope", "which links it's for", "the browser Netscape"])
    }

    func testUnknownProfileKeepsTheBrowser() {
        let sketch = RuleSketch(hosts: ["figma.com"], browser: "Google Chrome", profile: "Play")
        let (rule, missing) = sketch.resolve(browsers: [chrome], bundleID: lookup)
        XCTAssertEqual(rule.action, .open(app: "com.google.Chrome", profile: nil))
        XCTAssertEqual(missing, ["the Play profile in Google Chrome"])
    }

    func testPickerAndClipboardNeedNoBrowser() {
        XCTAssertEqual(RuleSketch(hosts: ["x.com"], action: .picker).resolve(browsers: [], bundleID: lookup).rule.action, .prompt)
        XCTAssertEqual(RuleSketch(hosts: ["x.com"], action: .clipboard).resolve(browsers: [], bundleID: lookup).missing, [])
    }
}
#endif
