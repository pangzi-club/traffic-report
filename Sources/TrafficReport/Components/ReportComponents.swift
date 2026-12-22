import JSONRenderCatalog
import JSONRenderCore
import JSONRenderSwiftUI
import SwiftUI

/// The app's own components, layered on the native catalog through
/// `extraComponents`: same names and props as upstream where they replace a
/// component, so specs written for the catalog keep rendering. What changes is
/// typography. The native sizes suit a dashboard of short labels; a report has
/// paragraphs, so prose gets more leading, the opening summary is primary
/// rather than secondary, and a KPI's detail wraps instead of being cut.
public enum ReportComponents {
    public static let definitions: [String: ComponentDefinition<AnyView>] = [
        "LineChart": ComponentDefinition { AnyView(ReportChart(kind: .line, props: $0.props)) },
        "BarChart": ComponentDefinition { AnyView(ReportChart(kind: .bar, props: $0.props)) },
        "Text": ComponentDefinition { AnyView(ReportText(props: $0.props)) },
        "Alert": ComponentDefinition { AnyView(ReportAlert(props: $0.props)) },
        "Metric": ComponentDefinition { AnyView(ReportMetric(props: $0.props)) },
        "ListItem": ComponentDefinition { AnyView(ReportListItem(context: $0)) },
        "Table": ComponentDefinition { AnyView(ReportTable(props: $0.props)) },
        "Delta": ComponentDefinition { AnyView(ReportDelta(props: $0.props)) },
        "Segmented": ComponentDefinition { AnyView(ReportSegmented(context: $0)) },
        "Tabs": ComponentDefinition { AnyView(ReportTabs(context: $0)) },
        "Collapsible": ComponentDefinition { AnyView(ReportCollapsible(context: $0)) },
        "Switch": ComponentDefinition { AnyView(ReportSwitch(context: $0)) },
        "Grid": ComponentDefinition { AnyView(ReportGrid(context: $0)) },
    ]

    /// The registry every report renders with.
    public static let registry = NativeCatalog.registry(extraComponents: definitions)

    /// The same components without the appearance animation, for an
    /// offscreen render that has no `onAppear` to start it.
    public static let previewRegistry = NativeCatalog.registry(extraComponents: definitions, animatesAppearance: false)
}

// MARK: - Theme

/// Colors, surfaces and fonts the app's components share with each other and
/// with the native catalog.
enum ReportTheme {
    static let cornerRadius: CGFloat = 12

    /// The raised surface behind cards and standalone tiles.
    static var surface: Color {
        Color(nsColor: .controlBackgroundColor)
    }

    /// A recessed fill for wells such as code spans.
    static let well = Color.primary.opacity(0.04)

    static let hairline = Color.primary.opacity(0.09)

    /// The catalog's named tints, which the app's components share with the
    /// native ones.
    static func tint(_ name: String?, fallback: Color = .accentColor) -> Color {
        switch name {
        case "blue": return .blue
        case "green": return .green
        case "orange": return .orange
        case "red": return .red
        case "purple": return .purple
        case "pink": return .pink
        case "teal": return .teal
        case "indigo": return .indigo
        case "yellow": return .yellow
        case "brown": return .brown
        case "gray", "grey": return .gray
        case "mint": return .mint
        case "cyan": return .cyan
        default: return fallback
        }
    }
}

/// A system font at a report size, multiplied by the catalog's text scale so
/// `jsonRenderTextScale` keeps reaching the app's components.
struct ReportFont: ViewModifier {
    let size: CGFloat
    var weight: Font.Weight = .regular
    var design: Font.Design = .default
    @Environment(\.jsonRenderTextScale) private var textScale

    func body(content: Content) -> some View {
        content.font(.system(size: size * textScale, weight: weight, design: design))
    }
}

extension View {
    func reportFont(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> some View {
        modifier(ReportFont(size: size, weight: weight, design: design))
    }
}

/// A rounded raised surface with a hairline border and a soft shadow, as the
/// catalog draws a top-level card.
struct ReportCardSurface: ViewModifier {
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: ReportTheme.cornerRadius, style: .continuous)
                    .fill(ReportTheme.surface)
                    .shadow(color: .black.opacity(0.05), radius: 1.5, y: 1)
            )
            .overlay(
                RoundedRectangle(cornerRadius: ReportTheme.cornerRadius, style: .continuous)
                    .strokeBorder(ReportTheme.hairline, lineWidth: 1)
            )
    }
}
