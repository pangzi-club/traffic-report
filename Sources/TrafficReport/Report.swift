import Foundation
import JSONRenderCore

/// How a report's document is written.
public enum ReportFormat: String, Codable, Sendable {
    /// One complete JSON spec: `{ "root", "elements", "state" }`.
    case spec
    /// JSONL patches (RFC 6902 operations, one per line) that build the spec.
    case stream
}

/// A section heading the outline row can scroll to.
public struct ReportOutlineItem: Equatable, Identifiable, Sendable {
    public let key: String
    public let text: String

    public var id: String { key }

    public init(key: String, text: String) {
        self.key = key
        self.text = text
    }
}

/// One problem found in a report: a structural spec issue or a catalog issue.
public struct ReportIssue: Codable, Equatable, Hashable, Sendable {
    public enum Severity: String, Codable, Sendable {
        case error
        case warning
    }

    public var severity: Severity
    /// Machine-readable code, e.g. `missing_child` or `unknown_component`.
    public var code: String
    public var message: String
    /// The element the issue is about, when it names one.
    public var elementKey: String?

    public init(severity: Severity, code: String, message: String, elementKey: String? = nil) {
        self.severity = severity
        self.code = code
        self.message = message
        self.elementKey = elementKey
    }
}

/// A report an agent pushed, kept as the document it arrived as so it can be
/// re-rendered, replaced or continued.
public struct Report: Identifiable, Hashable, Sendable, Codable {
    public let id: UUID
    public var title: String
    /// The site the report is about, e.g. `example.com`.
    public var site: String?
    public var format: ReportFormat
    /// False while a stream report is still receiving chunks.
    public var isComplete: Bool
    public var createdAt: Date
    public var updatedAt: Date
    /// The document as pushed: the spec's JSON, or JSONL patches.
    public var text: String

    public init(
        id: UUID = UUID(),
        title: String,
        site: String? = nil,
        format: ReportFormat,
        isComplete: Bool = true,
        createdAt: Date = Date(),
        updatedAt: Date? = nil,
        text: String
    ) {
        self.id = id
        self.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSite = site?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.site = trimmedSite.isEmpty ? nil : trimmedSite
        self.format = format
        self.isComplete = isComplete
        self.createdAt = createdAt
        self.updatedAt = updatedAt ?? createdAt
        self.text = text
    }
}

extension String {
    /// The receiver without surrounding whitespace, or nil when nothing is left.
    var trimmedOrNil: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

