#if canImport(AppKit)
import AppKit
import Foundation
import JunctionCore
import JunctionMacKit
import SwiftUI
import UniformTypeIdentifiers

/// Editor sheet for a user-defined deep-link app (a custom rewriter), with a live preview
/// of what the entered URL rewrites to.
struct RewriterEditor: View {
    @ObservedObject var state: AppState
    /// nil when adding.
    let original: Rewriter?
    let onSave: (Rewriter) -> Void
    let onCancel: () -> Void

    @State private var name: String
    @State private var scheme: String
    @State private var patternsText: String
    @State private var template: String
    @State private var testURL = ""
    /// Schemes the app picked with Choose App… declares; nil until one is picked.
    @State private var appSchemes: [String]?
    @State private var exampleLink = ""
    /// What the example link last filled in, so a hand-edited pattern or template is never overwritten.
    @State private var generated: (pattern: String, template: String)?

    init(state: AppState, original: Rewriter?, onSave: @escaping (Rewriter) -> Void, onCancel: @escaping () -> Void) {
        self.state = state
        self.original = original
        self.onSave = onSave
        self.onCancel = onCancel
        _name = State(initialValue: original?.name ?? "")
        _scheme = State(initialValue: original?.scheme ?? "")
        _patternsText = State(initialValue: (original?.patterns ?? []).joined(separator: "\n"))
        _template = State(initialValue: original?.template ?? "")
    }

    private var patterns: [String] {
        patternsText.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private var badPatterns: [String] {
        patterns.filter { (try? NSRegularExpression(pattern: $0)) == nil }
    }

    /// Stable across edits: renaming an existing app keeps its id, so `enabledRewriters`
    /// and any `deepLink` rule pointing at it don't break.
    private var id: String { original?.id ?? Self.slug(name) }

    private var built: Rewriter {
        Rewriter(id: id, name: name.trimmingCharacters(in: .whitespaces), patterns: patterns,
                 template: template.trimmingCharacters(in: .whitespaces),
                 scheme: scheme.trimmingCharacters(in: .whitespaces))
    }

    private var nameTaken: Bool {
        original == nil && state.config.customRewriters.contains { $0.id == id }
    }

    private var canSave: Bool {
        !id.isEmpty && !built.name.isEmpty && !built.scheme.isEmpty && !built.template.isEmpty
            && !patterns.isEmpty && badPatterns.isEmpty && !nameTaken
    }

    var body: some View {
        Form {
            Section {
                Button("Choose App…", action: chooseApp)
                TextField("Name", text: $name)
                if nameTaken {
                    Text("You already have an app named \(built.name).")
                        .font(.caption).foregroundStyle(.red)
                }
                if !built.name.isEmpty, id.isEmpty {
                    Text("The name needs at least one letter or number.")
                        .font(.caption).foregroundStyle(.red)
                }
                TextField("URL scheme", text: $scheme, prompt: Text("e.g. linear"))
                    .font(.body.monospaced())
                if let appSchemes {
                    if appSchemes.isEmpty {
                        Text("That app doesn't declare a URL scheme, so links can't be handed to it.")
                            .font(.caption).foregroundStyle(.orange)
                    } else if appSchemes.count > 1 {
                        Picker("The app's schemes", selection: $scheme) {
                            ForEach(appSchemes, id: \.self) { Text($0).tag($0) }
                        }
                    }
                }
                if !built.scheme.isEmpty, !BrowserDiscovery.isSchemeHandled(built.scheme) {
                    Text("No installed app handles \(built.scheme):// — links will fall back to the browser.")
                        .font(.caption).foregroundStyle(.orange)
                }
            } header: {
                Text("The app")
            } footer: {
                Text("The scheme is how macOS finds the app. It is the part before :// in a link the app itself can open. Choose App… reads it from the app.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section {
                TextField("https://…", text: $exampleLink)
                    .onChange(of: exampleLink) { _ in fillFromLink() }
                    .onChange(of: scheme) { _ in fillFromLink() }
            } header: {
                Text("A web link the app should open")
            } footer: {
                Text("Paste one and Junction writes the pattern and template below, unless you've written your own. It assumes the app takes the same path as the website. Check the result under Test.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section {
                TextEditor(text: $patternsText)
                    .font(.body.monospaced())
                    .frame(height: 70)
                    .roundedTextBox()
                if let bad = badPatterns.first {
                    Text("Invalid regex: \(bad)").font(.caption).foregroundStyle(.red)
                }
            } header: {
                Text("Web URL patterns (regex, one per line)")
            } footer: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Matched against the whole URL. Round brackets capture text for the template.")
                    Text(verbatim: "e.g. ^https?://linear\\.app/([^?#]*) captures the path, so the template linear://$1 turns https://linear.app/acme/issue/ENG-1 into linear://acme/issue/ENG-1")
                    Text("Capture only the part of the link the app needs. A catch-all like (.*) also hands the app whatever ?query or #fragment a link carries, and anyone can send you a link.")
                }
                .font(.caption).foregroundStyle(.secondary)
            }

            Section {
                TextField("Template", text: $template, prompt: Text("e.g. linear://$1"))
                    .font(.body.monospaced())
            } header: {
                Text("App URL template")
            } footer: {
                Text("$1…$9 insert the captures from the matching pattern.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Test") {
                TextField("https://…", text: $testURL)
                if let url = URL(string: testURL), !testURL.isEmpty {
                    if let out = built.rewrite(url, lookup: state.config.slackTeams) {
                        Text(out.absoluteString)
                            .font(.caption.monospaced()).foregroundStyle(.green)
                            .textSelection(.enabled)
                    } else {
                        Text("No pattern matches — this link would open in the browser.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", action: onCancel)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { onSave(built) }
                    .disabled(!canSave)
            }
        }
        .frame(width: 520, height: 620)
        .capsuleButtons()
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let types = Bundle(url: url)?.infoDictionary?["CFBundleURLTypes"] as? [[String: Any]] ?? []
        let web: Set = ["http", "https", "file"]
        var schemes: [String] = []
        for scheme in types.flatMap({ $0["CFBundleURLSchemes"] as? [String] ?? [] })
        where !web.contains(scheme.lowercased()) && !schemes.contains(scheme) {
            schemes.append(scheme)
        }
        appSchemes = schemes
        if name.isEmpty { name = url.deletingPathExtension().lastPathComponent }
        if let first = schemes.first { scheme = first }
    }

    private func fillFromLink() {
        let link = exampleLink.trimmingCharacters(in: .whitespaces)
        guard let url = URL(string: link), let draft = Rewriter.draft(for: url, scheme: built.scheme) else { return }
        guard patternsText.isEmpty || patternsText == generated?.pattern,
              template.isEmpty || template == generated?.template else { return }
        patternsText = draft.pattern
        template = draft.template
        testURL = link
        generated = draft
    }

    /// "Linear Issues" → "linear-issues". Naming a custom app after a built-in shadows it.
    nonisolated static func slug(_ s: String) -> String {
        let mapped = s.lowercased().map { $0.isLetter || $0.isNumber ? $0 : "-" }
        return String(mapped).split(separator: "-").joined(separator: "-")
    }
}
#endif
