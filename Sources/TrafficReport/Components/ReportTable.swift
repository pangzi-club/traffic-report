import JSONRenderCore
import SwiftUI

/// `Table`: columns that line up, for the comparisons a list of subtitles
/// cannot make, such as every channel against every metric.
///
/// `columns` names a `key` in each row and how to show it; `rows` is an
/// array of objects, often bound to state. Numbers right-align and format
/// with grouping unless the column says otherwise. `limit` shows the first
/// rows behind a control that reveals the rest.
struct ReportTable: View {
    struct Column: Identifiable {
        enum Format: String { case text, number, percent, compact }

        let id: Int
        let key: String
        let title: String
        let align: String?
        let weight: CGFloat
        let format: Format?
        let decimals: Int?
        let unit: String?

        var alignment: Alignment {
            switch align {
            case "right": return .trailing
            case "center": return .center
            default: return .leading
            }
        }
    }

    struct Row: Identifiable {
        let id: Int
        let cells: [JSONValue?]
    }

    let props: [String: JSONValue]
    @State private var showsAll = false
    @State private var hoveredRow: Int?

    static let placeholderRows = 4

    var body: some View {
        let columns = Self.columns(props)
        let rows = Self.rows(props, columns: columns)
        let limit = Self.limit(props)
        let truncates = limit > 0 && rows.count > limit
        let visible = truncates && !showsAll ? Array(rows.prefix(limit)) : rows
        let compact = props.bool("compact") ?? false
        let numeric = Self.numericColumns(rows, columns: columns)
        let weights = columns.map(\.weight)

        VStack(alignment: .leading, spacing: 0) {
            if columns.isEmpty {
                EmptyView()
            } else if rows.isEmpty {
                ForEach(0..<Self.placeholderRows, id: \.self) { _ in
                    WeightedRow(weights: weights) {
                        ForEach(columns) { _ in
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(Color.primary.opacity(0.06))
                                .frame(height: 10)
                                .padding(.horizontal, 12)
                                .padding(.vertical, compact ? 10 : 13)
                        }
                    }
                }
            } else {
                WeightedRow(weights: weights) {
                    ForEach(columns) { column in
                        Text(column.title)
                            .reportFont(size: 11, weight: .semibold)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .padding(.horizontal, 12)
                            .padding(.vertical, compact ? 6 : 8)
                            .frame(maxWidth: .infinity, alignment: Self.alignment(column, numeric: numeric))
                    }
                }
                .accessibilityAddTraits(.isHeader)
                Rectangle()
                    .fill(Color.primary.opacity(0.12))
                    .frame(height: 1)
                ForEach(visible) { row in
                    Rectangle()
                        .fill(ReportTheme.hairline)
                        .frame(height: 1)
                    WeightedRow(weights: weights) {
                        ForEach(Array(columns.enumerated()), id: \.element.id) { index, column in
                            Text(Self.text(row.cells[index], column: column))
                                .reportFont(size: compact ? 11 : 12)
                                .monospacedDigit()
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .padding(.horizontal, 12)
                                .padding(.vertical, compact ? 6 : 8)
                                .frame(maxWidth: .infinity, alignment: Self.alignment(column, numeric: numeric))
                        }
                    }
                    .background(hoveredRow == row.id ? Color.primary.opacity(0.035) : Color.clear)
                    .contentShape(Rectangle())
                    .onHover { hoveredRow = $0 ? row.id : nil }
                }
                if truncates {
                    Rectangle()
                        .fill(ReportTheme.hairline)
                        .frame(height: 1)
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { showsAll.toggle() }
                    } label: {
                        Text(showsAll
                            ? (props.string("lessText") ?? "Show fewer")
                            : Self.moreText(props, count: rows.count))
                            .reportFont(size: 11, weight: .medium)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }
            }
        }
        .animation(.easeInOut(duration: 0.25), value: rows.isEmpty)
    }

    // MARK: Model

    /// The most rows to show at first: 0 shows them all.
    static func limit(_ props: [String: JSONValue]) -> Int {
        props.number("limit").map { $0.clampedInt(to: 1...1000, fallback: 0) } ?? 0
    }

    static func columns(_ props: [String: JSONValue]) -> [Column] {
        let items = props["columns"]?.arrayValue ?? []
        return items.enumerated().compactMap { index, item -> Column? in
            if let key = item.stringValue, !key.isEmpty {
                return Column(id: index, key: key, title: key, align: nil, weight: 1, format: nil, decimals: nil, unit: nil)
            }
            guard let object = item.objectValue, let key = object["key"]?.stringValue, !key.isEmpty else { return nil }
            let weight = CGFloat((object["width"]?.doubleValue ?? 1).clampedFinite(to: 0.1...20, fallback: 1))
            let decimals = (object["decimals"]?.doubleValue ?? 0).clampedInt(to: 0...6, fallback: 0)
            return Column(
                id: index,
                key: key,
                title: object["title"]?.stringValue ?? key,
                align: object["align"]?.stringValue,
                weight: weight,
                format: object["format"]?.stringValue.flatMap(Column.Format.init(rawValue:)),
                decimals: object["decimals"] == nil ? nil : decimals,
                unit: object["unit"]?.stringValue
            )
        }
    }

    static func rows(_ props: [String: JSONValue], columns: [Column]) -> [Row] {
        (props["rows"]?.arrayValue ?? []).enumerated().compactMap { index, item in
            guard let object = item.objectValue else { return nil }
            return Row(id: index, cells: columns.map { object[$0.key] })
        }
    }

    /// The columns whose every present cell is a number, which right-align.
    static func numericColumns(_ rows: [Row], columns: [Column]) -> Set<Int> {
        Set(columns.filter { column in
            column.format != .text && rows.contains { $0.cells[column.id]?.doubleValue != nil }
                && !rows.contains { cell in
                    guard let value = cell.cells[column.id], !value.isEmpty else { return false }
                    return value.doubleValue == nil
                }
        }.map(\.id))
    }

    private static func alignment(_ column: Column, numeric: Set<Int>) -> Alignment {
        column.align == nil && numeric.contains(column.id) ? .trailing : column.alignment
    }

    /// A cell's text: numbers group by default, `percent` appends "%",
    /// `compact` shortens thousands, and a string shows as written.
    static func text(_ value: JSONValue?, column: Column) -> String {
        guard let value, !value.isEmpty else { return "" }
        if let number = value.doubleValue, column.format != .text {
            let unit = column.unit ?? ""
            switch column.format {
            case .percent:
                return Self.format(number, decimals: column.decimals) + "%" + unit
            case .compact:
                return ReportChart.yLabel(number, unit: nil) + unit
            default:
                return Self.format(number, decimals: column.decimals) + unit
            }
        }
        return value.displayString
    }

    static func format(_ number: Double, decimals: Int?) -> String {
        if let decimals {
            return number.formatted(.number.precision(.fractionLength(decimals)))
        }
        return number.formatted(.number.precision(.fractionLength(0...2)))
    }

    private static func moreText(_ props: [String: JSONValue], count: Int) -> String {
        let template = props.string("moreText") ?? "Show all %lld rows"
        return template.replacingOccurrences(of: "%lld", with: count.formatted())
    }
}

/// A row of cells whose widths share the row in proportion to their weights.
struct WeightedRow: Layout {
    var weights: [CGFloat]

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? subviews.map { $0.sizeThatFits(.unspecified).width }.reduce(0, +)
        let heights = zip(subviews, Self.widths(weights, width)).map {
            $0.sizeThatFits(ProposedViewSize(width: $1, height: nil)).height
        }
        return CGSize(width: width, height: heights.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (subview, width) in zip(subviews, Self.widths(weights, bounds.width)) {
            subview.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width
        }
    }

    private static func widths(_ weights: [CGFloat], _ width: CGFloat) -> [CGFloat] {
        let count = max(weights.count, 1)
        let total = weights.reduce(0, +)
        guard total > 0 else { return Array(repeating: width / CGFloat(count), count: weights.count) }
        return weights.map { width * $0 / total }
    }
}

extension JSONValue {
    /// A missing or empty cell.
    var isEmpty: Bool {
        if case .null = self { return true }
        return stringValue == ""
    }
}
