import Foundation
import JSONRenderCore
import Testing
@testable import TrafficReport

struct ReportDocumentTests {
    @Test("the outline lists h2 headings in reading order and skips h1 and h3")
    func outline() throws {
        let text = """
        {"root": "main", "elements": {
          "main": {"type": "Column", "children": ["t", "a", "b"]},
          "t": {"type": "Heading", "props": {"text": "Title", "level": "h1"}},
          "a": {"type": "Column", "children": ["ah", "x"]},
          "ah": {"type": "Heading", "props": {"text": "A"}},
          "x": {"type": "Heading", "props": {"text": "A.1", "level": "h3"}},
          "b": {"type": "Heading", "props": {"text": "B", "level": "h2"}}
        }}
        """
        let spec = try ReportDocument.compile(text, format: .spec).spec
        #expect(ReportDocument.outline(for: spec) == [.init(key: "ah", text: "A"), .init(key: "b", text: "B")])
        #expect(ReportDocument.outline(for: .init(root: "", elements: [:])).isEmpty)
    }

    @Test("content warnings name an SF Symbol that does not exist and text past what its lines show")
    func contentIssues() throws {
        let longDetail = String(repeating: "长", count: 80)
        let text = """
        {"root": "main", "elements": {
          "main": {"type": "Column", "children": ["k", "l"]},
          "k": {"type": "Metric", "props": {"label": "Visits", "value": "1", "icon": "not.a.symbol", "detail": "\(longDetail)"}},
          "l": {"type": "ListItem", "props": {"title": "ok", "icon": "eye"}}
        }}
        """
        let spec = try ReportDocument.compile(text, format: .spec).spec
        let issues = ReportDocument.contentIssues(for: spec)
        #expect(issues.map(\.code) == ["unknown_symbol", "text_too_long"])
        #expect(issues.allSatisfy { $0.severity == .warning && $0.elementKey == "k" })
        #expect(ReportDocument.issues(for: spec).contains { $0.code == "unknown_symbol" })
        #expect(ReportDocument.symbolExists("eye"))
    }

    @Test("a complete spec is detected from its object, a stream from its first patch line")
    func detectsFormat() {
        #expect(ReportDocument.detect(ReportSamples.weekly) == .spec)
        #expect(ReportDocument.detect(ReportSamples.weeklyStream) == .stream)
        // The first line of a stream that is still arriving already names an op.
        #expect(ReportDocument.detect(ReportSamples.weeklyStreamPrefix) == .stream)
        #expect(ReportDocument.detect("{\"op\":\"add\",\"pa") == .stream)
        #expect(ReportDocument.detect("not json") == nil)
        #expect(ReportDocument.detect("") == nil)
        #expect(ReportDocument.detect("{\"unrelated\": true}") == nil)
    }

    @Test("the spec and the stream forms of the sample compile to the same spec")
    func sampleFormsAgree() throws {
        let fromSpec = try ReportDocument.compile(ReportSamples.weekly, format: .spec)
        let fromStream = try ReportDocument.compile(ReportSamples.weeklyStream, format: .stream)
        #expect(fromSpec.patchCount == 0)
        #expect(fromSpec.spec.elements.count == 22)
        #expect(fromStream.patchCount > 17)
        #expect(fromStream.spec == fromSpec.spec)
    }

    @Test("a partial stream compiles to the elements that have arrived")
    func partialStream() throws {
        let compiled = try ReportDocument.compile(ReportSamples.weeklyStreamPrefix, format: .stream)
        #expect(compiled.spec.root == "main")
        #expect(compiled.spec.elements.count > 0)
        #expect(compiled.spec.elements.count < 17)
    }

    @Test("documents that are not reports are refused with a reason")
    func refusesOtherDocuments() {
        #expect(throws: ReportDocument.Failure.notJSON) {
            try ReportDocument.compile(#"{"root": "main","#, format: .spec)
        }
        #expect(throws: ReportDocument.Failure.notASpec) {
            try ReportDocument.compile("{\"hello\": true}", format: .spec)
        }
        for failure in [ReportDocument.Failure.empty, .notJSON, .notASpec] {
            #expect(!failure.description.isEmpty)
        }
    }

    @Test("issues combine the structural validator and the catalog")
    func findsIssues() throws {
        let clean = try ReportDocument.compile(ReportSamples.weekly, format: .spec)
        #expect(ReportDocument.issues(for: clean.spec).isEmpty)

        let broken = try ReportDocument.compile(ReportSamples.broken, format: .spec)
        let issues = ReportDocument.issues(for: broken.spec)
        let codes = Set(issues.map(\.code))
        #expect(codes.contains("missing_child"))
        #expect(codes.contains("unknown_component"))
        #expect(issues.contains { $0.elementKey == "kpi" })
        #expect(issues.contains { $0.severity == .warning })

        // A streaming report has no verdict yet.
        let streaming = Report(
            title: "Streaming",
            format: .stream,
            isComplete: false,
            text: ReportSamples.weeklyStreamPrefix
        )
        #expect(ReportDocument.issues(for: streaming) == nil)
        #expect(ReportDocument.elementCount(of: streaming) < 17)
    }

    @Test("a document that cannot be compiled renders as an empty spec")
    func fallsBackToEmpty() {
        let broken = Report(title: "Broken", format: .spec, text: "{")
        #expect(ReportDocument.spec(for: broken) == ReportDocument.emptySpec)
        #expect(ReportDocument.elementCount(of: broken) == 0)
    }
}

