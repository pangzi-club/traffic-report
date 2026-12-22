import Foundation
import MSP
import Testing
@testable import TrafficReport

struct CommandLineInterfaceTests {
    private typealias CLI = CommandLineInterface
    private let cli = AgentCLI.shared

    private func command(_ name: String) -> CLI.Command {
        let found = cli.commands.first { $0.name == name }
        guard let found else {
            Issue.record("no command named \(name)")
            return cli.commands[0]
        }
        return found
    }

    @Test func commandTable() {
        let names = cli.commands.map(\.name)
        for name in ["help", "skill", "version", "doctor", "list", "snapshot", "catalog", "push", "append", "finish", "open", "remove", "theme", "show", "export", "preview"] {
            #expect(names.contains(name), "missing command \(name)")
        }
        #expect(command("push").risk == .local)
        #expect(command("append").risk == .local)
        #expect(command("finish").risk == .local)
        #expect(command("open").risk == .local)
        #expect(command("remove").risk == .local)
        #expect(command("theme").risk == .local)
        #expect(command("list").risk == .read)
        #expect(command("catalog").risk == .read)
        #expect(command("preview").risk == .read)
        #expect(command("export").risk == .read)
        #expect(Set(command("preview").options.map(\.name)) == ["out", "width", "appearance"])
        #expect(Set(command("push").options.map(\.name)) == ["site", "report"])
    }

    @Test func skillGuideIsGeneratedFromTheRegistryAndTerminated() {
        let guide = cli.skillText()
        #expect(guide.hasPrefix("[\(AppInfo.commandName):skill] \(AppInfo.commandName) usage guide v\(AppInfo.version)"))
        #expect(guide.hasSuffix("[\(AppInfo.commandName):skill] end of guide v\(AppInfo.version)"))
        for command in cli.commands {
            #expect(guide.contains(command.usage))
        }
        // The guide names the refusals an agent can branch on.
        for reason in ["unknown-report", "ambiguous-report", "invalid-document", "wrong-format", "not-permitted"] {
            #expect(guide.contains(reason))
        }
        // It carries the vocabulary and the format notes, so one read is enough.
        #expect(guide.contains(ReportCatalog.text))
        #expect(guide.contains("LineChart(data: array of {x, y} rows"))
        #expect(guide.contains("Table(columns*: "))
        #expect(guide.contains("$bindState"))
        #expect(guide.contains("--report <id>"))
    }

    @Test func helpListsEveryCommand() {
        let help = cli.helpText(for: nil)
        for command in cli.commands {
            #expect(help.contains(command.usage))
        }
        let one = cli.helpText(for: command("theme"))
        #expect(one.contains("theme <system|light|dark>"))
        #expect(one.contains("risk: local"))
    }

    // MARK: Messages

    @Test func refusalMessages() {
        #expect(cli.message(for: .unknownReport) == "no report matches")
        #expect(cli.message(for: .ambiguousReport).contains("use the id"))
        #expect(cli.message(for: .invalidDocument.with(detail: "not JSON")).contains("not JSON"))
        #expect(cli.message(for: .wrongFormat.with(detail: "the report is a spec document")).contains("spec document"))
        #expect(cli.message(for: .notPermitted) == "refused: not permitted")
        #expect(cli.rpcMessage(for: .invalidParams.with(detail: "text")) == "bad request: text")
        // An ambiguous title lists the candidates.
        let ids = [UUID().uuidString, UUID().uuidString]
        #expect(cli.message(for: AgentFailure.ambiguousReport.with(candidates: ids)).hasSuffix("\n  \(ids[0])\n  \(ids[1])"))
    }

    @Test func protocolErrorsAndExitCodes() {
        let unknown = AgentFailure.methodNotFound.with(detail: "theme")
        #expect(cli.rpcMessage(for: unknown).contains("does not know theme"))
        #expect(cli.exitCode(for: unknown) == CLI.ExitCode.unreachable)
        #expect(cli.exitCode(for: .invalidParams) == CLI.ExitCode.failure)
        #expect(cli.exitCode(for: .handlerUnavailable) == CLI.ExitCode.failure)
    }

    // MARK: Rendering

    @Test func renderSnapshot() {
        let weekly = AgentCommands.ReportSummary(
            id: "aaaa", title: "Weekly", site: "example.com", format: "spec", complete: true,
            elements: 17, issues: 2, createdAt: Date(), updatedAt: Date()
        )
        let dive = AgentCommands.ReportSummary(
            id: "bbbb", title: "Deep-dive", site: nil, format: "stream", complete: false,
            elements: 4, issues: nil, createdAt: Date(), updatedAt: Date()
        )
        let snapshot = AgentCommands.Snapshot(
            appVersion: "0.1", protocolVersion: "1.0",
            selectedID: "aaaa", selectedTitle: "Weekly", theme: "dark", language: "en", reports: [weekly, dive]
        )
        let text = AgentCLI.render(snapshot)
        let pad = cli.pad
        #expect(text.contains("selected: Weekly (aaaa)"))
        #expect(text.contains("theme: dark  language: en"))
        #expect(text.contains("* \(pad("Weekly", 9))  aaaa  \(pad("example.com", 16))  \(pad("spec", 6))  17 elements, 2 issues"))
        #expect(text.contains("  \(pad("Deep-dive", 9))  bbbb  \(pad("-", 16))  \(pad("stream", 6))  streaming, 4 elements"))
        #expect(AgentCLI.render(AgentCommands.Snapshot(
            appVersion: "0.1", protocolVersion: "1.0", selectedID: nil, selectedTitle: nil,
            theme: "system", language: "en", reports: []
        )).contains("(no reports)"))
    }

    @Test func renderReply() {
        func reply(_ detail: String, complete: Bool = true, issues: [AgentCommands.IssueSummary] = [], patches: Int = 0) -> AgentCommands.ReportReply {
            AgentCommands.ReportReply(
                ok: true, detail: detail,
                report: AgentCommands.ReportSummary(
                    id: "abcd", title: "Weekly", site: "example.com", format: patches > 0 ? "stream" : "spec",
                    complete: complete, elements: 3, issues: issues.count, createdAt: Date(), updatedAt: Date()
                ),
                issues: issues, patches: patches
            )
        }
        let created = AgentCLI.render(reply("created"))
        #expect(created.hasPrefix("Created \"Weekly\" (id abcd)"))
        #expect(created.contains("  spec, 3 elements, example.com"))
        #expect(created.contains("  No issues."))

        let replaced = AgentCLI.render(reply("replaced", issues: [
            AgentCommands.IssueSummary(severity: "warning", code: "unknown_component", message: "Element \"kpi\" uses \"Sparkline\"", elementKey: "kpi"),
        ]))
        #expect(replaced.hasPrefix("Replaced "))
        #expect(replaced.contains("  1 issue:"))
        #expect(replaced.contains("  warning  unknown_component  kpi: Element \"kpi\" uses \"Sparkline\""))

        let appended = AgentCLI.render(reply("appended", complete: false, patches: 12))
        #expect(appended.hasPrefix("Appended to "))
        #expect(appended.contains("  stream, 3 elements, 12 patches, still streaming, example.com"))
        #expect(appended.contains("finish abcd"))
        #expect(appended.contains("checked when the report is finished"))

        #expect(AgentCLI.render(reply("finished")).hasPrefix("Finished "))
    }

    @Test @MainActor func renderCatalog() {
        let handler = AgentRequestHandler()
        let text = AgentCLI.render(handler.catalogReply)
        #expect(text.hasPrefix("Catalog \"\(ReportCatalog.name)\""))
        #expect(text.contains("BarChart(data: array of {x, y} rows"))
        #expect(text.contains("Table(columns*: "))
        #expect(text.contains("Actions on Button (on.press): pushState, removeState, setState."))
        #expect(text.contains("Every element may also carry:"))
    }

    // MARK: Argument parsing

    @Test func recognizesCommandsAndAliases() {
        guard case .run(let list) = cli.parse(["TrafficReportApp", "list"]) else {
            Issue.record("list should run")
            return
        }
        #expect(list.command.name == "list")
        #expect(list.arguments.isEmpty)
        #expect(list.json == false)

        for alias in ["-h", "--help"] {
            guard case .run(let help) = cli.parse(["TrafficReportApp", alias]) else {
                Issue.record("\(alias) should run help")
                return
            }
            #expect(help.command.name == "help")
        }
        guard case .run(let legacy) = cli.parse(["TrafficReportApp", "--list"]) else {
            Issue.record("--list should run list")
            return
        }
        #expect(legacy.command.name == "list")
    }

    @Test func parsesPushWithOptionsAndStdin() {
        guard case .run(let push) = cli.parse([
            "TrafficReportApp", "push", "Weekly traffic", "report.json", "--site", "example.com", "--json",
        ]) else {
            Issue.record("push should run")
            return
        }
        #expect(push.command.name == "push")
        #expect(push.arguments == ["Weekly traffic", "report.json"])
        #expect(push.option("site") == "example.com")
        #expect(push.option("report") == nil)
        #expect(push.json)

        guard case .run(let replace) = cli.parse(["TrafficReportApp", "push", "Weekly", "--report", "abcd", "--site", "x.com"]) else {
            Issue.record("push with --report should run")
            return
        }
        #expect(replace.arguments == ["Weekly"])
        #expect(replace.option("report") == "abcd")
        // A file of "-" reads stdin; so does leaving it out.
        for args in [["TrafficReportApp", "push", "Weekly", "-"], ["TrafficReportApp", "push", "Weekly"]] {
            guard case .run(let invocation) = cli.parse(args) else {
                Issue.record("\(args) should run")
                return
            }
            #expect(invocation.arguments.count <= 2)
        }
    }

    @Test func usageErrors() {
        #expect(cli.parse(["TrafficReportApp", "list", "--bogus"]) == .invalid("unknown option --bogus for list"))
        #expect(cli.parse(["TrafficReportApp", "push", "T", "--site"]) == .invalid("--site needs a domain"))
        #expect(cli.parse(["TrafficReportApp", "catalog", "--site", "x"]) == .invalid("catalog does not take --site"))
        // A missing or extra positional is a usage error, never a silent GUI launch.
        #expect(cli.parse(["TrafficReportApp", "push"]) == .invalid("push needs at least 1 arguments"))
        #expect(cli.parse(["TrafficReportApp", "append", "a", "b", "c"]) == .invalid("append takes at most 2 arguments"))
        #expect(cli.parse(["TrafficReportApp", "finish"]) == .invalid("finish needs an argument"))
        #expect(cli.parse(["TrafficReportApp", "open", "a", "b"]) == .invalid("open takes only one argument"))
        #expect(cli.parse(["TrafficReportApp", "show", "now"]) == .invalid("show takes no arguments"))
    }

    @Test func unknownArgumentsFallThroughToTheGui() {
        #expect(cli.parse([]) == .gui)
        #expect(cli.parse(["TrafficReportApp"]) == .gui)
        #expect(cli.parse(["TrafficReportApp", "-psn_0_123456"]) == .gui)
        #expect(cli.parse(["TrafficReportApp", "/tmp/report.json", "--flag"]) == .gui)
        #expect(cli.parse(["TrafficReportApp", "push", "T"]) != .gui)
    }

    @Test func caseSensitiveLikeUnixTools() {
        #expect(cli.parse(["TrafficReportApp", "List"]) == .gui)
        #expect(cli.parse(["TrafficReportApp", "PUSH", "T"]) == .gui)
    }
}

