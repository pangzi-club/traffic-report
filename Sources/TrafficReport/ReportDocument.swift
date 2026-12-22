import AppKit
import Foundation
import JSONRenderCore

/// Turns a report's text into a renderable spec and finds what is wrong with
/// it. Pure functions, so the store, the views and the agent handler all read
/// a report the same way.
public enum ReportDocument {
    public enum Failure: Error, Equatable, CustomStringConvertible {
        case empty
        /// Not JSON at all.
        case notJSON
        /// JSON, but neither a spec nor a patch stream.
        case notASpec

        public var description: String {
            switch self {
            case .empty:
                return "the document is empty"
            case .notJSON:
                return "the document is not valid JSON"
            case .notASpec:
                return "the document is neither a spec (an object with \"root\" and \"elements\") nor a JSONL patch stream (one {\"op\", \"path\"} object per line)"
            }
        }
    }

    public struct Compiled: Equatable {
        public var spec: Spec
        /// Patches applied so far; 0 for a complete spec.
        public var patchCount: Int
    }

    /// Guesses the format from the first bytes, so a report can be classified
    /// before its first line has fully arrived.
    public static func detect(_ text: String) -> ReportFormat? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.first == "{" else { return nil }
        if let whole = decodeJSON(trimmed),
           case .object(let fields) = whole, fields["elements"] != nil || fields["root"] != nil {
            return .spec
        }
        let firstLine = String(trimmed.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).first ?? "")
        if let line = decodeJSON(firstLine), case .object(let fields) = line, fields["op"] != nil {
            return .stream
        }
        // A stream whose first line is still arriving only shows its opening.
        return firstLine.contains("\"op\"") ? .stream : nil
    }

    /// Compiles the document: a spec is decoded as is, a stream is replayed
    /// through the JSONL compiler and decoded partially.
    public static func compile(_ text: String, format: ReportFormat) throws -> Compiled {
        switch format {
        case .spec:
            guard let json = decodeJSON(text) else { throw Failure.notJSON }
            guard case .object(let fields) = json, fields["elements"] != nil || fields["root"] != nil else {
                throw Failure.notASpec
            }
            return Compiled(spec: Spec.decodePartial(json), patchCount: 0)
        case .stream:
            let compiler = SpecStreamCompiler()
            compiler.push(text)
            let result = compiler.getResult()
            return Compiled(spec: Spec.decodePartial(result), patchCount: compiler.getPatches().count)
        }
    }

    /// Everything wrong with a spec: structural issues from the validator and
    /// vocabulary issues from the catalog. A stream that is still arriving
    /// reports missing children, so only trust this once it is complete.
    public static func issues(for spec: Spec) -> [ReportIssue] {
        var issues = validateSpec(spec).issues.map { issue in
            ReportIssue(
                severity: issue.severity == .error ? .error : .warning,
                code: issue.code.rawValue,
                message: issue.message,
                elementKey: issue.elementKey
            )
        }
        issues += validateCatalog(spec, catalog: ReportCatalog.catalog).map { issue in
            ReportIssue(
                severity: .warning,
                code: issue.code.rawValue,
                message: issue.message,
                elementKey: issue.elementKey
            )
        }
        issues += contentIssues(for: spec)
        return issues
    }

    /// Warnings about content the window cannot show as written: an SF Symbol
    /// name that does not exist, or a label, detail or subtitle well past
    /// what its lines show. Literal values only; an expression is whatever it
    /// resolves to at render time.
    static func contentIssues(for spec: Spec) -> [ReportIssue] {
        var issues: [ReportIssue] = []
        for key in spec.elements.keys.sorted() {
            guard let element = spec.elements[key] else { continue }
            if let icon = element.props["icon"]?.stringValue, !icon.isEmpty, !symbolExists(icon) {
                issues.append(ReportIssue(
                    severity: .warning,
                    code: "unknown_symbol",
                    message: "Element \"\(key)\": \"\(icon)\" is not an SF Symbol name; the icon renders blank.",
                    elementKey: key
                ))
            }
            let limits: [String: Int]
            switch element.type {
            case "Metric": limits = ["label": 24, "detail": 70]
            case "ListItem": limits = ["title": 60, "subtitle": 120]
            default: limits = [:]
            }
            for prop in limits.keys.sorted() {
                guard let limit = limits[prop], let text = element.props[prop]?.stringValue, text.count > limit else { continue }
                issues.append(ReportIssue(
                    severity: .warning,
                    code: "text_too_long",
                    message: "Element \"\(key)\": \(prop)\" is \(text.count) characters; about \(limit) show. Shorten it, or move the explanation into a Text.",
                    elementKey: key
                ))
            }
        }
        return issues
    }

    static func symbolExists(_ name: String) -> Bool {
        NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil
    }

    /// Everything wrong with a report's document, or nil while it is still
    /// streaming.
    public static func issues(for report: Report) -> [ReportIssue]? {
        guard report.isComplete, let compiled = try? compile(report.text, format: report.format) else { return nil }
        return issues(for: compiled.spec)
    }

    /// A spec that renders nothing, for a report that cannot be compiled.
    public static let emptySpec = Spec(root: "", elements: [:])

    /// A best-effort spec for rendering: the compiled one, or an empty spec.
    public static func spec(for report: Report) -> Spec {
        (try? compile(report.text, format: report.format))?.spec ?? emptySpec
    }

    /// The number of elements a report currently has.
    public static func elementCount(of report: Report) -> Int {
        spec(for: report).elements.count
    }

    /// The report as one spec document, what `export` prints: a spec as it
    /// was pushed, a stream as the spec its patches have built so far,
    /// pretty-printed with sorted keys. Either is a document `push` accepts.
    public static func document(of report: Report) throws -> String {
        guard report.format == .stream else { return report.text }
        let compiler = SpecStreamCompiler()
        compiler.push(report.text)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return String(decoding: try encoder.encode(compiler.getResult()), as: UTF8.self)
    }

    /// The report's section headings in reading order, for the outline row
    /// that jumps to them. Level `h2`, the default, names a section; an `h1`
    /// repeats the title the window shows and an `h3` sits inside one.
    public static func outline(for spec: Spec) -> [ReportOutlineItem] {
        var items: [ReportOutlineItem] = []
        var visited: Set<String> = []
        func walk(_ key: String) {
            guard !visited.contains(key), let element = spec.elements[key] else { return }
            visited.insert(key)
            let level = element.props["level"]?.stringValue
            if element.type == "Heading", level == nil || level == "h2",
               let text = element.props["text"]?.stringValue, !text.isEmpty {
                items.append(ReportOutlineItem(key: key, text: text))
            }
            for child in element.children ?? [] {
                walk(child)
            }
        }
        walk(spec.root)
        return items
    }

    private static func decodeJSON(_ text: String) -> JSONValue? {
        try? JSONDecoder().decode(JSONValue.self, from: Data(text.utf8))
    }
}

