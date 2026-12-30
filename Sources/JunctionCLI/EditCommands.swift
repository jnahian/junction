import ArgumentParser
import Foundation
import JunctionCore

#if canImport(AppKit)
import JunctionMacKit
#endif

// `junction rules` and `junction deeplinks`: read and change the config from a shell, for
// scripts and for coding agents. JSON in and out is the config file's own shape, so anything
// that works in config.json works here. Every write goes through ConfigStore, so an invalid
// change is refused with the same messages `junction config validate` gives, and the running
// app picks the change up through its file watcher.

struct ConfigOption: ParsableArguments {
    @Option(help: "Path to a config file (defaults to ~/.config/junction/config.json).")
    var config: String?

    var url: URL {
        config.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) } ?? ConfigStore.defaultURL()
    }

    func load() throws -> Config {
        FileManager.default.fileExists(atPath: url.path) ? try ConfigStore.load(from: url) : Config()
    }
}

/// A JSON argument, or `-` to read it from standard input.
private func decodeJSON<T: Decodable>(_ type: T.Type, from argument: String, what: String) throws -> T {
    let data = argument == "-" ? FileHandle.standardInput.readDataToEndOfFile() : Data(argument.utf8)
    do {
        return try JSONDecoder().decode(type, from: data)
    } catch {
        throw ValidationError("That isn't a valid \(what): \(ConfigStore.describeDecodingError(error))")
    }
}

private func printJSON<T: Encodable>(_ value: T) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    print(String(decoding: try encoder.encode(value), as: UTF8.self))
}

private func describe(_ action: Action) -> String {
    switch action {
    case .open(let app, let profile): return "open in \(app)" + (profile.map { " profile \"\($0)\"" } ?? "")
    case .deepLink(let id): return "deep link (\(id))"
    case .prompt: return "show picker"
    case .clipboard: return "copy to clipboard"
    }
}

// MARK: junction rules

struct RulesCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "rules",
        abstract: "List and change rules. Positions are 1-based, in match order (first match wins).",
        subcommands: [List.self, Add.self, Set.self, Remove.self, Enable.self, Disable.self]
    )

    struct List: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "List the rules in match order.")
        @OptionGroup var options: ConfigOption
        @Flag(help: "Print the rules as a JSON array, in the config file's shape.")
        var json = false

        func run() throws {
            let rules = try options.load().rules
            if json { return try printJSON(rules) }
            if rules.isEmpty { print("no rules") }
            for (i, rule) in rules.enumerated() {
                var matchers = rule.match.patterns
                if let regex = rule.match.regex { matchers.append("regex \(regex)") }
                if !rule.match.sourceApps.isEmpty { matchers.append("from \(rule.match.sourceApps.joined(separator: ", "))") }
                print("\(i + 1). \(rule.enabled ? "" : "(off) ")\(rule.name): \(matchers.joined(separator: " | ")) → \(describe(rule.action))")
            }
        }
    }

    struct Add: ParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: "Add a rule, last unless --at is given.",
            discussion: """
            The rule is JSON in the config file's shape, or - to read it from standard input:
              junction rules add '{"name":"Figma","match":{"patterns":["*.figma.com/*"]},"action":{"app":"com.google.Chrome","profile":"Work"}}'
            Actions: {"app":"<bundle id>","profile":"<name>"}, {"deepLink":"<id>"}, {"prompt":true}, {"clipboard":true}.
            Saving rewrites the config as strict JSON, so comments in the file are dropped.
            """
        )
        @Argument(help: "The rule as JSON, or - for standard input.")
        var rule: String
        @Option(help: "Position to insert at (1 is first). Default: last.")
        var at: Int?
        @OptionGroup var options: ConfigOption

        func run() throws {
            let new = try decodeJSON(Rule.self, from: rule, what: "rule")
            let config = try ConfigStore.edit(at: options.url) { try $0.insertRule(new, at: at) }
            print("added rule \(at ?? config.rules.count): \(new.name)")
        }
    }

    struct Set: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Replace the rule at a position.")
        @Argument(help: "The rule's position.")
        var position: Int
        @Argument(help: "The new rule as JSON, or - for standard input.")
        var rule: String
        @OptionGroup var options: ConfigOption

        func run() throws {
            let new = try decodeJSON(Rule.self, from: rule, what: "rule")
            try ConfigStore.edit(at: options.url) { try $0.replaceRule(at: position, with: new) }
            print("replaced rule \(position): \(new.name)")
        }
    }

    struct Remove: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Remove the rule at a position.")
        @Argument(help: "The rule's position.")
        var position: Int
        @OptionGroup var options: ConfigOption

        func run() throws {
            var removed: Rule?
            try ConfigStore.edit(at: options.url) { removed = try $0.removeRule(at: position) }
            print("removed rule \(position): \(removed?.name ?? "")")
        }
    }

    struct Enable: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Turn the rule at a position on.")
        @Argument(help: "The rule's position.")
        var position: Int
        @OptionGroup var options: ConfigOption

        func run() throws {
            try ConfigStore.edit(at: options.url) { try $0.setRule(at: position, enabled: true) }
            print("rule \(position) is on")
        }
    }

    struct Disable: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Turn the rule at a position off without removing it.")
        @Argument(help: "The rule's position.")
        var position: Int
        @OptionGroup var options: ConfigOption

        func run() throws {
            try ConfigStore.edit(at: options.url) { try $0.setRule(at: position, enabled: false) }
            print("rule \(position) is off")
        }
    }
}

// MARK: junction deeplinks

struct DeepLinksCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "deeplinks",
        abstract: "List and change deep-link apps: the built-in ones and your own.",
        subcommands: [List.self, Add.self, Remove.self, Enable.self, Disable.self]
    )

    struct Entry: Encodable {
        let id: String
        let name: String
        let scheme: String
        let patterns: [String]
        let template: String
        let builtIn: Bool
        let enabled: Bool
        /// Whether an app that handles the scheme is installed. Absent off macOS.
        let appInstalled: Bool?
    }

    static func entries(_ config: Config) -> [Entry] {
        let custom = Swift.Set(config.customRewriters.map(\.id))
        return RewriterStore.builtin().merging(custom: config.customRewriters).rewriters.map { r in
            #if canImport(AppKit)
            let installed: Bool? = BrowserDiscovery.isSchemeHandled(r.scheme)
            #else
            let installed: Bool? = nil
            #endif
            return Entry(id: r.id, name: r.name, scheme: r.scheme, patterns: r.patterns, template: r.template,
                         builtIn: !custom.contains(r.id), enabled: config.enabledRewriters.contains(r.id),
                         appInstalled: installed)
        }
    }

    struct List: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "List deep-link apps and whether each is on.")
        @OptionGroup var options: ConfigOption
        @Flag(help: "Print as a JSON array.")
        var json = false

        func run() throws {
            let entries = DeepLinksCommand.entries(try options.load())
            if json { return try printJSON(entries) }
            for e in entries {
                var notes = [e.enabled ? "on" : "off", e.builtIn ? "built-in" : "yours"]
                if e.appInstalled == false { notes.append("app not installed") }
                print("\(e.id): \(e.name) (\(e.scheme)://) [\(notes.joined(separator: ", "))]")
            }
        }
    }

    struct Add: ParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: "Add your own deep-link app, or replace the one with the same id.",
            discussion: """
            The app is JSON in the config file's customRewriters shape, or - for standard input:
              junction deeplinks add '{"id":"tracker","name":"Tracker","scheme":"tracker","patterns":["^https?://tracker\\\\.example\\\\.com/([^?#]*)"],"template":"tracker://$1"}'
            Patterns are regexes over the whole URL; $1…$9 in the template insert their captures.
            A new app is switched on. An id that matches a built-in replaces that built-in.
            """
        )
        @Argument(help: "The app as JSON, or - for standard input.")
        var app: String
        @OptionGroup var options: ConfigOption

        func run() throws {
            let new = try decodeJSON(Rewriter.self, from: app, what: "deep-link app")
            try ConfigStore.edit(at: options.url) { $0.upsertRewriter(new) }
            print("saved deep-link app \(new.id): \(new.name)")
        }
    }

    struct Remove: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Remove one of your own deep-link apps.")
        @Argument(help: "The app's id.")
        var id: String
        @OptionGroup var options: ConfigOption

        func run() throws {
            try ConfigStore.edit(at: options.url) { try $0.removeRewriter(id: id) }
            print("removed deep-link app \(id)")
        }
    }

    struct Enable: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Turn a deep-link app on.")
        @Argument(help: "The app's id.")
        var id: String
        @OptionGroup var options: ConfigOption

        func run() throws {
            try ConfigStore.edit(at: options.url) { config in
                try config.setRewriter(id: id, enabled: true, known: DeepLinksCommand.entries(config).map(\.id))
            }
            print("\(id) is on")
        }
    }

    struct Disable: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Turn a deep-link app off.")
        @Argument(help: "The app's id.")
        var id: String
        @OptionGroup var options: ConfigOption

        func run() throws {
            try ConfigStore.edit(at: options.url) { config in
                try config.setRewriter(id: id, enabled: false, known: DeepLinksCommand.entries(config).map(\.id))
            }
            print("\(id) is off")
        }
    }
}
