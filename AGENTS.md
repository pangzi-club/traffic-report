# AGENTS.md

Guidance for AI coding agents working in this repository.

## What this is

A SwiftUI macOS desktop app built with SwiftPM only — there is no
`.xcodeproj`. Targets macOS 14+ with Swift tools 5.9. It renders website
traffic reports that a coding agent writes as
[json-render](https://github.com/vercel-labs/json-render) specs and pushes
through the agent CLI; the reports live in a sidebar and render natively with
json-render's native catalog. Started from the swiftui-starter template
(`TEMPLATE.md`); the file-browser demo code was replaced.

Dependencies: `msp` (agent bridge) and `json-render` ≥ 0.24.0
(`JSONRenderCore`, `JSONRenderSwiftUI`, `JSONRenderCatalog`). The report
format is json-render's; do not invent props or components —
`ReportCatalog` declares the vocabulary the app accepts, and
`ReportCatalogTests` keeps it in step with `NativeCatalog`.

The package has two targets: a **library** (`TrafficReport`, all the views,
models, stores and helpers) and a thin **executable** (`TrafficReportApp`, just
the `@main` entry point). Splitting them lets Xcode Previews work — open
`Package.swift` in Xcode and preview with the library scheme; previews require
a library product, not a command-line tool. Previews that need sample file
system data use `PreviewFixtures` (DEBUG-only, under the temporary directory)
instead of a developer's home path.

The binary also answers an agent CLI (`trafficreportctl`) that drives the running app
over a Unix socket, and ships a bundled skill that can be installed from
Settings › Agent. See **CLI** below.

## Commands

`make help` lists everything. The ones that matter:

- `make dev` — debug build and run (`swift run`)
- `make test` — run the test suite (`swift test`)
- `make check-l10n` — verify both `Localizable.strings` files have the same keys
- `make build` — release build
- `make app` — assemble the universal `build/<Display Name>.app`
  (unsandboxed, Developer ID when the keychain has one, otherwise ad-hoc);
  `ARCHS` overrides, e.g. `ARCHS=arm64 make app` for a thin host bundle or
  `ARCHS="arm64 x86_64" make app` for one bundle per architecture
  (`build/<Display Name>-<arch>.app`)
- `make install` — assemble the universal bundle (`ARCHS=universal`, a single
  lipo-merged `build/<Display Name>.app`), then replace
  `/Applications/<Display Name>.app` with it; quit the running copy first (see
  the code-signature `SIGKILL` gotcha below). The process is named after the
  executable target (`pkill -x TrafficReportApp`), not the display name — and
  `trafficreportctl` keeps talking to whichever instance is still running.
- `make mas` — assemble the sandboxed universal App Store build and
  `build/<Display Name>-<version>-<build>.pkg` (Apple Distribution;
  `PROVISION_PROFILE` embeds a TestFlight profile)
- `make launch` — assemble and open `build/<Display Name>-Dev-<arch>.app` for
  the host architecture, with bundle ID `<bundleID>.dev` and its own TCC grants
  and UserDefaults
- `make rename NEW=MyApp ID=com.me.MyApp` — full template rename (see below)
- `make template-diff SOURCE=/path/to/swiftui-starter` — show drift in
  template-managed files (see `TEMPLATE.md`)

## Rules of the codebase

- **`AppInfo.swift` is the single source of truth** for display name, bundle ID,
  version, build number, CLI command and skill name. `Scripts/make-app.sh`,
  `Scripts/rename.sh` and the Makefile parse it with sed, and the
  target/binary name is derived from `Package.swift`. Never hardcode the app
  name, bundle ID, command or skill names anywhere else, and keep the
  constants as plain single-line string literals — scripts parse them.
- **All user-facing strings go through `l10n()` / `l10nString()`** with the
  English key as the lookup key. Every new key must be added to BOTH
  `Resources/en.lproj/Localizable.strings` and
  `Resources/zh-Hans.lproj/Localizable.strings` in the same change. No
  hardcoded UI strings in views. Run `make check-l10n` after touching either
  file — it reports missing and duplicate keys.
- **Docs**: code, comments and `README.md` in English; `README.ZH.md` is the
  Chinese mirror — update both together. `docs/ui-testing.md` is the AX +
  `screencapture` + CGEvent playbook for verifying the assembled `.app`:
  window frame restoration, the settings window, focus rings, empty states,
  dark mode and localization.
- **Logging** goes through `Log` (`Log.swift`) — never `print`. Every call
  writes unified logging (subsystem = `AppInfo.bundleID`) and mirrors to
  `Library/Logs/<displayName>/app.log` (rotated to `app.log.1` at 2 MB per
  launch) — the real `~/Library/Logs/...` for `swift run`, the container's
  `~/Library/Containers/<bundleID>/Data/Library/Logs/...` for the sandboxed
  .app. `Log.bootstrap()` runs from the `@main` initializer and records the
  bundle, sandbox and log paths. Use the matching category (`app`, `reports`,
  `window`), and log the underlying error before mapping it to a user-facing
  failure. Stream it with
  `/usr/bin/log stream --predicate 'subsystem == "<bundleID>"' --level debug`
  (the `/usr/bin/` prefix dodges zsh's builtin `log`). Crash reports come from
  macOS: `~/Library/Logs/DiagnosticReports/<executable target>-*.ips`.
- **Tests** use Swift Testing (`import Testing`, `@Test`, `#expect`) and live
  in `Tests/TrafficReportTests/`. Add tests for new logic in `Models.swift`,
  stores, and helpers; views don't need snapshot tests in this template.
  Suites that share a UserDefaults key are `@Suite(.serialized)` — keep that
  when adding UserDefaults-touching tests, Swift Testing runs in parallel.
  File-system tests build their fixtures under
  `FileManager.temporaryDirectory`; never touch the real home directory.
  `LocalizationTests` also checks key parity, empty values and every enum
  label key, so a new label that is not in both catalogs fails `swift test`.
  The agent suites are `AgentProtocolTests`, `AgentRequestHandlerTests`,
  `AgentSkillLinkTests`, `CommandLineInterfaceTests` and
  `AgentSocketTests`; the last binds a real Unix socket, which the Codex
  sandbox refuses (`bind` → `EPERM`): run `swift test` outside the sandbox
  for it.
- **State** lives in `ObservableObject` stores injected via
  `.environmentObject`: `SettingsStore` (theme, language, UserDefaults),
  `ReportStore` (the report list) and `NavigationStore` (sidebar selection).
  They are owned by `TrafficReportApp` so the agent request handler can keep
  using them while the main window is closed. `ReportStore` keeps every
  report as one JSON file under
  `Application Support/<display name>/Reports/<uuid>.json` (ISO 8601 dates)
  and reloads them newest-first on launch; unreadable files are dropped with
  a log line. A report stores the document as pushed (spec JSON or JSONL
  patches) and is compiled on read by `ReportDocument`, so the store never
  holds a derived spec. Window
  geometry is owned by SwiftUI/NSWindow restoration:
  `.defaultSize(1080×720)` and `.defaultPosition(.center)` apply on first
  launch, and the system restores the frame on later launches. Do not add a
  second frame store in UserDefaults.
- **Settings is a separate window**, not a page inside the main window: a
  standard SwiftUI `Settings` scene (singleton, fixed to its content size,
  centered, opened from the App menu with ⌘,). The App menu is the single
  entry point; do not add an in-window settings button. The scene opens only
  on demand and is not restored at launch. `openSettings` is available on
  macOS 14 if a fork adds a programmatic opener. The standard menu item and
  window title follow the system language, not the in-app language override.
  Inside the window, a left category rail (`General`, `Agent`) mirrors the
  main sidebar's quiet selected-row style; `General` holds theme and
  language, `Agent` holds the one-click Install / Reinstall / Remove card
  for the bundled skill.
- **Access control**: the library target (`Sources/TrafficReport/`) must mark
  types and members `public` when the executable target
  (`Sources/TrafficReportApp/`) uses them. Protocol requirements (`body`, …) on
  public types must also be `public`.

## CLI

The binary doubles as the agent CLI `trafficreportctl`, handled before any GUI setup
(`AgentCLI.shared.handleIfNeeded()` in `TrafficReportApp.swift`). The
transport, the JSON-RPC 2.0 wire, the skill link and the built-in
`help`/`skill`/`version`/`doctor` come from the
[`MSP`](https://github.com/pangzi-club/msp) package; the app only adds a
registry of commands (`Agent/AgentCLI.swift`) that drives parsing and the
`skill` guide, and everything else is executed by the **running app** over
a Unix socket. The bundled skill
(`Sources/TrafficReport/AgentSkill/traffic-report/`) is a thin shell that
defers to `trafficreportctl skill`.

- Add a command = add a `Command` to `AgentCLI.appCommands`, an
  `AgentMethod` case, a reply in `AgentCommands` and a case in
  `AgentRequestHandler`; `help` and `skill` update themselves. Never
  hand-write guide text elsewhere; `{cli}` in guide prose is the command name.
- The app's part of the wire is `Agent/AgentProtocol.swift`: `method` is the
  CLI command name (`snapshot`, `reports`, `catalog`, `push`, `append`,
  `finish`, `open`, `remove`, …) plus `ping`, `params` is
  `{report, title, site, text, theme}`, and the app's own refusals are
  `-32002…-32005` with `data.reason` and `data.candidates` (`not-permitted`
  is MSP's): `unknown-report`, `ambiguous-report`, `invalid-document`,
  `wrong-format`. Every method is served by `AgentRequestHandler` on the main
  actor with closures the app installs from the main scene's `.onAppear`,
  over the app-owned `ReportStore`, `NavigationStore` and `SettingsStore` —
  so requests still work while the main window is closed. `push` carries the
  whole document in `params.text` (the CLI reads the file or stdin), so a
  report is bounded by the socket's 4 MB line; the skill tells agents to
  aggregate. Protocol-level errors (parse, unknown method,
  bad params) are answered by MSP's listener on its own queue without
  touching main.
- `select` never pulls focus — it only reopens a closed window; `show` is
  what brings the app forward. The client launches a missing app with
  `open -g` for the same reason.
- Every CLI call pings first (5 s) and refuses a listener on another protocol
  major, or one that stays silent. Quickest probe from a shell:
  `printf '{"jsonrpc":"2.0","id":1,"method":"ping"}\n' | socat - UNIX-CONNECT:"$HOME/Library/Application Support/TrafficReport/agent.sock"`.
- From a .app, launch links `~/.local/bin/trafficreportctl` (only if `~/.local/bin`
  exists, never over a regular file). The bundled skill is **not** linked at
  launch: the user installs and removes it from Settings › Agent
  (`AgentSkillLink.install(for: .app, in: .module)` from MSP replaces whatever sits at
  `~/.agents/skills/traffic-report`, `remove` deletes it without following
  the link; `state(for:in:)` is read from the path each time and drives the row's
  Installed / Not Installed / Needs Update badge). The same card shows the
  prompt to type in an agent. Bare `swift run` can link neither.
- The socket directory follows the bundle's `CFBundleName`, so a `DEV=1`
  build (`TrafficReport-Dev`) gets its own
  `Application Support/TrafficReport-Dev/agent.sock`; a bare binary gets
  `agent-bare.sock` beside the .app socket and its own UserDefaults domain.
  Tests: `CommandLineInterfaceTests`, `AgentSkillTests`,
  `AgentRequestHandlerTests`, `AgentSocketTests` (the wire itself is tested
  in MSP).
  The command and skill links keep the same names, so whichever build was
  launched last owns them.
- Tests: `CommandLineInterfaceTests`, `AgentProtocolTests`,
  `AgentRequestHandlerTests`, `AgentSkillLinkTests`, `AgentSocketTests`.

## Sandbox and distribution

- Local and Developer ID builds (`make app`, `make launch`, `swift run`) are
  **not sandboxed**. `make app` signs with `Scripts/App.entitlements`, which is
  empty by default; add local or hardened-runtime entitlements there.
- The App Store build (`make mas`) signs with
  `Scripts/App.sandbox.entitlements`: App Sandbox, user-selected read-write
  and app-scoped bookmarks. The script refuses to package without App Sandbox.
  Add an entitlement only when a feature requires one — App Review sees all
  of them.
- The sandbox (MAS build only) moves Application Support, Caches, Logs and
  UserDefaults into `~/Library/Containers/<bundleID>/Data`; user-selected
  files stay where they are. Test sandbox behavior with the `make mas` build:
  `make app`, `make launch` and `swift run` read normal paths and will happily
  access files the App Store build rejects.
- `AppInfo.build` is the App Store build number: bump it for every upload
  (`CFBundleVersion`); `CFBundleShortVersionString` comes from `version`.
  `LSMinimumSystemVersion` is parsed from `Package.swift`.
- `Sources/*/Resources/PrivacyInfo.xcprivacy` declares the required-reason APIs
  (UserDefaults `CA92.1`; file timestamps `DDA9.1` / `3B52.1` / `C617.1`).
  Update it whenever a new required-reason API appears; `make-app.sh` copies it
  to the app's top-level `Contents/Resources`.
- **Dev builds use a separate identity**: `DEV=1` (what `make launch` runs)
  appends `.dev` to the bundle ID and `-Dev` to the display name. TCC grants
  and UserDefaults are keyed by bundle ID (and the sandbox container, when
  sandboxed), so the dev build keeps its own state instead of colliding with
  the shipping build. `DEV=1` and `MAS=1` are mutually exclusive.
- `make mas` signs with Apple Distribution and emits a `.pkg` for Transporter.
  A normal App Store submission does not need a provisioning profile — App
  Sandbox entitlements are unrestricted — but TestFlight does; pass
  `PROVISION_PROFILE=...` to embed one. Notarization is only for Developer ID
  distribution, not the App Store.
- TCC grants are keyed to the signing identity, so switching between Developer
  ID, Apple Distribution (`make mas`) and ad-hoc resets them. Test on a clean
  account with `tccutil reset ScreenCapture <bundleID>` (or the matching
  service) after re-signing.

## Gotchas

- `swift run` executes a bare binary, so Launch Services treats it as a
  background process: **no Dock icon and no menu bar**. That is expected; use
  `make launch` for the real app experience.
- SwiftPM **lowercases `.lproj` directory names** in the built resource bundle
  and `Bundle` lookup is case-sensitive, so the stock matching never finds
  `zh-hans.lproj` for a `zh-Hans` user. `L10n.swift` resolves the language
  against the Settings override (if one is stored) and
  `Locale.preferredLanguages`, and loads the explicit `en` or `zh-Hans`
  `.lproj` bundle — asking the multi-localization module bundle would fall
  back to the system language and ignore an English override on a Chinese
  system. Do not replace this with `Bundle.localizedString` or
  `String(localized:)`. The UI language is fixed at launch (strings are baked
  into views when they are built), so the language setting applies on relaunch.
- The **NavigationSplitView sidebar toggle** is replaced: hide the system
  control with `.toolbar(removing: .sidebarToggle)` and provide a custom
  toolbar button with `.focusEffectDisabled()`. The system toggle keeps a
  focus ring that SwiftUI cannot clear; the custom button must not introduce
  a new one. Apply the removal to the sidebar column's content — placing it
  on the split view or the detail column leaves the system toggle visible.
- SwiftUI window restoration keys the saved frame by the scene's explicit id,
  or by its content type when no id is given: the main `Window("", id: "main")`
  saves as `NSWindow Frame main` in the app's UserDefaults (the old
  `WindowGroup(id:)` scene keyed by content type, whose mangled name could
  contain a per-launch runtime address). Keep every top-level scene wrapper
  non-private: a private type mangles to a name containing a runtime address,
  so the autosave key changes every launch and the frame is never restored.
  Changing the scene type or id also abandons the saved frame once.
- On macOS 14/15 the default `applicationShouldHandleReopen` handling re-shows
  a closed window on its own, and `openWindow(id:)` on a `WindowGroup` always
  creates a *new* instance — combining them produced two windows per Dock
  click. The main scene is therefore a `Window("", id: "main")`, a single
  unique instance: the system restore and the environment's `openWindow`
  action both resolve to the same window, so the race is structural, not
  timing-based. The `AppDelegate` adaptor in `TrafficReportApp.swift` returns
  `true` to let the system restore, and only after a 0.6 s single-flight delay
  (which absorbs the second event of a double click) calls `openWindow` when
  no visible main window exists — that fallback only fires on older systems.
  The root view hands `openWindow` to the delegate from `.onAppear`, because
  the action is reachable only from inside a scene. A fork that genuinely
  needs multiple windows must instead reuse an existing window in the reopen
  handler (`makeKeyAndOrderFront`) and never create one; do not go back to
  `WindowGroup` for the main scene.
- Test frame restoration on the assembled `.app` (`make launch` / `make app`).
  An unbundled `swift run` binary has no bundle identity for system
  restoration, so it does not provide a meaningful frame-persistence check.
- SwiftUI `@FocusState` does not move first responder into a toolbar
  `TextField` on macOS. Wrap an `NSSearchField` in an `NSViewRepresentable`
  and call `makeFirstResponder` whenever its focus token changes; have the
  ⌘F menu item post a notification that bumps that token.
- Ad-hoc re-signing changes the code identity macOS associates with TCC
  decisions, so a rebuild may re-prompt for protected-folder access even if it
  was already granted. `make app` prefers Developer ID, whose grants survive
  rebuilds; `make launch` uses the separate `.dev` identity. Do not work around
  a TCC prompt by disabling checks.
- With `--arch`, SwiftPM puts products outside `.build/release` in a
  toolchain-specific products directory (older toolchains use
  `.build/apple/Products/Release`). Ask `swift build … --show-bin-path` instead
  of hardcoding the path. Single-arch builds can reuse one output directory, so
  `make-app.sh` packages each architecture before starting the next build.
- Rebuilding while an instance is running replaces the executable on disk;
  macOS can then kill that instance with `SIGKILL (Code Signature Invalid)`
  when it next faults in the changed code pages (often during quit). That is
  not an app crash — quit the running app before `make app` / `swift run`.
  The evidence is in `~/Library/Logs/DiagnosticReports/`; the app's own log
  ends without a crash entry because the kernel kills the process outright.
- Standard AppKit menus only localize when the app bundle declares
  `CFBundleLocalizations`; `Scripts/make-app.sh` writes it. If the app uses
  TCC-protected folders, add the matching usage descriptions to the Info.plist
  heredoc and localized copies under
  `Contents/Resources/<lang>.lproj/InfoPlist.strings`.
- UserDefaults live under the bundle ID, so state saved during `swift run`
  does not carry over to the .app (different domain), and the `.dev` build does
  not share state with the shipping build either.
- **`.process` flattens resource subdirectories.** The skill needs
  `AgentSkill/<skill>/SKILL.md` intact, hence the separate `.copy("AgentSkill")`
  root in `Package.swift`; files added under it need no other registration.
  `Bundle.module` is internal, so public helpers take `Bundle?` and default
  to it inside.
- **The CLI must never touch `Bundle.module` or `L10n`.** Run through the
  `~/.local/bin/trafficreportctl` symlink, `Bundle.main` stops at the link and no
  candidate path holds the SwiftPM resource bundle, so SwiftPM's accessor
  traps (`fatalError`). `AppBundle.current` resolves the symlink to the real
  .app for identity checks; CLI output is plain English for agents, not
  localized. `doctor` inspects `AgentSkillLink.linkURL(for:)` itself rather
  than calling `AgentSkillLink.state(for:in:)`, which needs `Bundle.module`.
- **The agent socket is the only path the CLI takes to app state.** The
  client (`AgentSocketClient.send`) is synchronous: connect, ping, one
  request, wait for the correlated reply, exit. Nothing listening means the
  app is not running and the client launches it (pass `launchesApp: false` in
  tests). "Nothing listens" is decided by errno: only `ENOENT` /
  `ECONNREFUSED` (and the not-a-socket variants) may clear a stale file or
  launch the app; any other errno — `EPERM` under an agent sandbox — fails
  fast as *blocked*, never unlinking a live socket or launching a second app.
  Cindy's default sandbox denies the *connect* as well, so `trafficreportctl` run by
  an agent needs the outside-the-sandbox (Full Access) approval; `doctor`
  names the sandbox when it sees it.
- The listener fd is non-blocking and the accept loop drains until `accept`
  returns -1; a blocking listener parks the queue after the first
  connection. `writeAll` retries partial writes and waits for `POLLOUT` on
  `EAGAIN` — a large `push` request would otherwise be cut off mid-write.
  The socket is created 0600 (umask 077 around `bind`); that permission is
  the whole authentication. The server routes every request through the
  main actor, so a test must send from a background queue — a synchronous
  send on the main actor deadlocks into per-request timeouts.
- `sockaddr_un.sun_path` holds 104 bytes. The direct-build path fits; under
  App Sandbox the Application Support folder is inside the container and the
  path can overflow for a long user name — `start()` logs it and `doctor`
  prints it. The sandboxed CLI must not be assumed to launch the app either;
  verify a `make mas` build before relying on `trafficreportctl` there.
- Installing the skill is never automatic: `AgentSkillLink` writes only in
  response to the Settings button, and only from a .app bundle (a bare
  binary's resources move with every build). Removing a link uses `unlink(2)`
  so it never follows the symlink into the app bundle, and `state()` always
  reads the file system rather than a stored flag.
- After renaming the target or touching `Package.swift` heavily, stale
  `.build` caches can produce confusing errors — `make clean`.

## Using the template / renaming

`./Scripts/rename.sh NewName com.example.newid` renames everything in one
shot: `Package.swift`, the `Sources/`/`Tests/` directories (the executable
target becomes `NewNameApp`), the `@main` struct, `AppInfo.swift` identity,
the CLI command and skill name (derived as `<newlower>ctl` and kebab-case),
the `AgentSkill/<skill>` folder, READMEs, `AGENTS.md`, `docs/` and
`.vscode/launch.json`. It finishes by listing any file that still contains
an old name, so configs or scripts added later are visible instead of
silently stale. The Makefile and `make-app.sh` discover `AppInfo.swift` via
`Sources/*/AppInfo.swift`, so they keep working across renames. The bundle ID
defaults to `com.example.<NewName>` when omitted.

Forks should keep `TEMPLATE.md` up to date and use
`make template-diff SOURCE=/path/to/swiftui-starter` to see changes in the
template-managed files (`Makefile`, `Scripts/`, `docs/ui-testing.md`, the
privacy manifest). The diff is read-only; merge app-specific customizations by
hand instead of overwriting the whole file.

## Layout: sidebar under the titlebar

The main window uses `.windowStyle(.hiddenTitleBar)`, so content extends under
the titlebar and the sidebar's native translucent material reaches the traffic
lights. Keep these coordinated:

- `hiddenTitleBar` also suppresses the native window title. `ReportDetailView`
  supplies the report title as an explicit `ToolbarItem(placement: .navigation)`
  and keeps `.navigationTitle(report.title)` for the Window menu and
  Accessibility.
- `SidebarView` ignores the top safe area and reserves the traffic-light strip
  with `toolbarStripHeight + 8` header padding in windowed mode. Full screen
  uses 8pt; both headers have a 20pt row height so the sidebar and detail labels
  align. `NavigationSplitView` would otherwise add its own top inset on top of
  the titlebar safe area, doubling the spacing.
- `ContentView` hides the window toolbar background, removes the system sidebar
  toggle, and overlays the page color on the detail column at the root's top
  safe-area inset, so scrolled content does not show through the toolbar
  controls. `WindowChrome` hides the toolbar in full screen by setting
  `NSToolbar.isVisible`, and re-asserts it on `styleMask` observation, view
  updates and `didEnterFullScreen` because AppKit restores it mid-transition.
  Do not swap that for `.toolbar(.hidden, for: .windowToolbar)`: the modifier
  only empties the titlebar, so the detail column keeps the toolbar-height top
  safe area and, before macOS 26, full screen loses the traffic lights from the
  auto-hide overlay. Do not add a replacement toolbar inside the content.
- `hiddenTitleBar` leaves the toolbar without a trailing flexible region:
  keep a `ToolbarItem { Spacer() }` before the `.primaryAction` group, or the
  actions pack next to the title instead of the right edge.
- The toolbar adds 5pt leading / 8pt trailing margins. Extra 8pt leading and
  7pt trailing padding put the visible glyph edges on the list card's 20pt
  content inset; re-measure if the toolbar style changes.
- Never paint an opaque background over the sidebar — the translucent material
  is the design. Panels that start below the toolbar must not ignore the top
  safe area.
