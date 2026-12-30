#if canImport(AppKit) && canImport(AppIntents)
import AppIntents
import Foundation
import JunctionCore
import JunctionMacKit

// App Intents: rules and deep-link apps for Shortcuts, Siri and Spotlight. Each one edits the
// config file through `ConfigStore.edit`, the same path the CLI takes, so every change is
// validated and the app picks it up through its file watcher. Nothing here is on the click path.
//
// Shortcuts only lists these when the bundle carries `Metadata.appintents`, which Xcode
// generates and SwiftPM doesn't: `Scripts/bundle-app.sh` runs the extractor by hand.

// MARK: Rules

struct RuleEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Rule"
    static let defaultQuery = RuleQuery()

    /// Position and name together, so a rule list that changed since the entity was fetched
    /// can't make an intent act on a different rule.
    let id: String
    @Property(title: "Name") var name: String
    @Property(title: "Position") var position: Int
    @Property(title: "Is On") var isOn: Bool
    @Property(title: "Matches") var matches: String
    @Property(title: "Action") var action: String

    init(position: Int, rule: Rule) {
        id = "\(position):\(rule.name)"
        name = rule.name
        self.position = position
        isOn = rule.enabled
        var matchers = rule.match.patterns
        if let regex = rule.match.regex { matchers.append("regex \(regex)") }
        if !rule.match.sourceApps.isEmpty { matchers.append("from \(rule.match.sourceApps.joined(separator: ", "))") }
        matches = matchers.joined(separator: " | ")
        switch rule.action {
        case .open(let app, let profile): action = "Open in \(app)" + (profile.map { " (\($0))" } ?? "")
        case .deepLink(let id): action = "Deep link (\(id))"
        case .prompt: action = "Ask with picker"
        case .clipboard: action = "Copy to clipboard"
        }
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(matches) → \(action)")
    }

    static func all() throws -> [RuleEntity] {
        try IntentConfig.load().rules.enumerated().map { RuleEntity(position: $0.offset + 1, rule: $0.element) }
    }

    /// The rule's current position, or an error if the list changed underneath it.
    func currentPosition(in config: Config) throws -> Int {
        guard config.rules.indices.contains(position - 1), config.rules[position - 1].name == name else {
            throw ConfigEditError("The rules changed since \"\(name)\" was looked up. Get the rules again and retry.")
        }
        return position
    }
}

struct RuleQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [RuleEntity] {
        try RuleEntity.all().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [RuleEntity] { try RuleEntity.all() }
}

struct BrowserEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Browser"
    static let defaultQuery = BrowserQuery()

    /// The bundle identifier.
    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct BrowserQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [BrowserEntity] {
        try await suggestedEntities().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [BrowserEntity] {
        BrowserDiscovery.installedBrowsers().map { BrowserEntity(id: $0.bundleID, name: $0.name) }
    }
}

enum RuleActionKind: String, AppEnum {
    case openInBrowser, askEachTime, copyLink

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Rule Action"
    static let caseDisplayRepresentations: [RuleActionKind: DisplayRepresentation] = [
        .openInBrowser: "Open in a browser",
        .askEachTime: "Ask with the picker",
        .copyLink: "Copy the link",
    ]
}

struct GetRulesIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Rules"
    static let description = IntentDescription("Gets Junction's rules in match order. The first rule that matches a link wins.")

    func perform() async throws -> some IntentResult & ReturnsValue<[RuleEntity]> {
        .result(value: try RuleEntity.all())
    }
}

struct AddRuleIntent: AppIntent {
    static let title: LocalizedStringResource = "Add Rule"
    static let description = IntentDescription("Adds a rule to Junction. It goes last unless you make it the first rule.")

    @Parameter(title: "Name") var name: String
    @Parameter(title: "Sites", description: "Patterns such as figma.com or *.atlassian.net/*. Leave empty to match by app only.", default: [])
    var sites: [String]
    @Parameter(title: "Clicked In", description: "Bundle IDs of the apps the link is clicked in, such as com.tinyspeck.slackmacgap. Leave empty for any app.", default: [])
    var sourceApps: [String]
    @Parameter(title: "Action", default: .openInBrowser) var action: RuleActionKind
    @Parameter(title: "Browser") var browser: BrowserEntity?
    @Parameter(title: "Profile", description: "The browser profile's name, as shown in Settings → Browsers.") var profile: String?
    @Parameter(title: "Make It the First Rule", default: false) var first: Bool

    static var parameterSummary: some ParameterSummary {
        When(\.$action, .equalTo, .openInBrowser) {
            Summary("Add rule \(\.$name) for \(\.$sites): \(\.$action) \(\.$browser)") {
                \.$profile
                \.$sourceApps
                \.$first
            }
        } otherwise: {
            Summary("Add rule \(\.$name) for \(\.$sites): \(\.$action)") {
                \.$sourceApps
                \.$first
            }
        }
    }

    func perform() async throws -> some IntentResult & ReturnsValue<RuleEntity> {
        let ruleAction: Action
        switch action {
        case .askEachTime: ruleAction = .prompt
        case .copyLink: ruleAction = .clipboard
        case .openInBrowser:
            guard let browser else { throw $browser.needsValueError("Which browser should the rule open links in?") }
            let trimmed = profile?.trimmingCharacters(in: .whitespaces) ?? ""
            ruleAction = .open(app: browser.id, profile: trimmed.isEmpty ? nil : trimmed)
        }
        let rule = Rule(name: name, match: Match(patterns: sites, sourceApps: sourceApps), action: ruleAction)
        let config = try ConfigStore.edit { try $0.insertRule(rule, at: first ? 1 : nil) }
        return .result(value: RuleEntity(position: first ? 1 : config.rules.count, rule: rule))
    }
}

struct RemoveRuleIntent: AppIntent {
    static let title: LocalizedStringResource = "Remove Rule"
    static let description = IntentDescription("Removes a rule from Junction.")

    @Parameter(title: "Rule") var rule: RuleEntity

    static var parameterSummary: some ParameterSummary { Summary("Remove \(\.$rule)") }

    func perform() async throws -> some IntentResult {
        try await requestConfirmation(result: .result(dialog: "Remove the rule \(rule.name)?"))
        try ConfigStore.edit { try $0.removeRule(at: try rule.currentPosition(in: $0)) }
        return .result()
    }
}

struct SetRuleEnabledIntent: AppIntent {
    static let title: LocalizedStringResource = "Turn Rule On or Off"
    static let description = IntentDescription("Turns a Junction rule on or off without removing it.")

    @Parameter(title: "Rule") var rule: RuleEntity
    @Parameter(title: "On", default: true) var isOn: Bool

    static var parameterSummary: some ParameterSummary { Summary("Turn \(\.$rule) \(\.$isOn)") }

    func perform() async throws -> some IntentResult {
        try ConfigStore.edit { try $0.setRule(at: try rule.currentPosition(in: $0), enabled: isOn) }
        return .result()
    }
}

// MARK: Deep links

struct DeepLinkAppEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Deep-Link App"
    static let defaultQuery = DeepLinkAppQuery()

    let id: String
    @Property(title: "Name") var name: String
    @Property(title: "URL Scheme") var scheme: String
    @Property(title: "Is On") var isOn: Bool
    @Property(title: "Is Built In") var isBuiltIn: Bool

    init(rewriter: Rewriter, config: Config) {
        id = rewriter.id
        name = rewriter.name
        scheme = rewriter.scheme
        isOn = config.enabledRewriters.contains(rewriter.id)
        isBuiltIn = !config.customRewriters.contains { $0.id == rewriter.id }
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(scheme)://, \(isOn ? "on" : "off")")
    }

    static func all() throws -> [DeepLinkAppEntity] {
        let config = try IntentConfig.load()
        return IntentConfig.rewriters(config).map { DeepLinkAppEntity(rewriter: $0, config: config) }
    }
}

struct DeepLinkAppQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [DeepLinkAppEntity] {
        try DeepLinkAppEntity.all().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [DeepLinkAppEntity] { try DeepLinkAppEntity.all() }
}

struct GetDeepLinkAppsIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Deep-Link Apps"
    static let description = IntentDescription("Gets the apps Junction can open links in directly, built in and your own, and whether each is on.")

    func perform() async throws -> some IntentResult & ReturnsValue<[DeepLinkAppEntity]> {
        .result(value: try DeepLinkAppEntity.all())
    }
}

struct SetDeepLinkAppEnabledIntent: AppIntent {
    static let title: LocalizedStringResource = "Turn Deep-Link App On or Off"
    static let description = IntentDescription("Turns one of Junction's deep-link apps on or off.")

    @Parameter(title: "App") var app: DeepLinkAppEntity
    @Parameter(title: "On", default: true) var isOn: Bool

    static var parameterSummary: some ParameterSummary { Summary("Turn \(\.$app) \(\.$isOn)") }

    func perform() async throws -> some IntentResult {
        try ConfigStore.edit { config in
            try config.setRewriter(id: app.id, enabled: isOn, known: IntentConfig.rewriters(config).map(\.id))
        }
        return .result()
    }
}

struct AddDeepLinkAppIntent: AppIntent {
    static let title: LocalizedStringResource = "Add Deep-Link App"
    static let description = IntentDescription("Teaches Junction to open a website's links in its Mac app. It assumes the app takes the same path as the website, so https://linear.app/a/b becomes linear://a/b.")

    @Parameter(title: "Name") var name: String
    @Parameter(title: "URL Scheme", description: "The part before :// in a link the app itself can open, such as linear.") var scheme: String
    @Parameter(title: "Web Link", description: "One link from the app's website.") var webLink: URL

    static var parameterSummary: some ParameterSummary {
        Summary("Add \(\.$name) with scheme \(\.$scheme) for links like \(\.$webLink)")
    }

    func perform() async throws -> some IntentResult & ReturnsValue<DeepLinkAppEntity> {
        let cleanScheme = scheme.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "://", with: "")
        guard let draft = Rewriter.draft(for: webLink, scheme: cleanScheme) else {
            throw ConfigEditError("That needs an http or https link and a URL scheme.")
        }
        let id = RewriterEditor.slug(name)
        guard !id.isEmpty else { throw ConfigEditError("The name needs at least one letter or number.") }
        let rewriter = Rewriter(id: id, name: name.trimmingCharacters(in: .whitespaces), patterns: [draft.pattern],
                                template: draft.template, scheme: cleanScheme)
        let config = try ConfigStore.edit { $0.upsertRewriter(rewriter) }
        return .result(value: DeepLinkAppEntity(rewriter: rewriter, config: config))
    }
}

struct RemoveDeepLinkAppIntent: AppIntent {
    static let title: LocalizedStringResource = "Remove Deep-Link App"
    static let description = IntentDescription("Removes one of your own deep-link apps from Junction. Built-in ones can only be turned off.")

    @Parameter(title: "App") var app: DeepLinkAppEntity

    static var parameterSummary: some ParameterSummary { Summary("Remove \(\.$app)") }

    func perform() async throws -> some IntentResult {
        try await requestConfirmation(result: .result(dialog: "Remove the deep-link app \(app.name)?"))
        try ConfigStore.edit { try $0.removeRewriter(id: app.id) }
        return .result()
    }
}

// MARK: Shared

enum IntentConfig {
    static func load() throws -> Config {
        let url = ConfigStore.defaultURL()
        return FileManager.default.fileExists(atPath: url.path) ? try ConfigStore.load(from: url) : Config()
    }

    static func rewriters(_ config: Config) -> [Rewriter] {
        RewriterStore.builtin().merging(custom: config.customRewriters).rewriters
    }
}

struct JunctionShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: GetRulesIntent(), phrases: ["Show my \(.applicationName) rules"],
                    shortTitle: "Get Rules", systemImageName: "list.bullet")
        AppShortcut(intent: SetRuleEnabledIntent(), phrases: ["Turn a \(.applicationName) rule on or off"],
                    shortTitle: "Turn Rule On or Off", systemImageName: "switch.2")
    }
}
#endif
