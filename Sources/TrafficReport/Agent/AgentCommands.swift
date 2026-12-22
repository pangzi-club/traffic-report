import Foundation

/// Reply payloads for the trafficreportctl request kinds. Requests ride
/// `AgentRequest`; these are what comes back, decoded by both the CLI and
/// the tests. Failures ride as `AgentFailure` raw values instead.
public enum AgentCommands {
    /// Reply to `ping`.
    public struct Hello: Codable, Equatable {
        public let appVersion: String
        public let protocolVersion: String
        public let pid: Int32

        public init(appVersion: String, protocolVersion: String, pid: Int32) {
            self.appVersion = appVersion
            self.protocolVersion = protocolVersion
            self.pid = pid
        }
    }

    /// One problem in a report, as `push` and `finish` report them.
    public struct IssueSummary: Codable, Equatable, Hashable {
        public let severity: String
        public let code: String
        public let message: String
        public let elementKey: String?

        public init(severity: String, code: String, message: String, elementKey: String?) {
            self.severity = severity
            self.code = code
            self.message = message
            self.elementKey = elementKey
        }
    }

    /// One report as the agent sees it.
    public struct ReportSummary: Codable, Equatable, Identifiable {
        public let id: String
        public let title: String
        public let site: String?
        /// `spec` or `stream`.
        public let format: String
        /// False while a stream is still receiving chunks.
        public let complete: Bool
        public let elements: Int
        /// Issue count once the report is complete; nil while it streams.
        public let issues: Int?
        public let createdAt: Date
        public let updatedAt: Date

        public init(
            id: String,
            title: String,
            site: String?,
            format: String,
            complete: Bool,
            elements: Int,
            issues: Int?,
            createdAt: Date,
            updatedAt: Date
        ) {
            self.id = id
            self.title = title
            self.site = site
            self.format = format
            self.complete = complete
            self.elements = elements
            self.issues = issues
            self.createdAt = createdAt
            self.updatedAt = updatedAt
        }
    }

    /// The agent's view of the whole app in one round trip.
    public struct Snapshot: Codable, Equatable {
        public let appVersion: String
        public let protocolVersion: String
        /// The report open in the window, nil when none is selected.
        public let selectedID: String?
        public let selectedTitle: String?
        public let theme: String
        public let language: String
        public let reports: [ReportSummary]

        public init(
            appVersion: String,
            protocolVersion: String,
            selectedID: String?,
            selectedTitle: String?,
            theme: String,
            language: String,
            reports: [ReportSummary]
        ) {
            self.appVersion = appVersion
            self.protocolVersion = protocolVersion
            self.selectedID = selectedID
            self.selectedTitle = selectedTitle
            self.theme = theme
            self.language = language
            self.reports = reports
        }
    }

    /// Reply to `reports`.
    public struct ReportList: Codable, Equatable {
        public let reports: [ReportSummary]

        public init(reports: [ReportSummary]) {
            self.reports = reports
        }
    }

    public struct PropSummary: Codable, Equatable {
        public let name: String
        public let type: String
        public let required: Bool
        public let description: String?

        public init(name: String, type: String, required: Bool, description: String?) {
            self.name = name
            self.type = type
            self.required = required
            self.description = description
        }
    }

    public struct ComponentSummary: Codable, Equatable {
        public let name: String
        public let description: String
        public let props: [PropSummary]

        public init(name: String, description: String, props: [PropSummary]) {
            self.name = name
            self.description = description
            self.props = props
        }
    }

    /// Reply to `catalog`: the vocabulary reports may use.
    public struct CatalogReply: Codable, Equatable {
        public let name: String
        public let components: [ComponentSummary]
        public let actions: [String]

        public init(name: String, components: [ComponentSummary], actions: [String]) {
            self.name = name
            self.components = components
            self.actions = actions
        }
    }

    /// Reply to `push`, `append` and `finish`. `detail` is a short
    /// machine-readable code: `created`, `replaced`, `appended`,
    /// `finished`. `issues` is empty while the report is still streaming.
    public struct ReportReply: Codable, Equatable {
        public let ok: Bool
        public let detail: String
        public let report: ReportSummary
        public let issues: [IssueSummary]
        /// Patches applied so far; 0 for a complete spec.
        public let patches: Int

        public init(ok: Bool, detail: String, report: ReportSummary, issues: [IssueSummary], patches: Int) {
            self.ok = ok
            self.detail = detail
            self.report = report
            self.issues = issues
            self.patches = patches
        }
    }

    /// Reply to `open`, `remove` and `show`. `detail` is `selected`,
    /// `removed` or `shown`.
    public struct Result: Codable, Equatable {
        public let ok: Bool
        public let detail: String
        public let id: String?
        public let title: String?

        public init(ok: Bool, detail: String, id: String?, title: String?) {
            self.ok = ok
            self.detail = detail
            self.id = id
            self.title = title
        }
    }

    /// Reply to `theme`: the theme now in effect.
    public struct ThemeReply: Codable, Equatable {
        public let theme: String

        public init(theme: String) {
            self.theme = theme
        }
    }

    /// Reply to `preview`: the PNG of the report and its size in pixels.
    public struct PreviewReply: Codable, Equatable {
        public let ok: Bool
        public let path: String
        public let width: Int
        public let height: Int
        public let id: String
        public let title: String

        public init(ok: Bool, path: String, width: Int, height: Int, id: String, title: String) {
            self.ok = ok
            self.path = path
            self.width = width
            self.height = height
            self.id = id
            self.title = title
        }
    }

    /// Reply to `export`: the report as one spec document. `text` is a spec
    /// exactly as pushed; a stream prints as the spec its patches have
    /// built so far.
    public struct ExportReply: Codable, Equatable {
        public let ok: Bool
        public let id: String
        public let title: String
        public let site: String?
        /// `spec` or `stream`: the format the report is stored in.
        public let format: String
        public let elements: Int
        public let text: String

        public init(ok: Bool, id: String, title: String, site: String?, format: String, elements: Int, text: String) {
            self.ok = ok
            self.id = id
            self.title = title
            self.site = site
            self.format = format
            self.elements = elements
            self.text = text
        }
    }
}

