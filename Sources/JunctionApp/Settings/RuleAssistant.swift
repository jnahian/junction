#if canImport(AppKit)
import AppKit
import Foundation
import JunctionCore
import JunctionMacKit
import SwiftUI
#if canImport(FoundationModels)
import FoundationModels
#endif

/// What a described rule asks for, in names. The on-device model only ever produces names;
/// `resolve` turns them into what this Mac has and reports what it couldn't find, so a
/// bundle ID or profile is never the model's invention.
struct RuleSketch: Equatable {
    enum Action: Equatable { case open, picker, clipboard }

    var name = ""
    var hosts: [String] = []
    var sourceApps: [String] = []
    var browser = ""
    var profile = ""
    var action = Action.open

    /// `bundleID` looks an app name up on this Mac. Anything unresolved is left empty in the
    /// rule (which keeps Save disabled) and named in `missing`.
    func resolve(browsers: [Browser], bundleID: (String) -> String?) -> (rule: Rule, missing: [String]) {
        var missing: [String] = []
        var match = Match()
        match.patterns = hosts.compactMap(Self.pattern(forHost:))
        for app in sourceApps.map({ $0.trimmingCharacters(in: .whitespaces) }) where !app.isEmpty {
            if let id = bundleID(app) {
                if !match.sourceApps.contains(id) { match.sourceApps.append(id) }
            } else {
                missing.append("the app \(app)")
            }
        }
        if match.patterns.isEmpty, match.sourceApps.isEmpty { missing.append("which links it's for") }

        let ruleAction: JunctionCore.Action
        switch action {
        case .picker: ruleAction = .prompt
        case .clipboard: ruleAction = .clipboard
        case .open:
            let wanted = browser.trimmingCharacters(in: .whitespaces).lowercased()
            let found = browsers.first { $0.name.lowercased() == wanted }
                ?? (wanted.isEmpty ? nil : browsers.first { $0.name.lowercased().contains(wanted) })
            var ruleProfile: String?
            if let found {
                let wantedProfile = profile.trimmingCharacters(in: .whitespaces).lowercased()
                if !wantedProfile.isEmpty {
                    if let p = found.profiles.first(where: { $0.displayName.lowercased() == wantedProfile }) {
                        ruleProfile = found.profiles.ruleValue(for: p)
                    } else {
                        missing.append("the \(profile) profile in \(found.name)")
                    }
                }
            } else {
                missing.append(wanted.isEmpty ? "which browser to use" : "the browser \(browser)")
            }
            ruleAction = .open(app: found?.bundleID ?? "", profile: ruleProfile)
        }
        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        return (Rule(name: trimmedName.isEmpty ? "New rule" : trimmedName, match: match, action: ruleAction), missing)
    }

    /// "https://www.Figma.com/file" → "*.figma.com/*" (subdomains and the apex). Nil for
    /// anything that isn't a plain domain.
    static func pattern(forHost raw: String) -> String? {
        var host = raw.trimmingCharacters(in: .whitespaces).lowercased()
        if let range = host.range(of: "://") { host = String(host[range.upperBound...]) }
        host = host.components(separatedBy: "/")[0]
        if host.hasPrefix("*.") { host = String(host.dropFirst(2)) }
        if host.hasPrefix("www.") { host = String(host.dropFirst(4)) }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789.-")
        guard host.contains("."), !host.hasPrefix("."), !host.hasSuffix("."),
              host.unicodeScalars.allSatisfy(allowed.contains) else { return nil }
        return "*.\(host)/*"
    }

    /// A running app by its name, else `<name>.app` in the usual folders.
    static func installedBundleID(named name: String) -> String? {
        let wanted = name.lowercased()
        if let running = NSWorkspace.shared.runningApplications.first(where: {
            $0.activationPolicy == .regular && $0.localizedName?.lowercased() == wanted
        }) {
            return running.bundleIdentifier
        }
        for folder in ["/Applications", "/System/Applications", NSHomeDirectory() + "/Applications"] {
            if let id = Bundle(path: "\(folder)/\(name).app")?.bundleIdentifier { return id }
        }
        return nil
    }
}

#if canImport(FoundationModels)
@available(macOS 26.0, *)
@Generable
struct GeneratedRule {
    @Guide(description: "A short name for the rule, such as \"Figma in Chrome Work\"")
    var name: String
    @Guide(description: "Domains of the websites the rule is for, such as figma.com. For a product name give its main domain. Empty when the request names no website.")
    var hosts: [String]
    @Guide(description: "Names of the apps the link is clicked in, such as Slack or Mail. Empty when the request names none.")
    var clickedInApps: [String]
    @Guide(description: "Name of the browser to open the link in, exactly as in the installed list. Empty when the request names none.")
    var browser: String
    @Guide(description: "Name of the browser profile, exactly as in the installed list. Empty when the request names none.")
    var profile: String
    var action: GeneratedAction
}

@available(macOS 26.0, *)
@Generable
enum GeneratedAction {
    case openInBrowser
    case askEachTime
    case copyLink
}

/// "Describe the rule" at the top of a new rule: Apple's on-device model drafts the fields,
/// the user checks them and saves as usual. Shows nothing when the model isn't available.
/// Settings only: never on the click path.
@available(macOS 26.0, *)
struct DescribeRuleSection: View {
    @ObservedObject var state: AppState
    let apply: (Rule) -> Void

    @State private var text = ""
    @State private var working = false
    @State private var note: String?

    private var request: String { text.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        if case .available = SystemLanguageModel.default.availability {
            Section {
                TextField("", text: $text, prompt: Text("Open Figma links from Slack in Chrome, Work profile"))
                    .onSubmit(draft)
                HStack {
                    Button("Fill In", action: draft).disabled(request.isEmpty || working)
                    if working { ProgressView().controlSize(.small) }
                }
                if let note {
                    Text(note).font(.caption).foregroundStyle(.orange)
                }
            } header: {
                Text("Describe the rule")
            } footer: {
                Text("Apple Intelligence fills in the fields below, on this Mac. Check them before you save.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var instructions: String {
        let browsers = state.browsers.map { browser in
            browser.profiles.isEmpty
                ? browser.name
                : "\(browser.name) (profiles: \(browser.profiles.map(\.displayName).joined(separator: ", ")))"
        }
        return """
        You turn one sentence into a rule that decides where a clicked web link opens on a Mac.
        Installed browsers: \(browsers.joined(separator: "; ")).
        Use browser and profile names exactly as listed. Leave a field empty when the sentence \
        doesn't mention it. The app a link is clicked in is never the browser it opens in.
        """
    }

    private func draft() {
        guard !request.isEmpty, !working else { return }
        working = true
        note = nil
        let prompt = request
        let instructions = instructions
        let browsers = state.browsers
        Task { @MainActor in
            defer { working = false }
            do {
                let session = LanguageModelSession(instructions: instructions)
                let made = try await session.respond(to: prompt, generating: GeneratedRule.self).content
                let action: RuleSketch.Action
                switch made.action {
                case .openInBrowser: action = .open
                case .askEachTime: action = .picker
                case .copyLink: action = .clipboard
                }
                let sketch = RuleSketch(name: made.name, hosts: made.hosts, sourceApps: made.clickedInApps,
                                        browser: made.browser, profile: made.profile, action: action)
                let (rule, missing) = sketch.resolve(browsers: browsers, bundleID: RuleSketch.installedBundleID)
                apply(rule)
                note = missing.isEmpty ? nil : "Couldn't work out \(missing.joined(separator: ", ")). Set that below."
            } catch {
                note = "Couldn't draft a rule from that. Fill in the fields below instead."
            }
        }
    }
}
#endif
#endif
