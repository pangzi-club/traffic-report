import Foundation
import JSONRenderCore
import MSP
import Testing
@testable import TrafficReport

/// The trafficreportctl handler against a real store in a temporary folder;
/// no socket, no real home directory.
@MainActor
struct AgentRequestHandlerTests {
    private typealias Failure = AgentFailure

    private func makeDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("AgentRequestHandlerTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// A handler wired to a store the way the app wires it, plus a record of
    /// the selection and window calls.
    @MainActor
    private final class Harness {
        let store: ReportStore
        var selected: [UUID] = []
        var shown = 0
        var handler = AgentRequestHandler()

        init(directory: URL) {
            store = ReportStore(directory: directory)
            handler.reports = { [store] in store.reports }
            handler.selectedReportID = { [self] in selected.last }
            handler.selectReport = { [self] id in selected.append(id) }
            handler.showWindow = { [self] in shown += 1 }
            handler.addReport = { [store] title, site, text in
                try store.add(title: title, site: site, text: text)
            }
            handler.replaceReport = { [store] id, title, site, text in
                try store.replace(id, title: title, site: site, text: text)
            }
            handler.appendToReport = { [store] id, chunk in
                try store.append(id, chunk: chunk)
            }
            handler.finishReport = { [store] id in
                try store.finish(id)
            }
            handler.removeReport = { [store] id in store.remove(id) }
        }
    }

    private func decode<T: Decodable>(_ type: T.Type, _ result: Result<Data, Failure>) throws -> T {
        if case .failure(let failure) = result {
            Issue.record("expected a reply, got \(failure.reason)")
        }
        return try #require(JSONCoding.decode(type, from: try result.get()))
    }

    private func failureReason(_ result: Result<Data, Failure>) -> String? {
        if case .failure(let failure) = result { return failure.reason }
        return nil
    }

    private func failure(_ result: Result<Data, Failure>) -> Failure? {
        if case .failure(let failure) = result { return failure }
        return nil
    }

    // MARK: Basics

    @Test("preview renders a report to PNG in the Previews folder, or the file asked for")
    func preview() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let harness = Harness(directory: directory)
        let added = try harness.store.add(title: "Weekly", site: "example.com", text: ReportSamples.weekly)
        let previews = directory.appendingPathComponent("Previews", isDirectory: true)
        harness.handler.previewDirectory = { previews }
        var rendered: [(UUID, CGFloat, Bool?)] = []
        harness.handler.renderPreview = { report, width, dark in
            rendered.append((report.id, width, dark))
            return Data([0x89, 0x50, 0x4E, 0x47])
        }

        let reply = try decode(
            AgentCommands.PreviewReply.self,
            await harness.handler.handle(.init(method: .preview, report: "Weekly"))
        )
        #expect(rendered.count == 1)
        #expect(rendered[0].0 == added.id && rendered[0].1 == 860 && rendered[0].2 == nil)
        #expect(reply.path == previews.appendingPathComponent("\(added.id.uuidString).png").path)
        #expect(reply.id == added.id.uuidString && reply.title == "Weekly" && reply.ok)
        #expect(FileManager.default.fileExists(atPath: reply.path))

        let out = directory.appendingPathComponent("elsewhere/weekly.png")
        let second = try decode(
            AgentCommands.PreviewReply.self,
            await harness.handler.handle(.init(method: .preview, report: added.id.uuidString, width: 5000, out: out.path, dark: true))
        )
        #expect(second.path == out.path)
        #expect(rendered[1].1 == 2400 && rendered[1].2 == true)
        #expect(FileManager.default.fileExists(atPath: out.path))

        #expect(failureReason(await harness.handler.handle(.init(method: .preview, report: "nope"))) == "unknown-report")
    }

    @Test("export prints a spec as pushed and a stream as the spec it has built")
    func export() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let harness = Harness(directory: directory)
        let spec = try harness.store.add(title: "Weekly", site: "example.com", text: ReportSamples.weekly)
        let stream = try harness.store.add(title: "Deep-dive", site: nil, text: ReportSamples.weeklyStream)

        let first = try decode(
            AgentCommands.ExportReply.self,
            await harness.handler.handle(.init(method: .export, report: "Weekly"))
        )
        #expect(first.ok && first.id == spec.id.uuidString && first.title == "Weekly" && first.site == "example.com")
        #expect(first.format == "spec" && first.elements == ReportDocument.elementCount(of: spec))
        #expect(first.text == ReportSamples.weekly)

        let second = try decode(
            AgentCommands.ExportReply.self,
            await harness.handler.handle(.init(method: .export, report: stream.id.uuidString))
        )
        #expect(second.format == "stream" && second.site == nil)
        #expect(second.elements == ReportDocument.elementCount(of: spec))
        #expect(second.text.hasPrefix("{\n  \"elements\" : {"))
        let json = try #require(JSONValue.decode(second.text))
        #expect(json.objectValue?["root"]?.stringValue == "main")
        #expect(json.objectValue?["elements"]?.objectValue?.count == ReportDocument.elementCount(of: spec))
        let rebuilt = try ReportDocument.compile(second.text, format: .spec)
        let streamed = try ReportDocument.compile(ReportSamples.weeklyStream, format: .stream)
        #expect(rebuilt.spec == streamed.spec)

        #expect(failureReason(await harness.handler.handle(.init(method: .export, report: "nope"))) == "unknown-report")
    }

    @Test("ping carries the app and protocol versions and this pid")
    func ping() async throws {
        let hello = try decode(AgentCommands.Hello.self, await AgentRequestHandler().handle(.init(method: .ping)))
        #expect(hello.appVersion == AppInfo.version)
        #expect(hello.protocolVersion == AgentProtocolVersion.description)
        #expect(hello.pid == ProcessInfo.processInfo.processIdentifier)
    }

    @Test("the snapshot reports the selection, theme, language and every report")
    func snapshotMirrorsState() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let harness = Harness(directory: directory)
        let weekly = try harness.store.add(title: "Weekly", site: "example.com", text: ReportSamples.weekly)
        _ = try harness.store.add(title: "Deep-dive", text: ReportSamples.weeklyStreamPrefix, isComplete: false)
        harness.selected = [weekly.id]
        harness.handler.currentTheme = { .dark }
        harness.handler.currentLanguage = { .simplifiedChinese }

        let snapshot = try decode(AgentCommands.Snapshot.self, await harness.handler.handle(.init(method: .snapshot)))
        #expect(snapshot.selectedID == weekly.id.uuidString)
        #expect(snapshot.selectedTitle == "Weekly")
        #expect(snapshot.theme == "dark")
        #expect(snapshot.language == "zh-Hans")
        #expect(snapshot.reports.map(\.title) == ["Deep-dive", "Weekly"])
        #expect(snapshot.reports[0].complete == false)
        #expect(snapshot.reports[0].issues == nil)
        #expect(snapshot.reports[1].format == "spec")
        #expect(snapshot.reports[1].elements == 22)
        #expect(snapshot.reports[1].issues == 0)
        #expect(snapshot.reports[1].site == "example.com")
    }

    @Test("a snapshot with no selection and no reports reports exactly that")
    func emptySnapshot() async throws {
        let snapshot = try decode(AgentCommands.Snapshot.self, await AgentRequestHandler().handle(.init(method: .snapshot)))
        #expect(snapshot.selectedID == nil)
        #expect(snapshot.selectedTitle == nil)
        #expect(snapshot.theme == "system")
        #expect(snapshot.reports.isEmpty)
    }

    @Test("reports and catalog answer without a selection")
    func reads() async throws {
        let directory = try makeDirectory()
        let harness = Harness(directory: directory)
        _ = try harness.store.add(title: "Weekly", text: ReportSamples.weekly)

        let list = try decode(AgentCommands.ReportList.self, await harness.handler.handle(.init(method: .reports)))
        #expect(list.reports.map(\.title) == ["Weekly"])

        let catalog = try decode(AgentCommands.CatalogReply.self, await harness.handler.handle(.init(method: .catalog)))
        #expect(catalog.name == ReportCatalog.name)
        #expect(catalog.components.contains { $0.name == "LineChart" })
        #expect(catalog.actions.contains("setState"))
    }

    // MARK: Push

    @Test("push adds a spec, reports it with its issues, and selects nothing by itself")
    func pushCreates() async throws {
        let directory = try makeDirectory()
        let harness = Harness(directory: directory)
        let reply = try decode(
            AgentCommands.ReportReply.self,
            await harness.handler.handle(.init(method: .push, title: "Weekly", site: "example.com", text: ReportSamples.weekly))
        )
        #expect(reply.detail == "created")
        #expect(reply.report.title == "Weekly")
        #expect(reply.report.format == "spec")
        #expect(reply.report.complete)
        #expect(reply.report.elements == 22)
        #expect(reply.issues.isEmpty)
        #expect(reply.patches == 0)
        #expect(harness.store.reports.map(\.title) == ["Weekly"])
        #expect(harness.selected.isEmpty)
    }

    @Test("push with a report replaces that spec in place and returns its issues")
    func pushReplaces() async throws {
        let directory = try makeDirectory()
        let harness = Harness(directory: directory)
        let first = try decode(
            AgentCommands.ReportReply.self,
            await harness.handler.handle(.init(method: .push, title: "Weekly", site: "example.com", text: ReportSamples.weekly))
        )
        let second = try decode(
            AgentCommands.ReportReply.self,
            await harness.handler.handle(.init(
                method: .push, report: first.report.id, title: "Weekly, fixed", site: "example.org", text: ReportSamples.broken
            ))
        )
        #expect(second.detail == "replaced")
        #expect(second.report.id == first.report.id)
        #expect(second.report.title == "Weekly, fixed")
        #expect(second.report.site == "example.org")
        #expect(second.issues.contains { $0.code == "unknown_component" })
        #expect(harness.store.reports.count == 1)

        // Replacing by title works too.
        let third = try decode(
            AgentCommands.ReportReply.self,
            await harness.handler.handle(.init(method: .push, report: "Weekly, fixed", title: "Weekly, fixed", text: ReportSamples.weekly))
        )
        #expect(third.detail == "replaced")
        #expect(third.report.id == first.report.id)
    }

    @Test("push a stream keeps it open; append grows it; finish closes it and checks it")
    func streamLifecycle() async throws {
        let directory = try makeDirectory()
        let harness = Harness(directory: directory)
        // The first chunk ends on a line boundary, newline included: the
        // handler must keep that newline so the next chunk starts a new line.
        let lines = ReportSamples.weeklyStream.split(separator: "\n", omittingEmptySubsequences: false)
        let prefix = lines.prefix(7).joined(separator: "\n") + "\n"
        #expect(prefix.hasSuffix("\n"))
        let pushed = try decode(
            AgentCommands.ReportReply.self,
            await harness.handler.handle(.init(method: .push, title: "Deep-dive", site: "example.com", text: prefix))
        )
        #expect(pushed.detail == "created")
        #expect(pushed.report.format == "stream")
        #expect(pushed.report.complete == false)
        #expect(pushed.patches > 0)
        #expect(pushed.report.elements < 22)
        #expect(pushed.issues.isEmpty)

        let rest = lines.dropFirst(7).joined(separator: "\n")
        let appended = try decode(
            AgentCommands.ReportReply.self,
            await harness.handler.handle(.init(method: .append, report: pushed.report.id, text: rest))
        )
        #expect(appended.detail == "appended")
        #expect(appended.report.complete == false)
        #expect(appended.report.elements == 22)

        let finished = try decode(
            AgentCommands.ReportReply.self,
            await harness.handler.handle(.init(method: .finish, report: "Deep-dive"))
        )
        #expect(finished.detail == "finished")
        #expect(finished.report.complete)
        #expect(finished.issues.isEmpty)
        #expect(harness.store.report(id: UUID(uuidString: pushed.report.id)!)?.isComplete == true)
    }

    @Test("push refuses a missing title or document, a bad document, and the wrong format")
    func pushRefusals() async throws {
        let directory = try makeDirectory()
        let harness = Harness(directory: directory)
        let stream = try harness.store.add(title: "Stream", text: ReportSamples.weeklyStreamPrefix, isComplete: false)
        let spec = try harness.store.add(title: "Spec", text: ReportSamples.weekly)

        #expect(failureReason(await harness.handler.handle(.init(method: .push, text: "{}"))) == "invalid-params")
        #expect(failureReason(await harness.handler.handle(.init(method: .push, title: "  ", text: "{}"))) == "invalid-params")
        #expect(failureReason(await harness.handler.handle(.init(method: .push, title: "T"))) == "invalid-params")
        #expect(failureReason(await harness.handler.handle(.init(method: .push, title: "T", text: "  "))) == "invalid-params")

        let bad = failure(await harness.handler.handle(.init(method: .push, title: "T", text: "hello")))
        #expect(bad?.reason == "invalid-document")
        #expect(bad?.detail?.contains("not valid JSON") == true)

        #expect(failureReason(await harness.handler.handle(.init(
            method: .push, report: stream.id.uuidString, title: "T", text: ReportSamples.weekly
        ))) == "wrong-format")
        #expect(failureReason(await harness.handler.handle(.init(
            method: .push, report: spec.id.uuidString, title: "T", text: ReportSamples.weeklyStream
        ))) == "wrong-format")
        #expect(failureReason(await harness.handler.handle(.init(
            method: .push, report: UUID().uuidString, title: "T", text: ReportSamples.weekly
        ))) == "unknown-report")
        #expect(harness.store.reports.count == 2)
    }

    // MARK: open, remove, show, theme

    @Test("open selects without showing, remove deletes, show reaches the window")
    func openRemoveShow() async throws {
        let directory = try makeDirectory()
        let harness = Harness(directory: directory)
        let weekly = try harness.store.add(title: "Weekly", text: ReportSamples.weekly)
        _ = try harness.store.add(title: "Other", text: ReportSamples.weekly)

        let opened = try decode(AgentCommands.Result.self, await harness.handler.handle(.init(method: .open, report: "Weekly")))
        #expect(opened.detail == "selected")
        #expect(opened.id == weekly.id.uuidString)
        #expect(harness.selected == [weekly.id])
        #expect(harness.shown == 0)

        let shown = try decode(AgentCommands.Result.self, await harness.handler.handle(.init(method: .show)))
        #expect(shown.detail == "shown")
        #expect(harness.shown == 1)

        let removed = try decode(
            AgentCommands.Result.self,
            await harness.handler.handle(.init(method: .remove, report: weekly.id.uuidString))
        )
        #expect(removed.detail == "removed")
        #expect(removed.title == "Weekly")
        #expect(harness.store.reports.map(\.title) == ["Other"])

        #expect(failureReason(await harness.handler.handle(.init(method: .open, report: "Weekly"))) == "unknown-report")
        #expect(failureReason(await harness.handler.handle(.init(method: .remove))) == "unknown-report")
    }

    @Test("a title shared by two reports is ambiguous and lists the candidates")
    func ambiguousTitle() async throws {
        let directory = try makeDirectory()
        let harness = Harness(directory: directory)
        let first = try harness.store.add(title: "Weekly", text: ReportSamples.weekly)
        let second = try harness.store.add(title: "Weekly", text: ReportSamples.weekly)

        let failure = failure(await harness.handler.handle(.init(method: .open, report: "Weekly")))
        #expect(failure?.reason == "ambiguous-report")
        #expect(Set(failure?.candidates ?? []) == [first.id.uuidString, second.id.uuidString])
        #expect(harness.selected.isEmpty)
    }

    @Test("append and finish refuse a spec report and an unknown one")
    func appendFinishRefusals() async throws {
        let directory = try makeDirectory()
        let harness = Harness(directory: directory)
        let spec = try harness.store.add(title: "Spec", text: ReportSamples.weekly)

        #expect(failureReason(await harness.handler.handle(.init(method: .append, report: "Spec", text: "{}"))) == "wrong-format")
        #expect(failureReason(await harness.handler.handle(.init(method: .finish, report: spec.id.uuidString))) == "wrong-format")
        #expect(failureReason(await harness.handler.handle(.init(method: .append, report: "nope", text: "{}"))) == "unknown-report")
        #expect(failureReason(await harness.handler.handle(.init(method: .append, report: "Spec", text: ""))) == "invalid-params")
    }

    @Test("theme switches the stored preference and rejects unknown values")
    func themeSwitch() async throws {
        var current = ThemePreference.system
        var handler = AgentRequestHandler()
        handler.currentTheme = { current }
        handler.setTheme = { current = $0 }

        let reply = try decode(AgentCommands.ThemeReply.self, await handler.handle(.init(method: .theme, theme: "dark")))
        #expect(reply.theme == "dark")
        #expect(current == .dark)

        #expect(failureReason(await handler.handle(.init(method: .theme, theme: "blue"))) == "invalid-params")
        #expect(failureReason(await handler.handle(.init(method: .theme))) == "invalid-params")
    }

    @Test("store errors map onto the wire's refusals")
    func errorMapping() {
        #expect(AgentRequestHandler.failure(for: ReportStore.LookupError.unknown) == .unknownReport)
        #expect(AgentRequestHandler.failure(for: ReportStore.StoreError.notFound) == .unknownReport)
        let ambiguous = AgentRequestHandler.failure(for: ReportStore.LookupError.ambiguous([UUID(), UUID()]))
        #expect(ambiguous.reason == "ambiguous-report")
        #expect(ambiguous.candidates?.count == 2)
        let invalid = AgentRequestHandler.failure(for: ReportStore.StoreError.invalidDocument("why"))
        #expect(invalid.reason == "invalid-document")
        #expect(invalid.detail == "why")
        #expect(AgentRequestHandler.failure(for: ReportStore.StoreError.wrongFormat(.stream)).reason == "wrong-format")
    }
}

