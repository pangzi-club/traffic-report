import Foundation
import Testing
@testable import TrafficReport

/// The store against a temporary folder: every change lands in a file and
/// survives a relaunch.
@MainActor
struct ReportStoreTests {
    private func makeDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("ReportStoreTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test("a spec is added as complete, detected from its text, and persisted")
    func addSpec() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ReportStore(directory: directory)
        #expect(store.reports.isEmpty)

        let report = try store.add(title: "  Weekly traffic  ", site: " example.com ", text: ReportSamples.weekly)
        #expect(report.title == "Weekly traffic")
        #expect(report.site == "example.com")
        #expect(report.format == .spec)
        #expect(report.isComplete)
        #expect(store.reports.map(\.id) == [report.id])
        #expect(FileManager.default.fileExists(atPath: directory.appendingPathComponent("\(report.id.uuidString).json").path))

        let relaunched = ReportStore(directory: directory)
        #expect(relaunched.reports.map(\.id) == [report.id])
        #expect(relaunched.reports.first?.title == report.title)
        #expect(relaunched.reports.first?.text == report.text)
        #expect(relaunched.reports.first?.site == report.site)
    }

    @Test("a stream is added open, appended chunk by chunk and finished")
    func streamLifecycle() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ReportStore(directory: directory)
        let prefix = ReportSamples.weeklyStreamPrefix
        let report = try store.add(title: "Deep-dive", site: "example.com", text: prefix, isComplete: false)
        #expect(report.format == .stream)
        #expect(report.isComplete == false)
        let before = ReportDocument.elementCount(of: report)

        let rest = String(ReportSamples.weeklyStream.dropFirst(prefix.count))
        try store.append(report.id, chunk: rest)
        let appended = try #require(store.report(id: report.id))
        #expect(appended.text == ReportSamples.weeklyStream)
        #expect(appended.isComplete == false)
        #expect(ReportDocument.elementCount(of: appended) == 22)
        #expect(ReportDocument.elementCount(of: appended) > before)

        try store.finish(report.id)
        #expect(store.report(id: report.id)?.isComplete == true)
        // Finishing twice is harmless.
        try store.finish(report.id)
    }

    @Test("formats cannot be mixed: replace a stream or append to a spec")
    func formatGuards() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ReportStore(directory: directory)
        let spec = try store.add(title: "Spec", text: ReportSamples.weekly)
        let stream = try store.add(title: "Stream", text: ReportSamples.weeklyStreamPrefix, isComplete: false)

        #expect(throws: ReportStore.StoreError.wrongFormat(.spec)) {
            try store.append(spec.id, chunk: ReportSamples.weeklyStream)
        }
        #expect(throws: ReportStore.StoreError.wrongFormat(.stream)) {
            try store.replace(stream.id, text: ReportSamples.weekly)
        }
        #expect(throws: ReportStore.StoreError.wrongFormat(.stream)) {
            try store.replace(spec.id, text: ReportSamples.weeklyStream)
        }
        // Finishing a spec is refused with the report's own format.
        #expect(throws: ReportStore.StoreError.wrongFormat(.spec)) {
            try store.finish(spec.id)
        }
        #expect(throws: ReportStore.StoreError.notFound) {
            try store.replace(UUID(), text: ReportSamples.weekly)
        }
    }

    @Test("a stream pushed without a completeness flag stays open; a spec is complete")
    func defaultCompleteness() throws {
        let directory = try makeDirectory()
        let store = ReportStore(directory: directory)
        #expect(try store.add(title: "Spec", text: ReportSamples.weekly).isComplete)
        #expect(try store.add(title: "Stream", text: ReportSamples.weeklyStreamPrefix).isComplete == false)
        // A person opening a whole file gets a finished report.
        #expect(try store.add(title: "File", text: ReportSamples.weeklyStream, isComplete: true).isComplete)
    }

    @Test("replace swaps the document, title and site in place")
    func replace() throws {
        let directory = try makeDirectory()
        let store = ReportStore(directory: directory)
        let report = try store.add(title: "Old", site: "old.com", text: ReportSamples.weekly)
        try store.replace(report.id, title: "New", site: "new.com", text: ReportSamples.broken)
        let updated = try #require(store.report(id: report.id))
        #expect(updated.title == "New")
        #expect(updated.site == "new.com")
        #expect(updated.text == ReportSamples.broken)
        #expect(updated.updatedAt >= report.updatedAt)
        #expect(store.reports.count == 1)
    }

    @Test("documents that are not reports are refused before anything is stored")
    func refusesInvalidDocuments() throws {
        let directory = try makeDirectory()
        let store = ReportStore(directory: directory)
        for text in ["", "   ", "hello", "{\"hello\": 1}"] {
            #expect(throws: ReportStore.StoreError.self) {
                try store.add(title: "Bad", text: text)
            }
        }
        #expect(store.reports.isEmpty)
    }

    @Test("reports are found by id or unique title, and ambiguous titles are reported")
    func lookup() throws {
        let directory = try makeDirectory()
        let store = ReportStore(directory: directory)
        let weekly = try store.add(title: "Weekly", text: ReportSamples.weekly)
        let other = try store.add(title: "Other", text: ReportSamples.weekly)
        let weeklyAgain = try store.add(title: "Weekly", text: ReportSamples.weekly)

        guard case .success(let byID) = store.lookup(weekly.id.uuidString) else {
            Issue.record("id lookup should succeed")
            return
        }
        #expect(byID.id == weekly.id)
        guard case .success(let byTitle) = store.lookup("Other") else {
            Issue.record("unique title lookup should succeed")
            return
        }
        #expect(byTitle.id == other.id)
        guard case .failure(.ambiguous(let ids)) = store.lookup("Weekly") else {
            Issue.record("shared title should be ambiguous")
            return
        }
        #expect(Set(ids) == [weekly.id, weeklyAgain.id])
        guard case .failure(.unknown) = store.lookup("nope") else {
            Issue.record("unknown title should fail")
            return
        }

        // Newest first.
        #expect(store.reports.map(\.id) == [weeklyAgain.id, other.id, weekly.id])
    }

    @Test("remove deletes the report and its file")
    func remove() throws {
        let directory = try makeDirectory()
        let store = ReportStore(directory: directory)
        let report = try store.add(title: "Weekly", text: ReportSamples.weekly)
        let file = directory.appendingPathComponent("\(report.id.uuidString).json")
        #expect(FileManager.default.fileExists(atPath: file.path))

        store.remove(report.id)
        #expect(store.reports.isEmpty)
        #expect(FileManager.default.fileExists(atPath: file.path) == false)
        store.remove(report.id)
    }

    @Test("unreadable report files are dropped on launch")
    func dropsUnreadableFiles() throws {
        let directory = try makeDirectory()
        try "{ not json".write(to: directory.appendingPathComponent("broken.json"), atomically: true, encoding: .utf8)
        let store = ReportStore(directory: directory)
        #expect(store.reports.isEmpty)
    }
}

