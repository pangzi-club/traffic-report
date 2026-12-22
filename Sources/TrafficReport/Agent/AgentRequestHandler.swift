import AppKit
import Foundation
import MSP

/// Serves the trafficreportctl request kinds on the main actor, where the
/// stores live. Everything it touches is injected as closures so tests drive
/// it with fakes; the app installs the real wiring from the scene that owns
/// the stores.
@MainActor
public struct AgentRequestHandler {
    /// Every report, newest first.
    public var reports: () -> [Report] = { [] }
    /// The report open in the window, nil when none is selected.
    public var selectedReportID: () -> UUID? = { nil }
    /// Selects a report in the sidebar without pulling focus; a closed window
    /// is reopened so the selection has somewhere to land.
    public var selectReport: (UUID) -> Void = { _ in }
    /// Brings the main window to the front, reopening it when closed.
    public var showWindow: () -> Void = {}
    /// Adds a report through `ReportStore.add`.
    public var addReport: (_ title: String, _ site: String?, _ text: String) throws -> Report = { _, _, _ in
        throw ReportStore.StoreError.notFound
    }
    /// Replaces a complete spec's document, title and site.
    public var replaceReport: (_ id: UUID, _ title: String, _ site: String?, _ text: String) throws -> Void = { _, _, _, _ in
        throw ReportStore.StoreError.notFound
    }
    /// Appends a chunk to a stream report.
    public var appendToReport: (_ id: UUID, _ chunk: String) throws -> Void = { _, _ in
        throw ReportStore.StoreError.notFound
    }
    /// Closes a stream report.
    public var finishReport: (_ id: UUID) throws -> Void = { _ in
        throw ReportStore.StoreError.notFound
    }
    /// Removes a report.
    public var removeReport: (UUID) -> Void = { _ in }
    /// The current theme and the setter that persists a new one.
    public var currentTheme: () -> ThemePreference = { .system }
    public var setTheme: (ThemePreference) -> Void = { _ in }
    /// The stored interface language; snapshot reports it without changing it.
    public var currentLanguage: () -> LanguagePreference = { .system }
    /// Where `preview` writes when the request names no file.
    public var previewDirectory: () -> URL = { FileManager.default.temporaryDirectory }
    /// Renders a report to PNG for `preview`.
    public var renderPreview: @MainActor (_ report: Report, _ width: CGFloat, _ dark: Bool?) throws -> Data = { report, width, dark in
        try ReportPreview.png(for: report, width: width, dark: dark)
    }

    public init() {}

    public func handle(_ request: AgentRequest) async -> Result<Data, AgentFailure> {
        switch request.method {
        case .ping:
            return .encoded(AgentCommands.Hello(
                appVersion: AppInfo.version,
                protocolVersion: AgentProtocolVersion.description,
                pid: ProcessInfo.processInfo.processIdentifier
            ))
        case .snapshot:
            return .encoded(snapshot())
        case .reports:
            return .encoded(AgentCommands.ReportList(reports: reports().map(summary)))
        case .catalog:
            return .encoded(catalogReply)
        case .push:
            return push(request.params)
        case .append:
            return append(request.params)
        case .finish:
            return finish(request.params)
        case .open:
            return resolved(request.params.report).flatMap { report in
                selectReport(report.id)
                return .encoded(AgentCommands.Result(ok: true, detail: "selected", id: report.id.uuidString, title: report.title))
            }
        case .remove:
            return resolved(request.params.report).flatMap { report in
                removeReport(report.id)
                return .encoded(AgentCommands.Result(ok: true, detail: "removed", id: report.id.uuidString, title: report.title))
            }
        case .show:
            showWindow()
            return .encoded(AgentCommands.Result(ok: true, detail: "shown", id: nil, title: nil))
        case .theme:
            return setTheme(request.params.theme)
        case .export:
            return export(request.params)
        case .preview:
            return preview(request.params)
        }
    }

    /// The report as one spec document: what `export` prints. A spec comes
    /// back exactly as pushed; a stream as the spec its patches have built.
    func export(_ params: AgentParams) -> Result<Data, AgentFailure> {
        resolved(params.report).flatMap { report in
            do {
                return .encoded(AgentCommands.ExportReply(
                    ok: true,
                    id: report.id.uuidString,
                    title: report.title,
                    site: report.site,
                    format: report.format.rawValue,
                    elements: ReportDocument.elementCount(of: report),
                    text: try ReportDocument.document(of: report)
                ))
            } catch {
                return .failure(.invalidDocument.with(detail: "\(error)"))
            }
        }
    }

    /// Renders the report to PNG: the request's `out` file, or a file named
    /// after the report in the Previews folder, overwritten each time so the
    /// path an agent learns stays valid.
    func preview(_ params: AgentParams) -> Result<Data, AgentFailure> {
        resolved(params.report).flatMap { report in
            let width = CGFloat((params.width ?? 860).clampedFinite(to: 320...2400, fallback: 860))
            do {
                let data = try renderPreview(report, width, params.dark)
                let url = params.out.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
                    ?? previewDirectory().appendingPathComponent("\(report.id.uuidString).png")
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(), withIntermediateDirectories: true
                )
                try data.write(to: url, options: .atomic)
                let bitmap = NSBitmapImageRep(data: data)
                return .encoded(AgentCommands.PreviewReply(
                    ok: true,
                    path: url.path,
                    width: bitmap?.pixelsWide ?? 0,
                    height: bitmap?.pixelsHigh ?? 0,
                    id: report.id.uuidString,
                    title: report.title
                ))
            } catch {
                return .failure(.internalError.with(detail: "could not render the preview: \(error)"))
            }
        }
    }

    // MARK: Reads

    func snapshot() -> AgentCommands.Snapshot {
        let all = reports()
        let selected = selectedReportID().flatMap { id in all.first { $0.id == id } }
        return AgentCommands.Snapshot(
            appVersion: AppInfo.version,
            protocolVersion: AgentProtocolVersion.description,
            selectedID: selected?.id.uuidString,
            selectedTitle: selected?.title,
            theme: currentTheme().rawValue,
            language: currentLanguage().rawValue,
            reports: all.map(summary)
        )
    }

    var catalogReply: AgentCommands.CatalogReply {
        AgentCommands.CatalogReply(
            name: ReportCatalog.name,
            components: ReportCatalog.components.map { component in
                AgentCommands.ComponentSummary(
                    name: component.name,
                    description: component.description,
                    props: component.props.map { prop in
                        AgentCommands.PropSummary(
                            name: prop.name,
                            type: prop.type,
                            required: prop.required,
                            description: prop.description
                        )
                    }
                )
            },
            actions: ReportCatalog.catalog.actions.keys.sorted()
        )
    }

    func summary(_ report: Report) -> AgentCommands.ReportSummary {
        AgentCommands.ReportSummary(
            id: report.id.uuidString,
            title: report.title,
            site: report.site,
            format: report.format.rawValue,
            complete: report.isComplete,
            elements: ReportDocument.elementCount(of: report),
            issues: ReportDocument.issues(for: report)?.count,
            createdAt: report.createdAt,
            updatedAt: report.updatedAt
        )
    }

    func reply(for report: Report, detail: String) -> AgentCommands.ReportReply {
        let patches = (try? ReportDocument.compile(report.text, format: report.format))?.patchCount ?? 0
        return AgentCommands.ReportReply(
            ok: true,
            detail: detail,
            report: summary(report),
            issues: (ReportDocument.issues(for: report) ?? []).map { issue in
                AgentCommands.IssueSummary(
                    severity: issue.severity.rawValue,
                    code: issue.code,
                    message: issue.message,
                    elementKey: issue.elementKey
                )
            },
            patches: patches
        )
    }

    // MARK: Mutations

    private func push(_ params: AgentParams) -> Result<Data, AgentFailure> {
        guard let title = params.title?.trimmedOrNil else {
            return .failure(.invalidParams.with(detail: "title"))
        }
        // Never trim the document: a stream chunk must keep its trailing
        // newline, or the next chunk glues onto its last line.
        guard let text = params.text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .failure(.invalidParams.with(detail: "text, the report document"))
        }
        let site = params.site?.trimmedOrNil
        do {
            if let query = params.report?.trimmedOrNil {
                let target = try report(query).get()
                try replaceReport(target.id, title, site, text)
                guard let updated = reports().first(where: { $0.id == target.id }) else {
                    return .failure(.unknownReport)
                }
                return .encoded(reply(for: updated, detail: "replaced"))
            }
            let added = try addReport(title, site, text)
            let stored = reports().first(where: { $0.id == added.id }) ?? added
            return .encoded(reply(for: stored, detail: "created"))
        } catch {
            return .failure(Self.failure(for: error))
        }
    }

    private func append(_ params: AgentParams) -> Result<Data, AgentFailure> {
        guard let chunk = params.text, !chunk.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .failure(.invalidParams.with(detail: "text, the chunk to append"))
        }
        do {
            let target = try report(params.report).get()
            try appendToReport(target.id, chunk)
            guard let updated = reports().first(where: { $0.id == target.id }) else {
                return .failure(.unknownReport)
            }
            return .encoded(reply(for: updated, detail: "appended"))
        } catch {
            return .failure(Self.failure(for: error))
        }
    }

    private func finish(_ params: AgentParams) -> Result<Data, AgentFailure> {
        do {
            let target = try report(params.report).get()
            try finishReport(target.id)
            guard let updated = reports().first(where: { $0.id == target.id }) else {
                return .failure(.unknownReport)
            }
            return .encoded(reply(for: updated, detail: "finished"))
        } catch {
            return .failure(Self.failure(for: error))
        }
    }

    // MARK: Lookup

    /// `report` with its lookup error already on the wire's type.
    func resolved(_ query: String?) -> Result<Report, AgentFailure> {
        report(query).mapError(Self.failure(for:))
    }

    /// Resolves a request's `report`: an id wins, then a unique title; two
    /// reports sharing a title are ambiguous.
    func report(_ query: String?) -> Result<Report, ReportStore.LookupError> {
        guard let query, let trimmed = query.trimmedOrNil else {
            return .failure(.unknown)
        }
        if let id = UUID(uuidString: trimmed), let exact = reports().first(where: { $0.id == id }) {
            return .success(exact)
        }
        let byTitle = reports().filter { $0.title == trimmed }
        switch byTitle.count {
        case 1:
            return .success(byTitle[0])
        case 0:
            return .failure(.unknown)
        default:
            return .failure(.ambiguous(byTitle.map(\.id)))
        }
    }

    private func setTheme(_ raw: String?) -> Result<Data, AgentFailure> {
        guard let raw, let theme = ThemePreference(rawValue: raw) else {
            return .failure(.invalidParams.with(detail: "theme must be system, light or dark"))
        }
        setTheme(theme)
        return .encoded(AgentCommands.ThemeReply(theme: theme.rawValue))
    }

    /// Maps a store or lookup error onto the wire's refusal.
    static func failure(for error: Error) -> AgentFailure {
        switch error {
        case let lookup as ReportStore.LookupError:
            switch lookup {
            case .unknown:
                return .unknownReport
            case .ambiguous(let ids):
                return AgentFailure.ambiguousReport.with(candidates: ids.map(\.uuidString))
            }
        case let store as ReportStore.StoreError:
            switch store {
            case .notFound:
                return .unknownReport
            case .wrongFormat(let format):
                return AgentFailure.wrongFormat.with(detail: "the report is a \(format.rawValue) document")
            case .invalidDocument(let reason):
                return AgentFailure.invalidDocument.with(detail: reason)
            }
        default:
            return .handlerUnavailable.with(detail: error.localizedDescription)
        }
    }
}

