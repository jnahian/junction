import Foundation

/// A change to the config that can't be made, worded for whoever asked (a CLI user, an agent,
/// a Shortcut).
public struct ConfigEditError: Error, CustomStringConvertible, Equatable {
    public let description: String
    public init(_ description: String) { self.description = description }
}

extension ConfigEditError: LocalizedError {
    public var errorDescription: String? { description }
}

/// The edits the CLI and the App Intents offer. Rule positions are 1-based and in match order,
/// the way `junction rules list` and the Rules pane number them. None of these validate the
/// result: the caller saves through `ConfigStore`, which does.
extension Config {
    /// Adds a rule at `position`, or last when nil. Last is the safe default: first match
    /// wins, so a new rule there can't take links away from an existing one.
    public mutating func insertRule(_ rule: Rule, at position: Int? = nil) throws {
        let position = position ?? rules.count + 1
        guard (1...rules.count + 1).contains(position) else {
            throw ConfigEditError("Position \(position) is out of range: there are \(rules.count) rule(s), so 1 to \(rules.count + 1).")
        }
        rules.insert(rule, at: position - 1)
    }

    public mutating func replaceRule(at position: Int, with rule: Rule) throws {
        rules[try ruleIndex(position)] = rule
    }

    @discardableResult
    public mutating func removeRule(at position: Int) throws -> Rule {
        rules.remove(at: try ruleIndex(position))
    }

    public mutating func setRule(at position: Int, enabled: Bool) throws {
        rules[try ruleIndex(position)].enabled = enabled
    }

    private func ruleIndex(_ position: Int) throws -> Int {
        guard rules.indices.contains(position - 1) else {
            throw ConfigEditError(rules.isEmpty ? "There are no rules." : "There is no rule \(position): there are \(rules.count).")
        }
        return position - 1
    }

    /// Adds a custom deep-link app, or replaces the one with the same id. A new one is
    /// switched on, like one added in Settings.
    public mutating func upsertRewriter(_ rewriter: Rewriter) {
        if let i = customRewriters.firstIndex(where: { $0.id == rewriter.id }) {
            customRewriters[i] = rewriter
        } else {
            customRewriters.append(rewriter)
            if !enabledRewriters.contains(rewriter.id) { enabledRewriters.append(rewriter.id) }
        }
    }

    /// Removes a custom deep-link app. Built-ins can only be switched off.
    public mutating func removeRewriter(id: String) throws {
        guard customRewriters.contains(where: { $0.id == id }) else {
            throw ConfigEditError("\"\(id)\" isn't one of your deep-link apps. Built-in ones can be turned off, not removed.")
        }
        let users = rules.filter { $0.action == .deepLink(id) }.map(\.name)
        guard users.isEmpty else {
            throw ConfigEditError("\"\(id)\" is used by the rule(s) \(users.joined(separator: ", ")). Change or remove them first.")
        }
        customRewriters.removeAll { $0.id == id }
        enabledRewriters.removeAll { $0 == id }
    }

    /// Switches a built-in or custom deep-link app on or off. `known` is every id that exists.
    public mutating func setRewriter(id: String, enabled: Bool, known: [String]) throws {
        guard known.contains(id) else {
            throw ConfigEditError("There is no deep-link app \"\(id)\".")
        }
        enabledRewriters.removeAll { $0 == id }
        if enabled { enabledRewriters.append(id) }
    }
}

extension ConfigStore {
    /// Loads the file, applies `change`, validates and saves. Refuses when the file on disk is
    /// broken, since saving then would replace it with defaults plus the change.
    @discardableResult
    public static func edit(at url: URL = ConfigStore.defaultURL(), _ change: (inout Config) throws -> Void) throws -> Config {
        let store = ConfigStore(fileURL: url)
        if let error = store.lastError { throw error }
        var config = store.config
        try change(&config)
        try store.save(config)
        return config
    }
}
