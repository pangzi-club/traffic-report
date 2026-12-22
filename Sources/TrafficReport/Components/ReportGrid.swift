import JSONRenderCatalog
import JSONRenderCore
import JSONRenderSwiftUI
import SwiftUI

/// `Grid`: the catalog's equal-width columns, plus `span`, a map from a
/// child key to the number of columns it takes: `{"chart": 3}`. A row breaks
/// before a child that does not fit, and a span wider than the row's column
/// count shrinks to it. Without `span` the catalog's own grid renders, which
/// stretches a `Card` to its row's height; the span layout stretches only
/// components that fill their cell, such as `Metric`.
struct ReportGrid: View {
    let context: ComponentRenderContext<AnyView>
    @Environment(\.jsonRenderTextScale) private var textScale

    var body: some View {
        let spans = Self.spans(context.props, ids: context.childIDs)
        if spans.contains(where: { $0 > 1 }) {
            spanned(spans)
        } else {
            NativeCatalog.components["Grid"]?.render(context)
        }
    }

    private func spanned(_ spans: [Int]) -> some View {
        let columns = (context.props.number("columns") ?? 2).clampedInt(to: 1...6, fallback: 2)
        let spacing = Self.gap(context.props["gap"] ?? context.props["spacing"])
        let minWidth = CGFloat((context.props.number("minWidth") ?? 140).clampedFinite(to: 60...600, fallback: 140)) * textScale
        return ReportGridLayout(columns: columns, spacing: spacing, spans: spans, minColumnWidth: minWidth) {
            ForEach(Array(zip(context.childIDs, context.children)), id: \.0) { _, child in
                child
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The span of each child, in order: `span` keyed by child key, 1 by
    /// default, never more than the column count.
    static func spans(_ props: [String: JSONValue], ids: [String]) -> [Int] {
        let columns = (props.number("columns") ?? 2).clampedInt(to: 1...6, fallback: 2)
        let spanned = props.object("span") ?? [:]
        return ids.map { id in
            (spanned[id]?.doubleValue ?? 1).clampedInt(to: 1...max(columns, 1), fallback: 1)
        }
    }

    /// The catalog's gap tokens, as points.
    static func gap(_ value: JSONValue?) -> CGFloat {
        if let number = value?.doubleValue {
            return CGFloat(number.clampedFinite(to: 0...400, fallback: 12))
        }
        switch value?.stringValue {
        case "none": return 0
        case "xs": return 4
        case "sm": return 8
        case "md": return 12
        case "lg": return 20
        case "xl": return 28
        default: return 12
        }
    }
}

/// Equal columns where a cell may span several; rows break when the next
/// cell does not fit, and every cell in a row takes the row's height. When
/// the columns would be narrower than `minColumnWidth`, the layout uses fewer
/// of them, as the catalog's grid does.
struct ReportGridLayout: Layout {
    var columns: Int
    var spacing: CGFloat
    var spans: [Int]
    var minColumnWidth: CGFloat

    struct Slot: Equatable {
        var row: Int
        var column: Int
        var span: Int
    }

    /// Where each cell sits: a new row before a cell whose span does not fit
    /// the rest of the current one.
    static func slots(spans: [Int], count: Int) -> [Slot] {
        var slots: [Slot] = []
        var row = 0
        var column = 0
        for span in spans.map({ max(1, min($0, count)) }) {
            if column + span > count {
                row += 1
                column = 0
            }
            slots.append(Slot(row: row, column: column, span: span))
            column += span
        }
        return slots
    }

    private func columnCount(width: CGFloat) -> Int {
        guard width.isFinite, width > 0, minColumnWidth.isFinite else { return columns }
        let fit = ((width + spacing) / (minColumnWidth + spacing)).rounded(.down)
        return max(1, min(columns, Int(min(fit, CGFloat(columns)))))
    }

    private func metrics(width: CGFloat, subviews: Subviews) -> (slots: [Slot], columnWidth: CGFloat, rowHeights: [CGFloat]) {
        let count = columnCount(width: width)
        let columnWidth = max(0, (width - spacing * CGFloat(count - 1)) / CGFloat(count))
        let slots = Self.slots(spans: spans.count == subviews.count ? spans : subviews.indices.map { spans.indices.contains($0) ? spans[$0] : 1 }, count: count)
        let rows = (slots.map(\.row).max() ?? 0) + 1
        var heights = Array(repeating: CGFloat(0), count: rows)
        for (index, slot) in slots.enumerated() where index < subviews.count {
            let size = subviews[index].sizeThatFits(ProposedViewSize(width: Self.width(slot, columnWidth: columnWidth, spacing: spacing), height: nil))
            heights[slot.row] = max(heights[slot.row], size.height)
        }
        return (slots, columnWidth, heights)
    }

    private static func width(_ slot: Slot, columnWidth: CGFloat, spacing: CGFloat) -> CGFloat {
        CGFloat(slot.span) * columnWidth + CGFloat(slot.span - 1) * spacing
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? subviews.map { $0.sizeThatFits(.unspecified).width }.reduce(0, +)
        let m = metrics(width: width, subviews: subviews)
        return CGSize(width: width, height: m.rowHeights.reduce(0, +) + spacing * CGFloat(m.rowHeights.count - 1))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let m = metrics(width: bounds.width, subviews: subviews)
        var y = bounds.minY
        for (row, height) in m.rowHeights.enumerated() {
            for (index, slot) in m.slots.enumerated() where slot.row == row && index < subviews.count {
                let x = bounds.minX + CGFloat(slot.column) * (m.columnWidth + spacing)
                subviews[index].place(
                    at: CGPoint(x: x, y: y),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(width: Self.width(slot, columnWidth: m.columnWidth, spacing: spacing), height: height)
                )
            }
            y += height + spacing
        }
    }
}
