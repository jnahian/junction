# <img src="docs/logo.png" alt="" width="40" align="absmiddle"> Junction

**A rule-based link router for macOS.** Junction sits as your default browser and routes every link you click to the right browser, browser profile, or native app, based on rules you define.

Open source (MIT) · GUI **and** a version-controllable JSON config file · CLI included · zero telemetry.

Website and docs: [junction.jnahian.me](https://junction.jnahian.me)

## Why

macOS allows exactly one default browser. If you juggle work and personal Chrome profiles, want Zoom links in the Zoom app instead of a tab, or want Terminal links in a different browser than Mail links, you need a router in between. Choosy is paid, Velja is closed source, Finicky has no GUI. Junction is the open-source option with a first-class GUI *and* a human-readable config file you can check into your dotfiles.

## How it works

1. Junction registers as your default browser (it's a menu bar app: no windows, no Dock icon).
2. Every clicked `http(s)` link goes through your ordered rule list; **first match wins**.
3. Rules match on URL wildcards (`*.atlassian.net/*`), regex, and/or the **source app** the click came from.
4. Actions: open in a browser, open in a specific **browser profile** (Chromium or Firefox), rewrite to a **native app deep link** (17 built in, including Zoom, Spotify, Slack, Figma, Notion, Teams, Discord, Linear, Telegram, WhatsApp, Apple Music), show a **picker**, or copy to clipboard.
5. Anything unmatched goes to your fallback — a browser, or the picker if you'd rather be asked every time. A link is never lost.

Hold **⌥ Option** while clicking any link to force the picker. Links sent to the picker while it is open collect in one list; choosing a browser opens all of them, and Copy Links copies them on separate lines. Esc or clicking away cancels the whole list.

## Config file

Rules live in `~/.config/junction/config.json` (respects `$XDG_CONFIG_HOME`). Edit them in the GUI or in your editor. The file is watched and hot-reloads with validation: invalid edits keep the last-good rules and show a menu bar warning. Comments and trailing commas are accepted on read; the GUI writes strict, stably-sorted JSON so git diffs stay clean.

```jsonc
{
  "version": 1,
  "fallback": { "app": "com.apple.Safari" },
  "stripTrackingParams": true,
  "rules": [
    {
      "name": "Work links → Chrome work profile",
      "match": { "patterns": ["*.atlassian.net/*", "app.clickup.com/*"] },
      "action": { "app": "com.google.Chrome", "profile": "Profile 1" }
    },
    {
      "name": "Zoom → native app",
      "match": { "patterns": ["*.zoom.us/j/*", "*.zoom.us/w/*"] },
      "action": { "deepLink": "zoom" }
    },
    {
      "name": "Personal → Firefox profile",
      "match": { "patterns": ["reddit.com/*", "news.ycombinator.com/*"] },
      "action": { "app": "org.mozilla.firefox", "profile": "personal" }
    },
    {
      "name": "Links from Terminal → Chrome",
      "match": { "sourceApps": ["com.googlecode.iterm2", "com.apple.Terminal"] },
      "action": { "app": "com.google.Chrome" }
    }
  ]
}
```

`profile` is a profile's *name*, as listed in **Settings → Browsers** (for Firefox, the one `firefox -P` takes). Chromium browsers also accept the profile *directory* (`Default`, `Profile 1`), but a directory can mean a different profile on another Mac, so the rule editor saves the name. Listing profiles needs **Full Disk Access**; without it, a Chromium profile still works if you type its directory into the config file, but a rule that uses a profile name, like any Firefox profile rule, falls back to your fallback browser. If a rule names a profile that doesn't exist on this Mac, the link degrades to your fallback browser rather than opening in the wrong one.

To sync across Macs, turn on **Sync rules across your Macs** under **Settings → General** on each one. Junction keeps a copy of `config.json` in the Junction folder in iCloud Drive. Each Mac still routes from its own file, so links keep working offline and the CLI is unchanged. If two Macs change the rules at once, the newest change wins and the other is saved as `config.backup.json`.

`app` can also be a Chrome web app (one installed with **Install page as app**), named by its bundle ID. The rule editor lists them under **Web apps**, or `osascript -e 'id of app "ClickUp"'` prints the ID, e.g. `com.google.Chrome.app.edcmabgkbicempmpgmniellhbjopafjh`. The link opens in the web app's own window. Junction looks up which profile the web app is installed in, which needs Full Disk Access like the profile list; without it, set `profile` on the rule in the config file. A link from a different site than the web app's goes to your fallback browser, because the web app would drop it and show its home page.

`fallback.app` is a browser bundle ID, or the special value `"picker"` to be asked with the picker on every unmatched link.

`picker` sets how the picker looks, and every field is optional: `"layout"` is `"vertical"` (the default list) or `"horizontal"` (a row that wraps), `"labels"` is `"name"` or `"none"` for icons only, and `"iconSize"` is 16–64 points (default 22). For example, `"picker": { "layout": "horizontal", "labels": "none", "iconSize": 40 }`. **Settings → Browsers → Picker appearance** edits the same values.

Pattern semantics: matched against `host/path`, scheme ignored unless written. `*` stays within a segment, `**` (or a trailing `*`) crosses segments, `*.example.com` includes the apex domain, bare `example.com` matches all subpaths. Host is case-insensitive, path case-sensitive, query ignored (use `regex` when the query matters).

## CLI

The app bundle ships a companion CLI (Homebrew links it automatically):

```sh
junction test "https://mycorp.atlassian.net/browse/X-1" --source com.tinyspeck.slackmacgap
junction open "https://example.com"
junction config path
junction config validate
junction rules list --json                 # rules in match order (positions start at 1)
junction rules add '{"name":"Figma","match":{"patterns":["*.figma.com/*"]},"action":{"app":"com.google.Chrome","profile":"Work"}}'
junction rules remove 3                    # also: set <n> '<json>', enable <n>, disable <n>
junction deeplinks list                    # also: add '<json>', remove <id>, enable <id>, disable <id>
```

`junction rules` and `junction deeplinks` take and print JSON in the config file's own shape (`-` reads it from standard input), so scripts and coding agents can manage Junction without opening Settings. A change that would leave the config invalid is refused with the reason. Saving rewrites the file as strict JSON, so comments are dropped.

The same reads and changes are available as Shortcuts actions (Get Rules, Add Rule, Turn Rule On or Off, Get Deep-Link Apps, Add Deep-Link App, …), for the Shortcuts app, Siri and Spotlight.

## Install

**Requirements:** macOS 13 Ventura or later. Builds are universal — Apple silicon and Intel.

Junction is not yet notarized by Apple (no Developer ID account yet), so macOS quarantines it and refuses the first launch. **Whichever way you install, clear the quarantine flag afterward:**

```sh
xattr -dr com.apple.quarantine /Applications/Junction.app
```

### Homebrew (recommended)

This repo is its own tap, so point Homebrew straight at it. The cask lives outside Homebrew's
official taps, so trust it before installing:

```sh
brew tap jnahian/junction https://github.com/jnahian/junction
brew trust --cask jnahian/junction/junction
brew install --cask junction
xattr -dr com.apple.quarantine /Applications/Junction.app
```

Homebrew also symlinks the bundled `junction` CLI onto your PATH.

### Manual DMG

1. Download `Junction.dmg` from the [latest release](https://github.com/jnahian/junction/releases/latest).
2. Open it and drag **Junction** into Applications.
3. Run the `xattr` command above (or **right-click Junction.app → Open → Open**).

With the manual install, link the CLI yourself if you want it:

```sh
ln -sf "/Applications/Junction.app/Contents/Helpers/junction" /usr/local/bin/junction
```

### First launch

Junction is a menu-bar app — no Dock icon, no window. It opens a short setup: choose what happens to unmatched links (ask with the picker, or a fallback browser), set Junction as your **default browser** (the one step it can't work without, since that's how it sees every clicked link), turn on **Full Disk Access** if you want to route to browser profiles (setup only asks when macOS is blocking it), and optionally automate your first links with starter suggestions. After that it lives in the menu bar; click the icon for recent links, settings, and updates.

### Updates

Junction checks for updates on its own via [Sparkle](https://sparkle-project.org), and you can trigger a check from the menu bar or **Settings → General → Updates**. Updates are EdDSA-signed, so the app only installs builds signed with the maintainer's key. Homebrew users can also `brew upgrade`; each release bumps the cask.

### Uninstall

```sh
brew uninstall --zap --cask junction     # Homebrew: also removes config + prefs
rm -rf /Applications/Junction.app        # manual install
```

Your rules live at `~/.config/junction/config.json` (honors `$XDG_CONFIG_HOME`); delete that too on a manual uninstall if you want a clean slate.

### From source

Requires macOS 13+ and Xcode 15+:

```sh
git clone https://github.com/jnahian/junction && cd junction
Scripts/bundle-app.sh
open dist/Junction.app
```

## Building & testing

```sh
swift test              # engine unit tests (also run on Linux CI)
swift build             # debug build of app + CLI
Scripts/bundle-app.sh   # assemble dist/Junction.app
Scripts/make-dmg.sh     # build the drag-to-Applications dist/Junction.dmg
```

Releases are cut locally, not by CI: `Scripts/release.sh` signs the DMG, generates the Sparkle appcast, publishes the GitHub release, and bumps the Homebrew cask. It needs the maintainer's signing key, so only the maintainer can publish.

The routing engine (`Sources/JunctionCore`) is a pure, UI-free Swift package: matchers, transforms, rewriters, and config I/O are fully unit-tested and have no AppKit dependency.

## Deep-link apps

Junction ships rewriters for common apps (Zoom, Spotify, Slack, Figma, Notion…), all off until you enable them in **Settings → Deep Links**.

Your app isn't in the list? Add it yourself — **Deep Links → Add App…** takes a name, the app's URL scheme, a regex for the web URL, and a template for the app URL, with a test field to check it before saving. It lands in `customRewriters` in your config and behaves exactly like a built-in (including as a `deepLink` rule action). Naming yours after a built-in replaces that built-in.

Capture only the part of the link the app needs: `^https?://linear\.app/([^?#]*)` → `linear://$1`. A catch-all `(.*)` also hands the app whatever query string or fragment a link carries, and links arrive from anywhere.

Rewriters are data, not code: [`Sources/JunctionCore/Resources/rewriters.json`](Sources/JunctionCore/Resources/rewriters.json). Contributing one for everyone is a JSON-only PR — see [CONTRIBUTING.md](CONTRIBUTING.md).

## Privacy

Zero telemetry, zero analytics. Junction makes exactly one kind of network request: the Sparkle update check against this repository's release feed. The links you route are never sent anywhere and never logged to disk; the recent-links list is in-memory, capped at 10, and cleared on quit. If you turn on iCloud sync, your config file (rules and settings, never links) is copied to your own iCloud Drive and macOS does the syncing. Full Disk Access is optional and only for browser profiles: Junction uses it to read each browser's list of profile names (Chromium's `Local State`, Firefox's `profiles.ini`), and which profile each Chrome web app is installed in, and nothing else.

Being the default browser is a high-trust position. That's the argument for open source, for CI that builds and tests every commit, and for updates that only install if they carry a valid EdDSA signature from the maintainer's key.

## Status & roadmap

MVP under active development. Explicitly planned for v1.1+: redirect/shortener unwrapping (opt-in), `mailto:` routing, time- and network-based conditions.

Firefox containers are an extension feature with no launch-flag equivalent, so they are unsupported; Firefox *profiles* are supported. Arc spaces have no public API and are documented as unsupported.

## License

MIT
