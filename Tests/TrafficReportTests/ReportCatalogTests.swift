import Foundation
import JSONRenderCatalog
import JSONRenderCore
import Testing
@testable import TrafficReport

/// The declared vocabulary must cover everything the renderer can draw, so an
/// agent that follows `catalog` never hits an unknown component.
struct ReportCatalogTests {
    @Test("every component the native registry renders is declared")
    func declaresEveryRenderedComponent() {
        let rendered = Set(ReportComponents.registry.components.keys)
        let declared = Set(ReportCatalog.catalog.components.keys)
        #expect(rendered.isSubset(of: declared), "Undeclared: \(rendered.subtracting(declared).sorted())")
        #expect(declared.isSubset(of: rendered), "Declared but not rendered: \(declared.subtracting(rendered).sorted())")
    }

    @Test("required props match the built-in catalog for components the app renders as is")
    func requiredProps() {
        for (name, component) in BuiltInCatalog.catalog.components {
            guard let declared = ReportCatalog.catalog.components[name] else { continue }
            // An overridden component defines its own contract: the charts
            // take `series` in place of the built-in's required `data`.
            guard ReportComponents.definitions[name] == nil else { continue }
            #expect(
                Set(declared.props.filter(\.required).map(\.name)) == Set(component.props.filter(\.required).map(\.name)),
                "\(name) declares different required props"
            )
        }
    }

    @Test("the vocabulary text and the catalog reply describe the same components")
    func textMatchesCatalog() {
        let text = ReportCatalog.text
        for component in ReportCatalog.components {
            #expect(text.contains("\(component.name)("))
        }
        #expect(text.contains("Table(columns*: "))
        #expect(text.contains("setState"))
        #expect(!ReportCatalog.elementFields.isEmpty)
    }

    @Test("catalog validation flags an unknown component and a missing required prop")
    func validation() throws {
        let broken = try ReportDocument.compile(ReportSamples.broken, format: .spec)
        let codes = Set(validateCatalog(broken.spec, catalog: ReportCatalog.catalog).map(\.code))
        #expect(codes.contains(.unknownComponent))

        let noText = try ReportDocument.compile(
            "{\"root\": \"h\", \"elements\": {\"h\": {\"type\": \"Heading\"}}}",
            format: .spec
        )
        let issues = validateCatalog(noText.spec, catalog: ReportCatalog.catalog)
        #expect(issues.contains { $0.code == .missingRequiredProp && $0.elementKey == "h" })
    }
}

