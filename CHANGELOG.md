# Changelog

Notes for each release. The section matching the app's version is shown in the
Sparkle update dialog, so write it for users, not for contributors.

The website renders this file directly (`web/src/lib/repo.js` parses it), so the
shape matters:

- A release heading is `## <version> — <YYYY-MM-DD>`.
- Every bullet starts with `Added:`, `Changed:`, or `Fixed:` — that marker drives
  the filter pills on the changelog page.

## Unreleased

- Added: Change rules and deep-link apps from the command line. `junction rules` lists, adds, replaces, removes, and turns rules on or off, and `junction deeplinks` does the same for deep-link apps, built in and your own. Rules and apps go in and out as JSON in the config file's own shape (`--json` to read them that way), so a script or a coding agent such as Claude Code can manage Junction without opening Settings. Every change is checked the way Settings checks it, and a change that would break the config is refused with the reason. Saving this way rewrites the config as plain JSON, so comments in the file are dropped, as they are when you save in Settings.
- Added: Shortcuts actions. Junction's rules and deep-link apps show up in the Shortcuts app, and through it in Siri and Spotlight: Get Rules, Add Rule, Remove Rule, Turn Rule On or Off, Get Deep-Link Apps, Add Deep-Link App, Remove Deep-Link App, and Turn Deep-Link App On or Off. The two Remove actions ask before they remove anything.
- Added: Describe a new rule in plain words. On macOS 26 or later with Apple Intelligence turned on, a new rule starts with a Describe the rule field: type something like "Open Figma links from Slack in Chrome, Work profile", click Fill In, and Junction fills in the sites, the apps the link is clicked in, the browser and the profile. It runs entirely on your Mac, and nothing you type leaves it. It only fills in the form: check the fields, try a link under Try it, and save as usual. If it names a browser, profile or app this Mac doesn't have, Junction leaves that field empty and tells you. On older macOS, or with Apple Intelligence off, the rule editor is unchanged.
- Added: Adding your own deep-link app takes two steps instead of four fields. In Settings → Deep Links → Add App…, click Choose App… and Junction reads the app's name and URL scheme from the app itself, then paste one web link and Junction writes the pattern and template for you. The draft assumes the app takes the same path as the website (`https://linear.app/acme/issue/ENG-1` becomes `linear://acme/issue/ENG-1`), so check it in the Test field, and edit the template if the app wants a different shape.

## 0.12.0 — 2026-11-10

- Changed: Settings now looks like System Settings, with a sidebar of sections beside the one you're in, in a window you can resize to give your rules more room. Rules are turned on and off with switches, and the + for a new rule is at the top of the window.
- Changed: On macOS 26 and later, the browser picker is Liquid Glass, like the rest of your Mac, and follows your Mac's transparency setting. Before, it kept the older frosted look, even after 0.11.2 brought Liquid Glass to the rest of Junction.
- Fixed: If your config file is a link to a file that isn't there yet when Junction starts (dotfiles still syncing at login, for example), Junction now picks up your rules even when the file shows up while Junction is still starting. Before, it could miss that moment and keep the menu-bar warning and the default rules until you next edited the file.

## 0.11.2 — 2026-11-10

- Fixed: On macOS 26 and later, Junction has the same look as the rest of your Mac (Liquid Glass) again. Versions 0.9.0 to 0.11.1 were built in a way that marked them as made for macOS 13, so macOS showed them in the older style. If Junction started looking out of place next to your other apps after 0.9.0, this is why.

## 0.11.1 — 2026-11-03

- Fixed: Helium profiles now show up in Settings → Browsers, the rule editor, and the picker, and a rule can open links in a specific Helium profile. Before, Helium listed no profiles, and a profile typed into the config was ignored, so links opened in whichever Helium window was last used.
- Fixed: Full Disk Access no longer stops working when Junction updates. Before, each update quietly cut Junction off from your browser profile lists while System Settings still showed it switched on, so profiles disappeared from Settings and the rule editor kept asking for access. This update needs one last reset: in System Settings → Privacy & Security → Full Disk Access, select Junction, remove it with −, and add it again. Later updates keep it.

## 0.11.0 — 2026-11-02

- Added: Sync your rules across Macs with iCloud. Turn it on under Settings → General on each Mac, and Junction keeps a copy of your config in the Junction folder in iCloud Drive. Each Mac still routes from its own file, so links keep working offline. If two Macs change the rules at once, the newest change wins and the other is saved as `config.backup.json`.
- Changed: The rule editor now saves a Chrome, Edge, or Brave profile by its name instead of its folder (`Work`, not `Profile 1`), because the same folder can be a different person's profile on another Mac. Rules that name a folder keep working.
- Fixed: A rule naming a Chrome, Edge, or Brave profile that doesn't exist on this Mac now opens the link in your fallback browser and tells you, instead of launching the browser with a profile it doesn't have.
- Fixed: Saving in Settings no longer breaks a symlinked config. If your `config.json` was a link into a dotfiles folder, the first change replaced the link with a plain file and your dotfiles copy silently stopped updating.
- Fixed: A config symlink pointing at a missing file now shows the menu-bar warning and leaves the link alone, instead of quietly running on default rules.

## 0.10.0 — 2026-10-26

- Added: Rules can open links in a Chrome web app — one installed with Install page as app, like ClickUp or Google Chat — in its own window. Pick it under Web apps in the rule editor's Browser menu. If a rule pointing at a web app opened it on its home page instead of the link, this is why. A link from a different site than the web app's goes to your fallback browser, because the web app would drop it.

## 0.9.0 — 2026-09-27

- Added: A Rules submenu in the menu bar lists your rules in match order. Click one to turn it off or on without opening Settings, or choose Edit Rules… to jump to the Rules pane.
- Added: The browser picker can lay out as a horizontal row instead of a vertical list, show icons without names, and use a larger or smaller icon size. Set it under Settings → Browsers → Picker appearance. In the row layout, ←/→ move between choices and ↑/↓ jump a row. The picker names the highlighted choice above the icons, so profiles of the same browser stay distinguishable.
- Fixed: When macOS blocks Junction from reading your browsers' profile lists, Junction now says so instead of showing no profiles. Settings → Browsers, the rule editor and the welcome tour explain that Junction needs Full Disk Access, with a button that opens the right page in System Settings and a Check Again button for after you turn it on.
- Changed: Google Chrome for Testing, the automation build that Playwright and Puppeteer install, no longer shows up as a browser in rules, the picker, or Settings → Browsers.

## 0.8.3 — 2026-09-07

- Fixed: Links sent to the browser picker while it is open now stay together in one list. Each new link used to replace the last, so clicking three links in a row left you choosing a browser for only the third. Pick a browser to open the whole list at once, or copy it with one link per line.
- Fixed: A link that arrives while your chosen browser is still starting up no longer disappears. The picker that surfaced it was being dismissed by the browser coming forward, taking the link with it — it now waits until you answer it.
- Fixed: The picker stays on screen when the browser list is long, scrolling the list instead of growing past the top of the display.

## 0.8.2 — 2026-09-02

- Fixed: The picker closes when you click away from it. It stayed floating on top of every app until you picked a browser or pressed Esc, so a link you'd changed your mind about left a panel you had to go back and dismiss.

## 0.8.1 — 2026-08-03

- Fixed: ClickUp task links copied from your browser's address bar now open the right task in the ClickUp app. A link like `app.clickup.com/t/9018159683/DEV-1234` — the form ClickUp uses once Custom Task IDs are on — opened ClickUp on whatever screen it was last showing, because Junction read the workspace ID as the task. Short shared links (`app.clickup.com/t/86cxk2m1q`) were unaffected, so it looked random.
- Fixed: A link to a song in Apple Music opens that song instead of its album. Junction dropped the part of the address that names the track.
- Fixed: GitHub's own pages no longer open in GitHub Desktop. `github.com/settings/…`, `/orgs/…`, `/features/…`, `/sponsors/…`, `/topics/…` and `/users/…` look like `owner/repo`, so with the GitHub Desktop deep link on they asked it to open a repository that doesn't exist. They go to your browser now.
- Fixed: Linear's marketing, docs and blog pages no longer open in the Linear app. Only workspace links (issues, projects, teams, views, your inbox) deep link now; `linear.app/pricing` and `linear.app/docs/…` open in the browser where they belong.
- Fixed: Microsoft Teams links on the new `teams.cloud.microsoft` and `teams.live.com` addresses open the Teams app. Only the old `teams.microsoft.com` was recognized.
- Fixed: Telegram links to a single post open at that post rather than at the bottom of the channel.
- Fixed: Todoist task links open in the app whether or not the address starts with `app.`. Only `app.todoist.com` was recognized.
- Fixed: Discord links on the old `discordapp.com` address open in the Discord app.
- Fixed: A ClickUp doc link with a trailing slash opens the doc instead of falling back to the browser.

## 0.8.0 — 2026-08-01

- Added: App Store links open in App Store.app instead of the web preview page. Turn it on in Settings → Deep Links. Note that `apps.apple.com` serves iPhone and iPad apps from the same kind of link, and there's no way to tell from the link itself — an iOS-only app will open the Mac App Store to a "not available on macOS" page, where the website would have shown you the iPhone listing. Leave it off if you follow a lot of iOS app links.

## 0.7.3 — 2026-07-21

- Changed: Adding a Slack workspace in Settings → Deep Links now takes one field, not two — type the workspace or paste any Slack link and Junction reads the team ID from the Slack app you're signed into. Hunting for the ID by hand was the old way, and the field that wanted it wasn't even editable, so Add appeared to do nothing and Slack links kept opening in the browser.

## 0.7.2 — 2026-07-20

- Fixed: Junction only registers itself as a login item when it's in /Applications, and a copy running from elsewhere now removes its own stale login-item registration on launch. Previously a stray copy could add a duplicate "Launch at login" entry — and a loose build could even open a Terminal window at every startup.

## 0.7.1 — 2026-07-20

- Fixed: Figma links now open the Figma app at the exact frame you linked to. The node in the address (the `?node-id=…` part) was being dropped, so the app opened the file but stayed on whatever was last on screen instead of the frame you meant.

## 0.7.0 — 2026-07-16

- Added: "Ask every time" as the fallback — Junction shows the picker for any link no rule handles, instead of silently opening a browser. Choose it in Settings → Browsers or the welcome tour, where it's now the suggested default. In the config file it's `"fallback": { "app": "picker" }`.
- Added: Hide browsers or profiles you never use from the picker, with the new checkboxes in Settings → Browsers.
- Added: The welcome tour offers "Launch Junction at login" alongside the default-browser step.
- Changed: The welcome tour's starter suggestions no longer assume Chrome — you pick the browser for the work and terminal suggestions. Zoom and Spotify now switch on the matching deep link (Settings → Deep Links) instead of adding a duplicate rule.
- Added: The welcome tour ends with a "You're all set" page that shows the menu-bar icon and can send a test link through your new setup, so you can watch Junction work before the window closes.
- Changed: Pressing Esc in the picker now just closes it. It used to open the link in your fallback browser, so there was no way to dismiss the picker without opening something.
- Added: The picker has a visible "Copy Link" button — ⌘C still works too.
- Added: Copying a link to the clipboard (from the picker or a clipboard rule) now shows a brief "Link copied" confirmation. Before, a clipboard rule looked like nothing happened.

## 0.6.0 — 2026-07-14

- Added: ClickUp doc links open in the ClickUp app. Turn on "ClickUp (docs)" in Settings → Deep Links. Only task links were recognized before, so docs still opened in the browser.
- Fixed: Figma FigJam boards, Slides and prototype links now open in the Figma app — previously only design files did. They open the file in the editor; a prototype does not start in presentation mode.
- Fixed: Spotify links shared from a non-English app now open in Spotify. They carry a language prefix in the address that Junction did not recognize.
- Fixed: Notion links on its new app.notion.com address open in the Notion app, alongside the old notion.so ones.

## 0.5.1 — 2026-07-14

- Fixed: Junction now launches on Macs other than the one it was built on. 0.5.0 crashed on startup for everyone else — it looked for its icon and starter rules in a folder that only existed on the developer's machine, and gave up when it wasn't there. If 0.5.0 did nothing when you opened it, this is why.
- Fixed: Intel Macs are supported again. Previous builds only contained Apple-silicon code, so they could not start on an Intel Mac at all.

## 0.5.0 — 2026-07-13

- Added: Add your own deep-link apps. Settings → Deep Links → "Add App…" takes the app's URL scheme, a pattern for the web link, and a template for the app link, with a test field to try it before saving. Your apps sit alongside the built-in ones, work as a rule's deep-link action, and can replace a built-in by using the same name.

## 0.4.3 — 2026-07-13

- Fixed: Double-clicking a local .html file works again. Making Junction your default browser also hands it your HTML files, and it was quietly dropping them; they now open in your fallback browser.

## 0.4.2 — 2026-07-13

- Changed: New updates announce themselves quietly: the menu bar icon gets a dot and the menu offers "Update to …" instead of an update window appearing behind your other apps.

## 0.4.1 — 2026-07-12

- Fixed: Slack deep links now open the right channel and message. They need a team ID, which Slack permalinks don't carry, so map your workspaces in Settings → Deep Links; unmapped ones open in the browser as before.
- Changed: Recent links moved into their own submenu, so the menu bar stays short.

## 0.4.0 — 2026-07-12

- Added: Keyboard shortcuts now work: Cut/Copy/Paste/Select All in every Settings field, and ⌘W to close a window.
- Added: Settings opens on General, and a new About tab shows the version, credits, and a link to report an issue.
- Changed: The onboarding welcome screen shows the real app icon.

## 0.3.0 — 2026-07-12

- Added: Route links to a specific Firefox profile.
- Changed: Onboarding no longer offers starter rules for apps you don't have installed, and remembers your fallback pick when you step back.
- Changed: Ships as a styled DMG installer.

## 0.2.0 — 2026-07-10

- Added: Automatic updates via Sparkle.

## 0.1.1 — 2026-07-10

- Fixed: Fixes to the Homebrew cask install.

## 0.1.0 — 2026-07-10

- Added: First release: rule-based link routing, browser picker, deep links, transforms.
