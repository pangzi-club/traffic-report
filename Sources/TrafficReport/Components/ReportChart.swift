import Charts
import JSONRenderCore
import SwiftUI

/// A bar or line chart over rows of `{x, y}` data, with a readable x axis:
/// every label when they fit, otherwise at most `xLabels` (first and last
/// included, evenly spaced between), compact y-axis numbers, and an optional
/// `subtitle` and `unit`.
///
/// `series` draws several lines or bar groups over the same x: bars sit side
/// by side, or stack with `mode: "stacked"`, and a legend names them.
struct ReportChart: View {
    enum Kind { case bar, line }

    struct Point: Identifiable {
        let id: Int
        let label: String
        let value: Double
    }

    /// One named line or bar group over the chart's x.
    struct Series: Identifiable {
        let id: Int
        let name: String
        let points: [Point]
        let tint: String?
    }

    let kind: Kind
    let props: [String: JSONValue]
    @Environment(\.colorScheme) private var colorScheme

    static let defaultXLabels = 6

    /// The colors series take in turn when they do not name a tint.
    static let palette: [Color] = [.blue, .orange, .green, .purple, .pink, .teal, .brown, .indigo, .mint, .red]

    var body: some View {
        let height = CGFloat(props.number("height") ?? 180)
        let series = Self.series(props)
        let showsLegend = series.count > 1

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
            if showsLegend {
                legend(series)
            }
            Group {
                if series.isEmpty {
                    ReportChartPlaceholder()
                } else {
                    GeometryReader { proxy in
                        chart(series, width: proxy.size.width)
                    }
                }
            }
            .frame(height: height)
            .animation(.easeInOut(duration: 0.3), value: series.isEmpty)
        }
    }

    private func legend(_ series: [Series]) -> some View {
        HStack(spacing: 14) {
            ForEach(series) { item in
                HStack(spacing: 5) {
                    Circle()
                        .fill(Self.color(item, index: item.id, single: false))
                        .frame(width: 7, height: 7)
                    Text(item.name)
                        .reportFont(size: 11)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
    }

    // MARK: Chart

    private var stacked: Bool {
        kind == .bar && props.string("mode") == "stacked"
    }

    private func chart(_ series: [Series], width: CGFloat) -> some View {
        let single = series.count == 1
        let labels = Set(xLabels(series[0].points, width: width))
        let count = series[0].points.count
        let unit = props.string("unit")
        return Chart {
            ForEach(series) { item in
                ForEach(item.points) { point in
                    mark(point, series: item, single: single, count: count)
                }
            }
        }
        // Series colors follow their order, which is also the order the
        // categorical scale first sees them.
        .chartForegroundStyleScale(range: series.map { Self.color($0, index: $0.id, single: false) })
        .chartLegend(.hidden)
        .chartXAxis {
            // A categorical axis ignores `AxisMarks(values:)`, so the marks
            // stay automatic and only the chosen labels get a value label.
            AxisMarks { value in
                if let label = value.as(String.self), labels.contains(label) {
                    AxisValueLabel(centered: true) {
                        Text(Self.axisLabel(label, count: count))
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
                        Text(Self.yLabel(number, unit: unit))
                            .reportFont(size: 10)
                            .monospacedDigit()
                    }
                }
                .foregroundStyle(.secondary)
            }
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.85), value: series.map { $0.points.map(\.value) })
    }

    /// One point of one series: a bar, or a line point with the area under a
    /// single-series line.
    @ChartContentBuilder
    private func mark(_ point: Point, series item: Series, single: Bool, count: Int) -> some ChartContent {
        let color = Self.color(item, index: item.id, single: single)
        switch kind {
        case .bar:
            let width = count <= 4 ? (single ? 0.4 : 0.6) : (single ? 0.55 : 0.7)
            let bar = BarMark(x: .value("Label", point.label), y: .value("Value", point.value), width: .ratio(width))
            if single {
                bar
                    .foregroundStyle(color.gradient)
                    .cornerRadius(4)
            } else if stacked {
                bar
                    .foregroundStyle(by: .value("Series", item.name))
                    .cornerRadius(2)
            } else {
                bar
                    .foregroundStyle(by: .value("Series", item.name))
                    .position(by: .value("Series", item.name))
                    .cornerRadius(4)
            }
        case .line:
            if single {
                AreaMark(x: .value("Label", point.label), y: .value("Value", point.value))
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(areaFill(color))
                LineMark(x: .value("Label", point.label), y: .value("Value", point.value))
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(color)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            } else {
                LineMark(x: .value("Label", point.label), y: .value("Value", point.value))
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(by: .value("Series", item.name))
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
        }
    }

    private func areaFill(_ tint: Color) -> LinearGradient {
        LinearGradient(
            colors: colorScheme == .dark
                ? [tint.opacity(0.42), tint.opacity(0.14), tint.opacity(0)]
                : [tint.opacity(0.28), tint.opacity(0.08), tint.opacity(0)],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    static func color(_ series: Series, index: Int, single: Bool) -> Color {
        ReportTheme.tint(series.tint, fallback: single ? .accentColor : palette[index % palette.count])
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

    /// The chart's series: `series` when given, otherwise one from `data`.
    static func series(_ props: [String: JSONValue]) -> [Series] {
        let xKey = props["xKey"] ?? "x"
        let yKey = props["yKey"] ?? "y"
        if let items = props["series"]?.arrayValue, !items.isEmpty {
            return items.enumerated().compactMap { index, item in
                guard let object = item.objectValue,
                      let data = object["data"], !points(["data": data, "xKey": xKey, "yKey": yKey]).isEmpty
                else { return nil }
                return Series(
                    id: index,
                    name: object["name"]?.displayString ?? "Series \(index + 1)",
                    points: points(["data": data, "xKey": xKey, "yKey": yKey]),
                    tint: object["tint"]?.stringValue
                )
            }
        }
        let points = points(props)
        guard !points.isEmpty else { return [] }
        return [Series(id: 0, name: "", points: points, tint: props.string("tint"))]
    }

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
