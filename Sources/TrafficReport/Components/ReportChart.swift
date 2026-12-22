import Charts
import JSONRenderCore
import JSONRenderCatalog
import JSONRenderSwiftUI
import SwiftUI

/// The app's own components, layered on the native catalog through
/// `extraComponents`: same names and props as upstream where they replace a
/// component, so specs written for the catalog keep rendering.
public enum ReportComponents {
    public static let definitions: [String: ComponentDefinition<AnyView>] = [
        "LineChart": ComponentDefinition { AnyView(ReportChart(kind: .line, props: $0.props)) },
        "BarChart": ComponentDefinition { AnyView(ReportChart(kind: .bar, props: $0.props)) },
    ]

    /// The registry every report renders with.
    public static let registry = NativeCatalog.registry(extraComponents: definitions)
}

/// A bar or line chart over rows of `{x, y}` data, with a readable x axis:
/// at most `xLabels` labels (first and last included, evenly spaced between),
/// compact y-axis numbers, and an optional `subtitle` and `unit`.
struct ReportChart: View {
    enum Kind { case bar, line }

    struct Point: Identifiable {
        let id: Int
        let label: String
        let value: Double
    }

    let kind: Kind
    let props: [String: JSONValue]
    @Environment(\.colorScheme) private var colorScheme

    static let defaultXLabels = 6

    var body: some View {
        let height = CGFloat(props.number("height") ?? 180)
        let tint = ReportTheme.tint(props.string("tint"))
        let points = Self.points(props)

        VStack(alignment: .leading, spacing: 8) {
            if let title = props.string("title"), !title.isEmpty {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            if let subtitle = props.string("subtitle") ?? props.string("description"), !subtitle.isEmpty {
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Group {
                if points.isEmpty {
                    ReportChartPlaceholder()
                } else {
                    chart(points: points, tint: tint)
                }
            }
            .frame(height: height)
            .animation(.easeInOut(duration: 0.3), value: points.isEmpty)
        }
    }

    private func chart(points: [Point], tint: Color) -> some View {
        let labels = Set(xLabels(points))
        return Chart(points) { point in
            switch kind {
            case .bar:
                BarMark(
                    x: .value("Label", point.label),
                    y: .value("Value", point.value),
                    width: .ratio(points.count <= 4 ? 0.4 : 0.55)
                )
                .foregroundStyle(tint.gradient)
                .cornerRadius(4)
            case .line:
                AreaMark(
                    x: .value("Label", point.label),
                    y: .value("Value", point.value)
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(
                    LinearGradient(
                        colors: colorScheme == .dark
                            ? [tint.opacity(0.42), tint.opacity(0.14), tint.opacity(0)]
                            : [tint.opacity(0.28), tint.opacity(0.08), tint.opacity(0)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                LineMark(
                    x: .value("Label", point.label),
                    y: .value("Value", point.value)
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(tint)
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
        }
        .chartXAxis {
            // A categorical axis ignores `AxisMarks(values:)`, so the marks
            // stay automatic and only the chosen labels get a value label.
            AxisMarks { value in
                if let label = value.as(String.self), labels.contains(label) {
                    AxisValueLabel(centered: true) {
                        Text(Self.axisLabel(label, count: points.count))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                    .foregroundStyle(Color.primary.opacity(0.12))
                AxisValueLabel {
                    if let number = value.as(Double.self) {
                        Text(Self.yLabel(number, unit: props.string("unit")))
                    }
                }
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            }
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.85), value: points.map(\.value))
    }

    private var xLabelLimit: Int {
        (props.number("xLabels") ?? Double(Self.defaultXLabels)).clampedInt(to: 2...12, fallback: Self.defaultXLabels)
    }

    // MARK: Axes

    /// The indices whose labels the x axis shows: the first and the last,
    /// evenly spaced in between, never more than `maxLabels`. A 28-day trend
    /// with six labels reads 0, 5, 11, 16, 22, 27.
    static func xLabelIndices(count: Int, maxLabels: Int) -> [Int] {
        guard count > 1 else { return count == 1 ? [0] : [] }
        let limit = min(max(maxLabels, 2), count)
        return (0..<limit).map { Int((Double($0) * Double(count - 1) / Double(limit - 1)).rounded()) }
    }

    private func xLabels(_ points: [Point]) -> [String] {
        var seen: Set<String> = []
        return Self.xLabelIndices(count: points.count, maxLabels: xLabelLimit)
            .map { points[$0].label }
            .filter { seen.insert($0).inserted }
    }

    /// Breaks multi-word category labels onto two lines when there are enough
    /// bars that single-line labels would run into each other.
    static func axisLabel(_ label: String, count: Int) -> String {
        guard count >= 4, label.count > 6, let space = label.firstIndex(of: " ") else { return label }
        return label.replacingCharacters(in: space...space, with: "\n")
    }

    /// Compact y-axis numbers: 1200 → 1.2K, 15000 → 15K, with the unit after.
    static func yLabel(_ value: Double, unit: String?, locale: Locale = .current) -> String {
        let text = value.formatted(
            .number.locale(locale).notation(.compactName).precision(.significantDigits(1...3))
        )
        guard let unit, !unit.isEmpty else { return text }
        return "\(text)\(unit)"
    }

    // MARK: Data

    static func points(_ props: [String: JSONValue]) -> [Point] {
        let xKey = props.string("xKey") ?? "x"
        let yKey = props.string("yKey") ?? "y"
        let rows = props["data"]?.arrayValue ?? []
        return rows.enumerated().compactMap { index, row in
            guard let object = row.objectValue else { return nil }
            let label = object[xKey]?.displayString ?? "\(index + 1)"
            let value = object[yKey]?.doubleValue
                ?? object[yKey]?.stringValue.flatMap { Double($0.filter { "0123456789.-".contains($0) }) }
            guard let value else { return nil }
            return Point(id: index, label: label, value: value)
        }
    }
}

/// Faint bars shown while a chart's data has not streamed in yet.
private struct ReportChartPlaceholder: View {
    private let heights: [CGFloat] = [0.45, 0.7, 0.55, 0.85, 0.6, 0.75]

    var body: some View {
        GeometryReader { proxy in
            HStack(alignment: .bottom, spacing: proxy.size.width * 0.06) {
                ForEach(heights.indices, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                        .frame(height: proxy.size.height * heights[index])
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .padding(.leading, 28)
        .padding(.bottom, 18)
    }
}

/// The catalog's named tints, which the app's components share with the
/// native ones.
enum ReportTheme {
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

