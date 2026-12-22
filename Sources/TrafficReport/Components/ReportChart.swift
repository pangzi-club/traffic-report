import Charts
import JSONRenderCore
import SwiftUI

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

        VStack(alignment: .leading, spacing: 6) {
            if let title = props.string("title"), !title.isEmpty {
                Text(title)
                    .reportFont(size: 12, weight: .semibold)
                    .foregroundStyle(.secondary)
            }
            if let subtitle = props.string("subtitle") ?? props.string("description"), !subtitle.isEmpty {
                Text(subtitle)
                    .reportFont(size: 11)
                    .foregroundStyle(.secondary)
            }
            Group {
                if points.isEmpty {
                    ReportChartPlaceholder()
                } else {
                    GeometryReader { proxy in
                        chart(points: points, tint: tint, width: proxy.size.width)
                    }
                }
            }
            .frame(height: height)
            .animation(.easeInOut(duration: 0.3), value: points.isEmpty)
        }
    }

    private func chart(points: [Point], tint: Color, width: CGFloat) -> some View {
        let labels = Set(xLabels(points, width: width))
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
                            .reportFont(size: 10)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .lineSpacing(1)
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
                            .reportFont(size: 10)
                            .monospacedDigit()
                    }
                }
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

    /// The labels the x axis shows: all of them when they fit the plot width,
    /// otherwise the evenly spread few. A spec's `xLabels` always thins.
    private func xLabels(_ points: [Point], width: CGFloat) -> [String] {
        var seen: Set<String> = []
        let all = points.map(\.label)
        let showsAll = props["xLabels"] == nil
            && Self.labelsFit(all, count: points.count, width: width - Self.yaxisWidth)
        let chosen = showsAll
            ? all
            : Self.xLabelIndices(count: points.count, maxLabels: xLabelLimit).map { points[$0].label }
        return chosen
            .filter { seen.insert($0).inserted }
    }

    /// The room the y-axis labels take from the chart's width.
    private static let yaxisWidth: CGFloat = 40

    /// Whether one label per point fits on an axis `width` points wide,
    /// judged from the widest line of each label at the axis font size.
    static func labelsFit(_ labels: [String], count: Int, width: CGFloat) -> Bool {
        guard !labels.isEmpty, width > 0 else { return labels.isEmpty }
        let widest = labels.map { labelWidth($0, count: count) }.max() ?? 0
        return widest * CGFloat(labels.count) <= width
    }

    /// An estimate of a label's width at the axis font size, with the gap
    /// to its neighbour.
    static func labelWidth(_ label: String, count: Int) -> CGFloat {
        let lines = axisLabel(label, count: count).split(separator: "\n", omittingEmptySubsequences: false)
        return CGFloat(lines.map(\.count).max() ?? 0) * 6.5 + 12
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


