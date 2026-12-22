import Foundation
import JSONRenderCore

/// Manages the report list and keeps every report as one JSON file under
/// `Application Support/<display name>/Reports`, so the list survives a
/// relaunch and a report can be re-rendered, replaced or continued.
@MainActor
public final class ReportStore: ObservableObject {
    /// Newest first.
    @Published public private(set) var reports: [Report]

    /// The folder the report files live in.
    public let directory: URL

    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()

    private let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    public enum StoreError: Error, Equatable {
        case notFound
        /// The operation needs the other format: `replace` a stream, or
        /// `append` to a complete spec.
        case wrongFormat(ReportFormat)
        /// The document could not be compiled.
        case invalidDocument(String)
    }

    public enum LookupError: Error, Equatable {
        case unknown
        case ambiguous([UUID])
    }

    public init(directory: URL = ReportStore.defaultDirectory()) {
        self.directory = directory
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        reports = Self.load(from: directory, decoder: decoder)
    }

    nonisolated public static func defaultDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return base
            .appendingPathComponent(AppInfo.displayName, isDirectory: true)
            .appendingPathComponent("Reports", isDirectory: true)
    }

    // MARK: Changes

    /// Adds a report from a document. The format is detected from the text; a
    /// stream stays open unless `isComplete` says otherwise, so the agent can
    /// keep appending to it.
    @discardableResult
    public func add(title: String, site: String? = nil, text: String, isComplete: Bool? = nil) throws -> Report {
        let format = try format(of: text)
        _ = try compile(text, format: format)
        let report = Report(title: title, site: site, format: format, isComplete: isComplete ?? (format != .stream), text: text)
        reports.insert(report, at: 0)
        persist(report)
        Log.reports.notice("Add report \(report.title) (\(format.rawValue))")
        return report
    }

    /// Replaces a complete spec's document and, when given, its title and site.
    public func replace(_ id: UUID, title: String? = nil, site: String? = nil, text: String) throws {
        var report = try existing(id)
        guard report.format == .spec else { throw StoreError.wrongFormat(report.format) }
        let format = try format(of: text)
        guard format == .spec else { throw StoreError.wrongFormat(format) }
        _ = try compile(text, format: format)
        report.text = text
        if let title { report.title = title }
        if let site { report.site = site.trimmedOrNil }
        touch(&report)
        Log.reports.notice("Replace report \(report.title)")
    }

    /// Appends a chunk to a stream report and reopens it when it was closed.
    public func append(_ id: UUID, chunk: String) throws {
        var report = try existing(id)
        guard report.format == .stream else { throw StoreError.wrongFormat(report.format) }
        _ = try compile(report.text + chunk, format: .stream)
        report.text += chunk
        report.isComplete = false
        touch(&report)
    }

    /// Closes a stream report so it stops showing as still arriving.
    public func finish(_ id: UUID) throws {
        var report = try existing(id)
        guard report.format == .stream else { throw StoreError.wrongFormat(report.format) }
        guard !report.isComplete else { return }
        report.isComplete = true
        touch(&report)
        Log.reports.notice("Finish report \(report.title)")
    }

    public func remove(_ id: UUID) {
        guard let index = reports.firstIndex(where: { $0.id == id }) else { return }
        let report = reports.remove(at: index)
        try? FileManager.default.removeItem(at: fileURL(for: report))
        Log.reports.notice("Remove report \(report.title)")
    }

    // MARK: Lookup

    public func report(id: UUID) -> Report? {
        reports.first { $0.id == id }
    }

    /// Finds a report by id (any UUID string form) or by unique title.
    public func lookup(_ query: String) -> Result<Report, LookupError> {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if let id = UUID(uuidString: trimmed), let report = report(id: id) {
            return .success(report)
        }
        let byTitle = reports.filter { $0.title == trimmed }
        switch byTitle.count {
        case 1:
            return .success(byTitle[0])
        case 0:
            return .failure(.unknown)
        default:
            return .failure(.ambiguous(byTitle.map(\.id)))
        }
    }

    // MARK: Internals

    private func existing(_ id: UUID) throws -> Report {
        guard let report = report(id: id) else { throw StoreError.notFound }
        return report
    }

    private func touch(_ report: inout Report) {
        report.updatedAt = Date()
        if let index = reports.firstIndex(where: { $0.id == report.id }) {
            reports[index] = report
        }
        persist(report)
    }

    private func format(of text: String) throws -> ReportFormat {
        guard let format = ReportDocument.detect(text) else {
            let isJSON = (try? JSONDecoder().decode(JSONValue.self, from: Data(text.utf8))) != nil
            throw StoreError.invalidDocument((isJSON ? ReportDocument.Failure.notASpec : .notJSON).description)
        }
        return format
    }

    private func compile(_ text: String, format: ReportFormat) throws -> ReportDocument.Compiled {
        do {
            return try ReportDocument.compile(text, format: format)
        } catch let failure as ReportDocument.Failure {
            throw StoreError.invalidDocument(failure.description)
        }
    }

    private func persist(_ report: Report) {
        do {
            let data = try encoder.encode(report)
            try data.write(to: fileURL(for: report), options: .atomic)
        } catch {
            Log.reports.error("Could not save report \(report.title): \(error.localizedDescription)")
        }
    }

    private func fileURL(for report: Report) -> URL {
        directory.appendingPathComponent("\(report.id.uuidString).json")
    }

    private static func load(from directory: URL, decoder: JSONDecoder) -> [Report] {
        let fileManager = FileManager.default
        let urls = (try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        var reports: [Report] = []
        for url in urls where url.pathExtension.lowercased() == "json" {
            do {
                let data = try Data(contentsOf: url)
                reports.append(try decoder.decode(Report.self, from: data))
            } catch {
                Log.reports.error("Dropping unreadable report file \(url.lastPathComponent): \(error.localizedDescription)")
            }
        }
        return reports.sorted { $0.createdAt > $1.createdAt }
    }
}

