import Foundation
import MSP

/// The trafficreportctl command line: the app's command table on top of the
/// MSP registry, which drives parsing, `help`, the `skill` guide and
/// dispatch. The transport, the protocol, the links and `doctor` come from
/// MSP; this file only knows reports. Nothing here may touch `Bundle.module`
/// or `L10n`: run through the `~/.local/bin/trafficreportctl` symlink, no
/// candidate path holds the resource bundle and SwiftPM's accessor traps.
/// Output is plain English for agents, not localized.
public enum AgentCLI {
    typealias CLI = CommandLineInterface
    typealias Invocation = CLI.Invocation

    public static let shared: CommandLineInterface = {
        let cli = CLI(identity: .app, guide: guide)
        cli.register(appCommands)
        return cli
    }()

    static var commands: [CLI.Command] {
        shared.commands
    }

    private static let appCommands: [CLI.Command] = [
        CLI.Command(
            name: "list", usage: "list [--json]",
            summary: "Print every report as id<TAB>title<TAB>site<TAB>format<TAB>status, newest first.",
            risk: .read, aliases: ["--list"], positionals: 0...0,
            run: list
        ),
        CLI.Command(
            name: "snapshot", usage: "snapshot [--json]",
            summary: "Selected report, theme, language and every report with its element and issue counts.",
            risk: .read, positionals: 0...0,
            run: snapshot
        ),
        CLI.Command(
            name: "catalog", usage: "catalog [--json]",
            summary: "The component vocabulary a report may use: names, props and types.",
            risk: .read, positionals: 0...0,
            run: catalog
        ),
        CLI.Command(
            name: "push",
            usage: "push <title> [file|-] [--site <domain>] [--report <id>] [--json]",
            summary: "Add a report from a spec or a JSONL patch stream (a file, - or piped stdin); with --report, replace that report's document, title and site instead.",
            risk: .local,
            options: [
                CLI.Option("site", needs: "a domain"),
                CLI.Option("report", needs: "a report id or title"),
            ],
            positionals: 1...2,
            run: push
        ),
        CLI.Command(
            name: "append", usage: "append <report> [file|-] [--json]",
            summary: "Append a chunk of the patch stream to a streaming report; the new elements appear at once.",
            risk: .local, positionals: 1...2,
            run: append
        ),
        CLI.Command(
            name: "finish", usage: "finish <report> [--json]",
            summary: "Close a streaming report and get its issues.",
            risk: .local, positionals: 1...1,
            run: finish
        ),
        CLI.Command(
            name: "open", usage: "open <report> [--json]",
            summary: "Select the report in the window without pulling focus; reopens a closed window.",
            risk: .local, positionals: 1...1,
            run: open
        ),
        CLI.Command(
            name: "remove", usage: "remove <report> [--json]",
            summary: "Remove a report from the app.",
            risk: .local, positionals: 1...1,
            run: remove
        ),
        CLI.Command(
            name: "theme", usage: "theme <system|light|dark> [--json]",
            summary: "Switch the interface theme.",
            risk: .local, positionals: 1...1,
            run: theme
        ),
        CLI.Command(
            name: "preview",
            usage: "preview <report> [--out <file>] [--width <points>] [--appearance <dark|light>] [--json]",
            summary: "Render the report to a PNG offscreen and print the file's path; open the picture to check the layout, since the window is not visible to you.",
            risk: .read,
            options: [
                CLI.Option("out", needs: "a file path"),
                CLI.Option("width", needs: "points, 860 by default"),
                CLI.Option("appearance", needs: "dark or light"),
            ],
            positionals: 1...1,
            run: preview
        ),
        CLI.Command(
            name: "export", usage: "export <report> [--json]",
            summary: "Print the report's document as one spec JSON object: read back what was pushed, or edit a spec and push it again with --report; a stream prints as the spec its patches have built so far. Read this for content; the preview PNG is for layout.",
            risk: .read, positionals: 1...1,
            run: export
        ),
        CLI.Command(
            name: "show", usage: "show [--json]",
            summary: "Bring the main window to the front.",
            risk: .local, positionals: 0...0,
            run: { simpleAction($0, method: .show, verb: "window shown") }
        ),
    ]

    static let guide = CLI.Guide(
        about: "TrafficReport is a macOS app that shows website traffic reports an agent writes. You look at the traffic with your own tools, write the report as a json-render spec ({cli} catalog prints the vocabulary), push it, read the issues in the reply, fix and push again, then open it for the person.",
        sections: [
            .init(
                title: "Workflow",
                body: "1. Look at the site's traffic with your own tools: an analytics API, logs or an export. Aggregate before writing: a report carries numbers and findings, not events.\n2. {cli} catalog lists the components and props you may use.\n3. Write the report to a file: one JSON spec object, or a JSONL patch stream (one {\"op\", \"path\", \"value\"} object per line, parents before children). Lead with the finding: a Heading, a Text summary, a Row of Metric values for the KPIs, then charts, lists and an Alert for anything that needs action. Put interactive toggles in state and show or hide sections with visible. Keep a report under a few hundred KB.\n4. {cli} push \"Weekly traffic\" report.json --site example.com. The reply lists issues: unknown components, missing children, missing required props. Fix them and push again with --report <id> to replace the same report in place.\n5. {cli} export <report> prints the document as JSON when you need to read back what you pushed (a stream as the spec it has built so far): read that for the content, and the PNG only for the layout. {cli} preview <report> renders the report to a PNG and prints the path: open the picture and check the layout — the x axis, the table columns, where text wraps — before you call it done. {cli} open <report> selects it in the window without stealing focus; {cli} show brings the window forward.\n6. Several reports live side by side: push one per question (a weekly summary, a deep-dive on one page), each with its own title and site."
            ),
            .init(
                title: "Streaming a report",
                body: "To let the person watch the report build, push a stream: the first push may hold only the first lines of a JSONL patch stream, then {cli} append <report> chunk.jsonl adds more as you produce them, and {cli} finish <report> closes it. Every chunk is applied on arrival and new elements fade in. A stream report shows as streaming until it is finished, and its issues are only checked at the end."
            ),
            .init(
                title: "Addressing a report",
                body: "By id (the uuid from push or list) or by title when it is unique; two reports sharing a title fail with ambiguous-report, so use the id then. Commands only ever address reports in the app."
            ),
            .init(title: "Component vocabulary", body: ReportCatalog.text),
            .init(title: "Element fields and expressions", body: ReportCatalog.elementFields),
            .init(
                title: "Writing for the window",
                body: "The window already shows the report title, so do not repeat it as the first Heading: open with the headline finding. Metric.detail wraps to two lines and ListItem.subtitle is one line (roughly 50–60 characters at the window's width); longer text is cut with an ellipsis, so keep them short and put explanations in Text elements. A Grid of 4 Metrics leaves about 190 pt per card: use 2–3 columns when the detail line is long. Metric.trend points the arrow and sentiment colors it, so a bounce rate that fell is trend down with sentiment good; Metric.sparkline adds a small trend line. LineChart and BarChart take series to compare periods in one chart; a Table lines up every channel against every metric where a List of subtitles cannot. Segmented (value bound with $bindState) plus visible switches a range or a metric; Tabs show one child element per tab; Collapsible folds a detail section behind its title. Grid span lets a child take several columns. The window lists the h2 headings as anchors above the report, so give sections short, parallel h2 titles. Text with markdown true reads bold, code, links and list items. The push reply warns about an icon that is not an SF Symbol name and about a detail or subtitle far past what its lines show: fix those before preview."
            ),
            .init(
                title: "Settings",
                body: "theme switches system / light / dark immediately and persists. The interface language is reported by snapshot; changing it in the app takes effect on relaunch."
            ),
        ],
        refusals: [
            .init(.unknownReport, "no report matches"),
            .init(.ambiguousReport, "several reports share that title; use the id"),
            .init(.invalidDocument) { "the document could not be read as a report" + ($0.detail.map { ": \($0)" } ?? "") },
            .init(.wrongFormat) { "wrong format" + ($0.detail.map { ": \($0)" } ?? "") },
            .init(.notPermitted, "refused: not permitted"),
        ]
    )

    // MARK: Rendering

    static func render(_ snapshot: AgentCommands.Snapshot) -> String {
        var lines: [String] = []
        if let title = snapshot.selectedTitle, let id = snapshot.selectedID {
            lines.append("selected: \(title) (\(id))")
        } else {
            lines.append("selected: (none)")
        }
        lines.append("theme: \(snapshot.theme)  language: \(snapshot.language)")
        if snapshot.reports.isEmpty {
            lines.append("(no reports)")
        } else {
            let width = snapshot.reports.map(\.title.count).max() ?? 0
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy-MM-dd HH:mm"
            for report in snapshot.reports {
                let marker = report.id == snapshot.selectedID ? "*" : " "
                let site = report.site ?? "-"
                let status = report.complete
                    ? "\(report.elements) elements, \(report.issues ?? 0) issues"
                    : "streaming, \(report.elements) elements"
                lines.append(
                    "\(marker) \(shared.pad(report.title, to: width))  \(report.id)  \(shared.pad(site, to: 16))  \(shared.pad(report.format, to: 6))  \(status)  \(formatter.string(from: report.updatedAt))"
                )
            }
        }
        return lines.joined(separator: "\n")
    }

    static func render(_ catalog: AgentCommands.CatalogReply) -> String {
        var lines = ["Catalog \"\(catalog.name)\" — components. Props: name: type, * = required."]
        for component in catalog.components {
            let props = component.props
                .map { "\($0.name)\($0.required ? "*" : ""): \($0.type)" }
                .joined(separator: ", ")
            lines.append("\(component.name)(\(props)) — \(component.description)")
        }
        lines.append("Actions on Button (on.press): \(catalog.actions.joined(separator: ", ")).")
        lines.append("")
        lines.append(ReportCatalog.elementFields)
        return lines.joined(separator: "\n")
    }

    static func render(_ reply: AgentCommands.ReportReply) -> String {
        let report = reply.report
        let verb: String
        switch reply.detail {
        case "replaced": verb = "Replaced"
        case "appended": verb = "Appended to"
        case "finished": verb = "Finished"
        default: verb = "Created"
        }
        var lines = ["\(verb) \"\(report.title)\" (id \(report.id))"]
        var shape = "  \(report.format), \(report.elements) elements"
        if report.format == "stream" {
            shape += ", \(reply.patches) patches"
        }
        shape += report.complete ? "" : ", still streaming"
        if let site = report.site {
            shape += ", \(site)"
        }
        lines.append(shape)
        if !report.complete {
            lines.append("  Finish it with: \(shared.binaryName()) finish \(report.id)")
        }
        if reply.issues.isEmpty {
            lines.append(report.complete ? "  No issues." : "  Issues are checked when the report is finished.")
        } else {
            lines.append("  \(reply.issues.count) issue\(reply.issues.count == 1 ? "" : "s"):")
            for issue in reply.issues {
                let where_ = issue.elementKey.map { "\($0): " } ?? ""
                lines.append("  \(issue.severity)  \(issue.code)  \(where_)\(issue.message)")
            }
        }
        return lines.joined(separator: "\n")
    }

    // MARK: Input

    /// The document for `push` and `append`: the second positional as a
    /// file path, `-` or nothing for piped stdin.
    static func readBody(_ invocation: Invocation) -> String {
        let cli = shared
        if let raw = invocation.arguments.dropFirst().first, raw != "-" {
            let url = cli.resolveInputPath(raw)
            do {
                return try String(contentsOf: url, encoding: .utf8)
            } catch {
                cli.fail("could not read \(url.path): \(error.localizedDescription)", code: CLI.ExitCode.failure)
            }
        }
        let data = FileHandle.standardInput.readDataToEndOfFile()
        return String(decoding: data, as: UTF8.self)
    }

    static func reportQuery(_ invocation: Invocation, command: String) -> String {
        guard let query = invocation.arguments.first, !query.isEmpty else {
            shared.failUsage("\(command) needs a report: \(shared.binaryName()) \(command) <report>")
        }
        return query
    }
}

// MARK: Commands

private func list(_ invocation: AgentCLI.Invocation) -> Never {
    let cli = AgentCLI.shared
    let data = cli.call(AgentRequest(method: .reports))
    if invocation.json {
        cli.printJSON(data)
        exit(0)
    }
    for report in cli.decode(AgentCommands.ReportList.self, data).reports {
        let status = report.complete ? "complete" : "streaming"
        print("\(report.id)\t\(report.title)\t\(report.site ?? "-")\t\(report.format)\t\(status)")
    }
    exit(0)
}

private func snapshot(_ invocation: AgentCLI.Invocation) -> Never {
    let cli = AgentCLI.shared
    let data = cli.call(AgentRequest(method: .snapshot))
    if invocation.json {
        cli.printJSON(data)
        exit(0)
    }
    print(AgentCLI.render(cli.decode(AgentCommands.Snapshot.self, data)))
    exit(0)
}

private func catalog(_ invocation: AgentCLI.Invocation) -> Never {
    let cli = AgentCLI.shared
    let data = cli.call(AgentRequest(method: .catalog))
    if invocation.json {
        cli.printJSON(data)
        exit(0)
    }
    print(AgentCLI.render(cli.decode(AgentCommands.CatalogReply.self, data)))
    exit(0)
}

private func push(_ invocation: AgentCLI.Invocation) -> Never {
    let cli = AgentCLI.shared
    guard let title = invocation.arguments.first, !title.trimmingCharacters(in: .whitespaces).isEmpty else {
        cli.failUsage("push needs a title: \(cli.binaryName()) push <title> [file]")
    }
    let text = AgentCLI.readBody(invocation)
    guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        cli.fail("the document is empty: pass a file, - for stdin or pipe the document", code: CommandLineInterface.ExitCode.failure)
    }
    let data = cli.call(AgentRequest(
        method: .push,
        report: invocation.option("report"),
        title: title,
        site: invocation.option("site"),
        text: text
    ))
    if invocation.json {
        cli.printJSON(data)
        exit(0)
    }
    print(AgentCLI.render(cli.decode(AgentCommands.ReportReply.self, data)))
    exit(0)
}

private func append(_ invocation: AgentCLI.Invocation) -> Never {
    let cli = AgentCLI.shared
    let query = AgentCLI.reportQuery(invocation, command: "append")
    let chunk = AgentCLI.readBody(invocation)
    guard !chunk.isEmpty else {
        cli.fail("the chunk is empty: pass a file, - for stdin or pipe the chunk", code: CommandLineInterface.ExitCode.failure)
    }
    let data = cli.call(AgentRequest(method: .append, report: query, text: chunk))
    if invocation.json {
        cli.printJSON(data)
        exit(0)
    }
    print(AgentCLI.render(cli.decode(AgentCommands.ReportReply.self, data)))
    exit(0)
}

private func finish(_ invocation: AgentCLI.Invocation) -> Never {
    let cli = AgentCLI.shared
    let query = AgentCLI.reportQuery(invocation, command: "finish")
    let data = cli.call(AgentRequest(method: .finish, report: query))
    if invocation.json {
        cli.printJSON(data)
        exit(0)
    }
    print(AgentCLI.render(cli.decode(AgentCommands.ReportReply.self, data)))
    exit(0)
}

private func open(_ invocation: AgentCLI.Invocation) -> Never {
    let cli = AgentCLI.shared
    let query = AgentCLI.reportQuery(invocation, command: "open")
    let data = cli.call(AgentRequest(method: .open, report: query))
    let result = cli.decode(AgentCommands.Result.self, data)
    if invocation.json {
        cli.printJSON(data)
        exit(0)
    }
    print("opened \(result.title ?? query) (\(result.id ?? query))")
    exit(0)
}

private func remove(_ invocation: AgentCLI.Invocation) -> Never {
    let cli = AgentCLI.shared
    let query = AgentCLI.reportQuery(invocation, command: "remove")
    let data = cli.call(AgentRequest(method: .remove, report: query))
    let result = cli.decode(AgentCommands.Result.self, data)
    if invocation.json {
        cli.printJSON(data)
        exit(0)
    }
    print("Removed \(result.title ?? query)")
    exit(0)
}

private func theme(_ invocation: AgentCLI.Invocation) -> Never {
    let cli = AgentCLI.shared
    guard let raw = invocation.arguments.first, !raw.isEmpty else {
        cli.failUsage("theme needs a value: \(cli.binaryName()) theme <system|light|dark>")
    }
    guard ThemePreference(rawValue: raw) != nil else {
        cli.failUsage("theme must be one of: system, light, dark")
    }
    let data = cli.call(AgentRequest(method: .theme, theme: raw))
    if invocation.json {
        cli.printJSON(data)
        exit(0)
    }
    let reply = cli.decode(AgentCommands.ThemeReply.self, data)
    print("theme \(reply.theme)")
    exit(0)
}


private func preview(_ invocation: AgentCLI.Invocation) -> Never {
    let cli = AgentCLI.shared
    let query = AgentCLI.reportQuery(invocation, command: "preview")
    var width: Double?
    if let raw = invocation.options["width"] {
        guard let points = Double(raw), points > 0 else {
            cli.failUsage("--width needs points, e.g. --width 1000")
        }
        width = points
    }
    var dark: Bool?
    if let appearance = invocation.options["appearance"] {
        guard appearance == "dark" || appearance == "light" else {
            cli.failUsage("--appearance must be dark or light")
        }
        dark = appearance == "dark"
    }
    let data = cli.call(AgentRequest(method: .preview, report: query, width: width, out: invocation.options["out"], dark: dark))
    let reply = cli.decode(AgentCommands.PreviewReply.self, data)
    if invocation.json {
        cli.printJSON(data)
        exit(0)
    }
    print(reply.path)
    print("  \"\(reply.title)\", \(reply.width)×\(reply.height) px")
    exit(0)
}

private func export(_ invocation: AgentCLI.Invocation) -> Never {
    let cli = AgentCLI.shared
    let query = AgentCLI.reportQuery(invocation, command: "export")
    let data = cli.call(AgentRequest(method: .export, report: query))
    if invocation.json {
        cli.printJSON(data)
        exit(0)
    }
    print(cli.decode(AgentCommands.ExportReply.self, data).text)
    exit(0)
}

private func simpleAction(_ invocation: AgentCLI.Invocation, method: AgentMethod, verb: String) -> Never {
    let cli = AgentCLI.shared
    let data = cli.call(AgentRequest(method: method))
    let result = cli.decode(AgentCommands.Result.self, data)
    if invocation.json {
        cli.printJSON(data)
        exit(0)
    }
    print(result.detail == "shown" ? "window shown" : verb)
    exit(0)
}

