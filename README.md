# TrafficReport

[English](README.md) | [中文](README.ZH.md)

A macOS 14+ app that shows **website traffic reports an agent writes**. You
point a coding agent at a site's traffic data; the agent aggregates it, writes
the report as a [json-render](https://github.com/vercel-labs/json-render)
spec, and pushes it here. The app renders the spec natively with SwiftUI —
no web view, no HTML, nothing from the document ever runs — and keeps every
report side by side so you can come back to them.

Built with SwiftUI + SwiftPM only (no Xcode project), on the
[swiftui-starter](https://github.com/pangzi-club/swiftui-starter) template:
a library target with all app code and a thin `@main` executable, so Xcode
Previews work out of the box.

## How it works

1. The agent looks at the traffic with its own tools (an analytics API, logs,
   an export) and aggregates it.
2. It writes the report: a Heading with the finding, a Text summary, a Row of
   Metric values, charts, lists, an Alert for anything that needs action —
   the shape follows the data, not a fixed dashboard.
3. `trafficreportctl push "Weekly traffic" report.json --site example.com`
   sends it to the running app. The reply lists issues (unknown components,
   missing children); the agent fixes and pushes again in place.
4. You read it in the window; toggles and filters inside the report run on
   local state. Several reports can live side by side, one per question.

A report can also **stream**: the agent pushes the first lines of a JSONL
patch stream, appends chunks as it produces them, and finishes it — you watch
the report build up element by element.

## Features

- **Report library**: a sidebar of reports, newest first, with the site and
  time; right-click to remove, or drop a report file on it. The sidebar uses
  the native translucent material and extends under the transparent titlebar.
- **Native rendering**: the spec renders with json-render's native catalog
  (Card, Stack, Row, Column, Grid, Heading, Text, Metric, Badge, Alert, List,
  ListItem, Progress, BarChart, LineChart, Image, Button, Switch, Separator).
  New elements fade in while a stream arrives.
- **Live state**: `$bindState` switches, `visible` conditions and `repeat`
  over state arrays work inside a report; nothing round-trips to the agent.
- **Validation**: structural checks and the component vocabulary run on every
  push; the header shows the count and lists each issue with its element.
- **Agent CLI + bundled skill**: the same binary answers `trafficreportctl` —
  catalog, push, append, finish, list, snapshot, export, preview, open, remove,
  theme, show —
  by driving the running app over a local Unix socket. The `traffic-report`
  skill ships inside the bundle, installs from Settings › Agent into
  `~/.agents/skills`, and defers to `trafficreportctl skill`, a guide
  generated from the command registry and the catalog.
- **Persistence**: every report is one JSON file under
  `Application Support/TrafficReport/Reports`; the system restores the
  window frame across relaunches.
- **Settings window**: a category rail (General / Agent) — theme and language
  pickers, plus a one-click Install / Remove card for the bundled skill.
- **Localization**: English and Simplified Chinese, following the system
  language by default with an override in Settings (takes effect on relaunch).
- **Diagnostics**: structured unified logging mirrored to a rotating file log.
- Adapts to light and dark appearance.

## Running

For quick development iterations:

```bash
swift run
```

Note that `swift run` executes a bare binary, which Launch Services treats as a
background process — no Dock icon and no menu bar of its own.

Run the test suite (Swift Testing) with:

```bash
swift test    # or: make test
```

There is also a `Makefile` with npm-scripts style shortcuts: `make dev` (debug
run), `make test`, `make check-l10n` (verify localization key parity),
`make app` (assemble the universal bundle), `make install` (assemble the
universal bundle and replace the copy in /Applications), `make launch`
(assemble and open the dev build), `make mas` (App Store package), `make build`,
`make rename` (template rename), `make template-diff` (show template drift),
`make clean`.
Run `make help` to list them. `.vscode/launch.json` provides Debug/Release
launch targets for the VS Code Swift extension.

### Command line (`trafficreportctl`)

The binary doubles as an agent-facing CLI. When the .app launches it links
itself as `~/.local/bin/trafficreportctl` (if `~/.local/bin` exists). The bundled
**traffic-report** skill is installed on request from Settings › Agent, which
links it into `~/.agents/skills`, the cross-agent skills directory — coding
agents that read it (Cindy, Codex, Claude Code) pick the skill up, and since
the link follows the app, upgrading the app upgrades the skill. Nothing is
written there at launch, and the same card removes it again. The skill is a
thin shell: it tells the agent to run `trafficreportctl skill` and follow the output,
and that guide is generated from the command registry, so it always matches
the installed version. To use it, type
`/traffic-report analyze last week's traffic for example.com and push a report`
in a chat (Codex: `$traffic-report`) — the settings card shows that example.

```bash
trafficreportctl skill                     # the agent guide: workflow, vocabulary, format, exit codes
trafficreportctl catalog                   # the components and props a report may use (--json)
trafficreportctl push "Weekly traffic" report.json --site example.com
trafficreportctl push "Weekly traffic" fixed.json --report <id>   # replace in place
trafficreportctl push "Deep-dive" stream.jsonl                   # a JSONL patch stream, kept open
trafficreportctl append <id> chunk.jsonl    # more of the stream; new elements appear at once
trafficreportctl finish <id>                # close the stream and get its issues
trafficreportctl list                       # reports as id<TAB>title<TAB>site<TAB>format<TAB>status
trafficreportctl snapshot                   # selected report, theme, language, every report (--json)
trafficreportctl export <id>                 # the document as one spec JSON: read back what you pushed (--json)
trafficreportctl preview <id>                # render it to a PNG and print the path, to check the layout
trafficreportctl open <id>                  # select it in the app without pulling focus
trafficreportctl remove <id>
trafficreportctl theme dark                 # system | light | dark
trafficreportctl show                       # bring the main window forward
trafficreportctl doctor                     # socket, listener and link status
```

A report is addressed by id or by unique title. `push` reads the document from
a file, from `-`, or from piped stdin. Every command except `help`, `skill`,
`version` and `doctor` talks to the running app over a Unix socket under
`~/Library/Application Support/TrafficReport/`, created 0600 — the same user
is the whole trust boundary, so there is no secret or handshake. The app does
the work through its own stores, so the sidebar and settings stay its single
source of truth. When nothing listens, the command launches the app in the
background and waits for it. The transport, the JSON-RPC 2.0 wire, the
`trafficreportctl` plumbing and the skill link come from the
[`MSP`](https://github.com/pangzi-club/msp) package; the app only declares
its methods, the request handler and the command table. `--json` prints a
command's structured reply. Exit codes: 0 ok · 1 bad input or failed
operation · 2 app unreachable · 3 refused by the app · 64 usage. The app's
own refusals are `unknown-report`, `ambiguous-report`, `invalid-document`
and `wrong-format`, each with a human-readable line on stderr.

## The report format

A report is a json-render spec — `{ "root", "elements", "state" }` — or the
same document as a JSONL stream of RFC 6902 patches. The skill's
`references/report-format.md` documents the shape, the expressions
(`$state`, `$item`, `$bindState`, `$cond`, `$template`), and carries a
complete example; `trafficreportctl catalog` lists the vocabulary from the
running app. The app accepts documents up to the socket's 4 MB line limit,
but a report should stay far below that: aggregate before writing.

## Verifying the UI

Unit tests cover the document compiler, the store, the catalog, the request
handler, the CLI table and the socket. Window frame restoration, the settings
window, focus rings, empty states, dark mode and localization only exist in
the assembled app — always verify them on `make app` output, not the bare
`swift run` binary. `docs/ui-testing.md` is the AX + `screencapture` + CGEvent
playbook.

## Diagnostics

`Log` writes to unified logging (subsystem = bundle ID) and mirrors every line
to `~/Library/Logs/<display name>/app.log`, rotated to `app.log.1` when it
exceeds 2 MB at launch. The App Store build keeps the same path inside its
sandbox container (`~/Library/Containers/<bundleID>/Data/Library/Logs/...`).
`Log.bootstrap()` records the bundle, sandbox and log paths before the first
window appears. Stream live with:

```sh
/usr/bin/log stream --predicate 'subsystem == "<bundleID>"' --level debug
```

## Xcode Previews

Open `Package.swift` in Xcode (it synthesizes the schemes; `.swiftpm/` is
gitignored). The package has two targets: the **TrafficReport** library with
all views, models and stores, and the **TrafficReportApp** executable that only
holds the `@main` entry point. Previews need a library product — a
command-line-tool target cannot power the canvas — so the views (each file
ends in a `#Preview` block) preview against the library scheme. Types used by
the executable target must be `public`. Previews that need reports use
`PreviewFixtures`, which builds a store with the sample reports under the
temporary directory.

## Using This as a Template

To start a new app from this repository, rename everything in one shot:

```bash
./Scripts/rename.sh MyApp com.you.MyApp
```

This renames the package and targets in `Package.swift`, moves `Sources/` and
`Tests/` (the executable target becomes `MyAppApp`), renames the `@main`
struct, and updates the identity in `AppInfo.swift` (the bundle ID defaults to
`com.example.<NewName>` when omitted; the CLI command becomes `<newlower>ctl`
and the skill name kebab-case, with the `AgentSkill/` folder renamed to
match), the READMEs, `AGENTS.md` and `docs/`. It finishes by listing any file
that still contains an old name. `TEMPLATE.md` records the template version and
the files that follow upstream; in a fork, run
`make template-diff SOURCE=/path/to/swiftui-starter` to see the drift.

## Packaging as a .app

For the proper experience (Dock icon, menu bar, Cmd+Tab, double-clickable in
Finder), assemble a universal app bundle:

```bash
make app                    # build/TrafficReport.app (arm64 + x86_64)
make launch                 # build/TrafficReport-Dev-<host arch>.app, opened
make install                # universal build, then replace /Applications/TrafficReport.app
```

`make-app.sh` builds a release bundle for the requested architectures: by
default `make app` lipo-merges arm64 and x86_64 into one universal
`build/<Display Name>.app`. Set `ARCHS` to override, e.g. `ARCHS=arm64 make app`
for a thin host-arch bundle. Each bundle gets the generated app icon
(`Scripts/make-icon.swift` draws it programmatically), an Info.plist written
from `AppInfo.swift` and `Package.swift`, and a copy of the privacy manifest.
`make app` signs the bundle with `Scripts/App.entitlements` and uses a Developer
ID certificate when the keychain has one (ad-hoc fallback); `SIGN_IDENTITY`
overrides the choice. Local and Developer ID builds are **not sandboxed** by
default — add local or hardened-runtime entitlements to that file when needed.

The App Store build is sandboxed: the sandbox moves Application Support,
UserDefaults and caches into `~/Library/Containers/<bundleID>/Data`, so reports
and preferences saved during `swift run` or `make app` do not carry over to the
App Store build. `CFBundleLocalizations` is declared in the generated
`Info.plist` so the standard AppKit menus follow the in-app language.

`make launch` builds a separate dev identity for the host architecture: the
bundle ID gets a `.dev` suffix and the display name a `-Dev` suffix, so rebuilding
the dev app does not invalidate the shipping app's permissions.

### App Store

```bash
make mas                    # build/TrafficReport-0.1-1.pkg
```

`make mas` signs with Apple Distribution and writes a `.pkg` for Transporter.
The package contains a single universal (arm64 + x86_64) sandboxed bundle.
Bump `AppInfo.build` for every upload (`CFBundleVersion`);
`CFBundleShortVersionString` comes from `AppInfo.version`. TestFlight needs a
provisioning profile — pass `PROVISION_PROFILE=...` to embed one.

## Project Layout

```
Sources/
├── TrafficReport/                 # Library target: all views, models, stores
│   ├── Agent/                    # trafficreportctl: methods, request handler, command table; wire from MSP
│   │   ├── AgentCommands.swift   # JSON-RPC reply payloads
│   │   ├── AgentProtocol.swift   # methods, params, refusal codes on MSP's RPC types
│   │   ├── AgentRequestHandler.swift
│   │   └── AgentCLI.swift        # command table, guide prose, rendering on MSP's registry
│   ├── AgentSkill/traffic-report/ # Bundled skill (copied intact into the bundle)
│   │   ├── SKILL.md
│   │   ├── agents/openai.yaml
│   │   └── references/           # install.md, report-format.md
│   ├── AppInfo.swift             # Display name / bundle ID / version / build / CLI / skill
│   ├── ContentView.swift         # Split layout with the report sidebar and detail pane
│   ├── Report.swift              # Report model and format
│   ├── ReportCatalog.swift       # The component vocabulary: validation, catalog text, guide notes
│   ├── ReportDetailView.swift    # Header, issues, JSONRenderView with the native catalog
│   ├── ReportDocument.swift      # Spec / JSONL detection, compilation, issues
│   ├── ReportSamples.swift       # Sample reports for previews, tests and the skill
│   ├── ReportStore.swift         # Report list, one JSON file per report under Application Support
│   ├── NavigationStore.swift     # Sidebar selection
│   ├── Log.swift                 # Unified logging + rotating file log
│   ├── PreviewFixtures.swift     # DEBUG-only sample store for Xcode Previews
│   ├── L10n.swift                # Localization helpers
│   ├── SettingsStore.swift       # Theme + language preferences and persistence
│   ├── SettingsView.swift        # Settings window: category rail, General + Agent cards
│   └── Resources/
│       ├── en.lproj/Localizable.strings
│       ├── zh-Hans.lproj/Localizable.strings
│       └── PrivacyInfo.xcprivacy  # Required-reason API declarations
└── TrafficReportApp/
    └── TrafficReportApp.swift     # Thin @main entry point and window scene
Tests/TrafficReportTests/          # Swift Testing suite
Scripts/                           # Build, rename and template-diff scripts (from swiftui-starter)
docs/ui-testing.md                 # AX + screencapture + CGEvent verification playbook
TEMPLATE.md                        # Template version, managed files and merge rules
AGENTS.md                          # Conventions and gotchas for humans and agents
```

Dependencies: [`msp`](https://github.com/pangzi-club/msp) (agent bridge) and
[`json-render`](https://github.com/vercel-labs/json-render) ≥ 0.24.0 (`JSONRenderCore`,
`JSONRenderSwiftUI`, `JSONRenderCatalog`).

## Localization Notes

SwiftPM lowercases `.lproj` directory names in the built resource bundle, and
`Bundle` resource lookup is case-sensitive, so the stock CFBundle matching can
miss `zh-hans.lproj` for a `zh-Hans` user preference. `L10n` resolves the
language against the Settings override (if one is stored) and
`Locale.preferredLanguages`, and loads the matching `en` or `zh-Hans` `.lproj`
bundle explicitly. The language is fixed at launch — strings are baked into
views when they are built — so a changed setting asks to be relaunched before
it applies. Run `make check-l10n` after adding strings to catch missing or
duplicate keys; `swift test` also checks empty values and every enum label key.

