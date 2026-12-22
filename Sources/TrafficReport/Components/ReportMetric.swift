import Charts
import JSONRenderCore
import SwiftUI

/// `Metric`: a label, a big number and its change, with an optional
/// `sparkline` of `{x, y}` rows under them. The detail line wraps to two
/// lines instead of ending in an ellipsis, since "vs. last period" is the
/// point of the card. `trend` sets the arrow's direction and `sentiment` its
/// color, so a falling bounce rate can be green. Fills the height a grid row
/// offers so the cards of a row stay level, and draws as a card everywhere.
struct ReportMetric: View {
    let props: [String: JSONValue]
    @Environment(\.jsonRenderTextScale) private var textScale

    var body: some View {
        let trend = props.string("trend")
        let sentiment = props.string("sentiment")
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
                .foregroundStyle(Self.sentimentColor(sentiment, trend: trend))
            }
            if let sparkline = Self.sparkline(props) {
                ReportSparkline(points: sparkline, tint: tint)
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .modifier(ReportCardSurface())
    }

    static func trendSymbol(_ trend: String?) -> String? {
        switch trend {
        case "up": return "arrow.up.right"
        case "down": return "arrow.down.right"
        case "flat": return "arrow.right"
        default: return nil
        }
    }

    /// The change's color: `sentiment` when the spec names one, otherwise the
    /// direction's reading, up as good and down as bad.
    static func sentimentColor(_ sentiment: String?, trend: String?) -> Color {
        switch sentiment {
        case "good": return .green
        case "bad": return .red
        case "neutral": return .secondary
        default:
            switch trend {
            case "up": return .green
            case "down": return .red
            default: return .secondary
            }
        }
    }

    /// The `sparkline` rows as points, when there are at least two.
    static func sparkline(_ props: [String: JSONValue]) -> [ReportChart.Point]? {
        guard let data = props["sparkline"] else { return nil }
        let points = ReportChart.points(["data": data])
        return points.count >= 2 ? points : nil
    }
}

/// The small line under a Metric: the recent shape of the number, without
/// axes or labels, in the card's tint.
struct ReportSparkline: View {
    let points: [ReportChart.Point]
    let tint: Color
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Chart(points) { point in
            AreaMark(x: .value("Index", point.id), y: .value("Value", point.value))
                .interpolationMethod(.catmullRom)
                .foregroundStyle(
                    LinearGradient(
                        colors: colorScheme == .dark
                            ? [tint.opacity(0.45), tint.opacity(0.05)]
                            : [tint.opacity(0.3), tint.opacity(0.03)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            LineMark(x: .value("Index", point.id), y: .value("Value", point.value))
                .interpolationMethod(.catmullRom)
                .foregroundStyle(tint)
                .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartPlotStyle { $0.padding(.vertical, 2) }
        .frame(height: 28)
        .padding(.leading, -4)
        .accessibilityHidden(true)
    }
}

/// `Delta`: a change on its own, for a sentence or a row of figures: an
/// arrow, the value, and an optional `label` after it. As with `Metric`,
/// the arrow follows `direction` (or the value's sign) and the color follows
/// `sentiment`, so "bounce rate −60.8%" can read as good news.
struct ReportDelta: View {
    let props: [String: JSONValue]

    var body: some View {
        let direction = Self.direction(props)
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            if let symbol = ReportMetric.trendSymbol(direction) {
                Image(systemName: symbol)
                    .reportFont(size: 10, weight: .bold)
            }
            Text(Self.text(props))
                .monospacedDigit()
            if let label = props.string("label"), !label.isEmpty {
                Text(label)
                    .foregroundStyle(.secondary)
            }
        }
        .reportFont(size: 12, weight: .medium)
        .foregroundStyle(ReportMetric.sentimentColor(props.string("sentiment"), trend: direction))
        .lineLimit(1)
    }

    /// `direction` when given, otherwise the value's sign.
    static func direction(_ props: [String: JSONValue]) -> String? {
        if let direction = props.string("direction"), ["up", "down", "flat"].contains(direction) {
            return direction
        }
        guard let number = Self.number(props) else { return nil }
        return number > 0 ? "up" : number < 0 ? "down" : "flat"
    }

    /// The value as a number when it is one.
    static func number(_ props: [String: JSONValue]) -> Double? {
        if let number = props["value"]?.doubleValue { return number }
        guard let text = props["value"]?.stringValue else { return nil }
        let digits = text.filter { "0123456789.-−".contains($0) }.replacingOccurrences(of: "−", with: "-")
        return Double(digits)
    }

    /// A string value shows as written; a number gets a leading "+" when
    /// positive and a true minus sign when negative, formatted as `number`
    /// (the default), `percent` or `compact`.
    static func text(_ props: [String: JSONValue]) -> String {
        guard let value = props["value"], !value.isEmpty else { return "" }
        if let text = value.stringValue { return text }
        guard let number = value.doubleValue else { return value.displayString }
        let formatted: String
        switch props.string("format") {
        case "percent": formatted = ReportTable.format(number, decimals: nil) + "%"
        case "compact": formatted = ReportChart.yLabel(number, unit: nil)
        default: formatted = ReportTable.format(number, decimals: nil)
        }
        if number > 0 { return "+" + formatted }
        return formatted.replacingOccurrences(of: "-", with: "−")
    }
}
