import JSONRenderCore
import SwiftUI

/// `Metric`: a label, a big number and its change. The detail line wraps to
/// two lines instead of ending in an ellipsis, since "vs. last period" is
/// the point of the card. Fills the height a grid row offers so the cards of
/// a row stay level, and draws as a card everywhere.
struct ReportMetric: View {
    let props: [String: JSONValue]
    @Environment(\.jsonRenderTextScale) private var textScale

    var body: some View {
        let trend = props.string("trend")
        let tint = ReportTheme.tint(props.string("tint"))
        let value = props["value"].map { $0.displayString } ?? ""

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if let icon = props.string("icon"), !icon.isEmpty {
                    Image(systemName: icon)
                        .reportFont(size: 12, weight: .semibold)
                        .foregroundStyle(tint)
                }
                Text(props.string("label") ?? "")
                    .reportFont(size: 11)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Text(value.isEmpty ? " " : value)
                .reportFont(size: 24, weight: .semibold, design: .rounded)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.numericText())
                .overlay(alignment: .leading) {
                    // A value bound to state that has not streamed in yet.
                    if value.isEmpty {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color.primary.opacity(0.07))
                            .frame(width: 72 * textScale, height: 20 * textScale)
                    }
                }
                .animation(.easeOut(duration: 0.25), value: value.isEmpty)
            if let detail = props.string("detail"), !detail.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    if let symbol = Self.trendSymbol(trend) {
                        Image(systemName: symbol)
                            .reportFont(size: 10, weight: .bold)
                    }
                    Text(detail)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .reportFont(size: 11, weight: .medium)
                .foregroundStyle(Self.trendColor(trend))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .modifier(ReportCardSurface())
    }

    private static func trendSymbol(_ trend: String?) -> String? {
        switch trend {
        case "up": return "arrow.up.right"
        case "down": return "arrow.down.right"
        default: return nil
        }
    }

    private static func trendColor(_ trend: String?) -> Color {
        switch trend {
        case "up": return .green
        case "down": return .red
        default: return .secondary
        }
    }
}
