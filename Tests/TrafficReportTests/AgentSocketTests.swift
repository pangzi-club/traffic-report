import Foundation
import MSP
import Testing
@testable import TrafficReport

/// trafficreportctl against a real Unix socket: the app-side server with a
/// handler wired to a temporary store, and the CLI-side client. The wire, the
/// framing and the stale-file rules are covered by MSP's own suite.
@MainActor
struct AgentSocketTests {
    private func makeSocketURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("agent-\(UUID().uuidString.prefix(8)).sock")
    }

    private func decode<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
        try #require(JSONCoding.decode(type, from: data))
    }

    /// The client is synchronous by design (it is its own process in
    /// production); here it must not block the main actor, because the
    /// server routes every request through main.
    private func send(
        _ request: AgentRequest,
        socketURL: URL,
        timeout: TimeInterval = 10
    ) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(with: Result {
                    try AgentSocketClient.send(
                        request,
                        socketURL: socketURL,
                        timeout: timeout,
                        launchesApp: false
                    )
                })
            }
        }
    }

    private func waitUntil(
        _ condition: @escaping () -> Bool,
        timeout: TimeInterval = 5
    ) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        throw TimeoutError()
    }

    @Test func roundTripOverARealSocket() async throws {
        let socketURL = makeSocketURL()
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AgentSocketTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = ReportStore(directory: directory)
        let weekly = try store.add(title: "Weekly", site: "example.com", text: ReportSamples.weekly)
        var selected: [UUID] = []
        var shown = 0
        var handler = AgentRequestHandler()
        handler.reports = { store.reports }
        handler.selectedReportID = { selected.last }
        handler.selectReport = { selected.append($0) }
        handler.showWindow = { shown += 1 }
        handler.addReport = { title, site, text in try store.add(title: title, site: site, text: text) }
        handler.removeReport = { store.remove($0) }
        handler.currentTheme = { .light }

        let server = AgentServer(socketURL: socketURL)
        server.provide { await handler.handle($0) }
        server.start()
        #expect(server.isListening)
        defer { server.stop() }

        let hello = try decode(AgentCommands.Hello.self, try await send(.init(method: .ping), socketURL: socketURL))
        #expect(hello.appVersion == AppInfo.version)
        #expect(hello.pid == ProcessInfo.processInfo.processIdentifier)

        let list = try decode(AgentCommands.ReportList.self, try await send(.init(method: .reports), socketURL: socketURL))
        #expect(list.reports.map(\.id) == [weekly.id.uuidString])
        #expect(list.reports[0].elements == 17)

        let snapshot = try decode(AgentCommands.Snapshot.self, try await send(.init(method: .snapshot), socketURL: socketURL))
        #expect(snapshot.reports.count == 1)
        #expect(snapshot.theme == "light")

        let pushed = try decode(
            AgentCommands.ReportReply.self,
            try await send(.init(method: .push, title: "Other", text: ReportSamples.broken), socketURL: socketURL)
        )
        #expect(pushed.detail == "created")
        #expect(pushed.issues.count >= 2)

        let selectReply = try decode(
            AgentCommands.Result.self,
            try await send(.init(method: .open, report: "Weekly"), socketURL: socketURL)
        )
        #expect(selectReply.detail == "selected")
        #expect(selected == [weekly.id])
        // open never raises the window; show does.
        #expect(shown == 0)
        let showReply = try decode(AgentCommands.Result.self, try await send(.init(method: .show), socketURL: socketURL))
        #expect(showReply.detail == "shown")
        #expect(shown == 1)

        // Refusals come back as typed failures, not dropped connections.
        do {
            _ = try await send(.init(method: .open, report: "nope"), socketURL: socketURL)
            Issue.record("an unknown report should be refused")
        } catch {
            #expect((error as? AgentSocketClient.ClientError)?.refusalReason == "unknown-report")
        }
        let afterRefusal = try decode(
            AgentCommands.Hello.self,
            try await send(.init(method: .ping), socketURL: socketURL)
        )
        #expect(afterRefusal.appVersion == AppInfo.version)

        // Every call is one connection; the count drains when it closes.
        try await waitUntil { server.connectionCount == 0 }

        server.stop()
        #expect(FileManager.default.fileExists(atPath: socketURL.path) == false)
    }

    @Test func aLargeReportArrivesWhole() async throws {
        let socketURL = makeSocketURL()
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AgentSocketTests-large-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = ReportStore(directory: directory)
        var handler = AgentRequestHandler()
        handler.addReport = { title, site, text in try store.add(title: title, site: site, text: text) }

        let server = AgentServer(socketURL: socketURL)
        server.provide { await handler.handle($0) }
        server.start()
        defer { server.stop() }

        // A few hundred rows of chart data, well past one socket read.
        let rows = (0..<400).map { "{\"x\": \"day \($0)\", \"y\": \($0 * 7 % 300)}" }.joined(separator: ", ")
        let text = """
        {"root": "main", "elements": {
          "main": {"type": "Column", "children": ["title", "chart"]},
          "title": {"type": "Heading", "props": {"text": "\(String(repeating: "Long title ", count: 40))"}},
          "chart": {"type": "LineChart", "props": {"data": [\(rows)]}}
        }}
        """
        #expect(text.utf8.count > 10_000)

        let reply = try decode(
            AgentCommands.ReportReply.self,
            try await send(.init(method: .push, title: "Big", site: "example.com", text: text), socketURL: socketURL, timeout: 20)
        )
        #expect(reply.detail == "created")
        #expect(reply.report.elements == 3)
        #expect(store.reports.first?.text == text)
    }

    private struct TimeoutError: Error {}
}

private extension AgentSocketClient.ClientError {
    var refusalReason: String? {
        if case .refused(let failure) = self { return failure.reason }
        return nil
    }
}

