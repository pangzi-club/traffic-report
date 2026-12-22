import JSONRenderCore
import SwiftUI
import Testing
@testable import TrafficReport

/// The data-display components batch: Table, Delta, chart series, and the
/// Metric and ListItem additions.
struct ReportComponentsTests {
    private func column(_ format: ReportTable.Column.Format? = nil, decimals: Int? = nil, unit: String? = nil) -> ReportTable.Column {
        ReportTable.Column(id: 0, key: "v", title: "v", align: nil, weight: 1, format: format, decimals: decimals, unit: unit)
    }

    @Test("table columns parse from objects or key strings, and rows read by key")
    func tableColumnsAndRows() {
        let props: [String: JSONValue] = [
            "columns": [["key": "page", "width": 2], "visits", ["key": "share", "format": "percent", "decimals": 1]],
            "rows": [["page": "/", "visits": 3657, "share": 12.13], ["page": "/zh", "visits": "938"]],
        ]
        let columns = ReportTable.columns(props)
        #expect(columns.map(\.key) == ["page", "visits", "share"])
        #expect(columns.map(\.title) == ["page", "visits", "share"])
        #expect(columns.map(\.weight) == [2, 1, 1])
        #expect(columns[2].format == .percent && columns[2].decimals == 1)

        let rows = ReportTable.rows(props, columns: columns)
        #expect(rows.count == 2)
        #expect(rows[1].cells.map { $0?.displayString } == ["/zh", "938", nil])
        // `visits` holds a string in one row, so only `share` is numeric.
        #expect(ReportTable.numericColumns(rows, columns: columns) == [2])
        // No limit shows every row; a limit counts from one.
        #expect(ReportTable.limit(props) == 0)
        #expect(ReportTable.limit(["limit": .number(5)]) == 5)
        #expect(ReportTable.limit(["limit": .number(0)]) == 1)
        #expect(ReportTable.limit(["limit": .number(5000)]) == 1000)
    }

    @Test("table numbers group, take percent and decimals, and strings show as written")
    func tableCellText() {
        #expect(ReportTable.text(.number(3657), column: column()) == "3,657")
        #expect(ReportTable.text(.number(12.1345), column: column()) == "12.13")
        #expect(ReportTable.text(.number(12.1345), column: column(.percent, decimals: 1)) == "12.1%")
        #expect(ReportTable.text(.number(15000), column: column(nil, unit: "人")) == "15,000人")
        #expect(ReportTable.text(.number(12), column: column(.text)) == "12")
        #expect(ReportTable.text(.string("0:07"), column: column(.percent)) == "0:07")
        #expect(ReportTable.text(nil, column: column()) == "")
        #expect(ReportTable.text(.null, column: column()) == "")
        #expect(ReportTable.text(.number(15000), column: column(.compact)) != "15,000")
    }

    @Test("a delta takes its direction from the value or the prop, and signs its numbers")
    func delta() {
        #expect(ReportDelta.direction(["value": .number(-60.8)]) == "down")
        #expect(ReportDelta.direction(["value": .string("−60.8%")]) == "down")
        #expect(ReportDelta.direction(["value": .number(0)]) == "flat")
        #expect(ReportDelta.direction(["value": .number(5), "direction": "flat"]) == "flat")
        #expect(ReportDelta.direction(["value": .string("n/a")]) == nil)

        #expect(ReportDelta.text(["value": .number(60.8), "format": "percent"]) == "+60.8%")
        #expect(ReportDelta.text(["value": .number(-60.8), "format": "percent"]) == "−60.8%")
        #expect(ReportDelta.text(["value": .number(3657)]) == "+3,657")
        #expect(ReportDelta.text(["value": .string("+495.7%")]) == "+495.7%")
        #expect(ReportDelta.text(["value": .number(0)]) == "0")
    }

    @Test("charts take series, or one series from data, with colors by order or tint")
    func chartSeries() {
        let props: [String: JSONValue] = ["series": [
            ["name": "本期", "data": [["x": "Mon", "y": 1]]],
            ["name": "上期", "tint": "gray", "data": [["x": "Mon", "y": 2]]],
            ["name": "no data"],
        ]]
        let series = ReportChart.series(props)
        #expect(series.map(\.name) == ["本期", "上期"])
        #expect(series[1].points.map(\.value) == [2])
        #expect(ReportChart.color(series[0], index: 0, single: false) == ReportChart.palette[0])
        #expect(ReportChart.color(series[1], index: 1, single: false) == ReportTheme.tint("gray"))
        #expect(ReportChart.series(["data": [["x": "Mon", "y": 1]]]).count == 1)
        #expect(ReportChart.series([:]).isEmpty)
        #expect(ReportChart.series(["series": .array([]), "data": [["x": "Mon", "y": 1]]]).count == 1)
    }

    @Test("metric arrows follow the trend, and a list item's badge is an object or a string")
    func metricAndBadge() {
        #expect(ReportMetric.trendSymbol("flat") == "arrow.right")
        #expect(ReportMetric.trendSymbol("sideways") == nil)

        let badge = ReportListItem.badge(["badge": ["text": "新", "variant": "success"]])
        #expect(badge?.text == "新" && badge?.variant == "success")
        #expect(ReportListItem.badge(["badge": "内部流量"])?.variant == "default")
        #expect(ReportListItem.badge(["badge": ["variant": "success"]]) == nil)
        #expect(ReportListItem.badge([:]) == nil)
    }

    @Test("a segmented control's options come from strings or {label, value}; the choice follows state, then local, then the first")
    func segmented() {
        let options = ReportSegmented.options(["options": ["7 天", ["label": "28 天", "value": 28]]])
        #expect(options.map(\.label) == ["7 天", "28 天"])
        #expect(options.map(\.id) == ["7 天", "28"])
        #expect(ReportSegmented.selected(options, state: .number(28), local: nil) == "28")
        #expect(ReportSegmented.selected(options, state: .string("90 天"), local: .string("7 天")) == "7 天")
        #expect(ReportSegmented.selected(options, state: nil, local: nil) == "7 天")
        #expect(ReportSegmented.selected([], state: nil, local: nil) == nil)
    }

    @Test("tabs resolve their panel from a position or a label")
    func tabs() {
        let tabs = ReportTabs.tabs(["tabs": ["渠道", ["label": "地区"], "页面"]])
        #expect(tabs == ["渠道", "地区", "页面"])
        #expect(ReportTabs.index(tabs, state: .number(2), local: nil) == 2)
        #expect(ReportTabs.index(tabs, state: .string("地区"), local: nil) == 1)
        #expect(ReportTabs.index(tabs, state: .string("nope"), local: .number(2)) == 2)
        #expect(ReportTabs.index(tabs, state: nil, local: nil) == 0)
    }

    @Test("markdown splits paragraphs and list items and keeps inline styles")
    func markdown() {
        let blocks = ReportMarkdown.blocks(from: "**Direct** 占 86%\n第二行同段\n\n- 无序\n1. 有序\n2) 另一种\n\n普通")
        #expect(blocks.count == 5)
        guard case .paragraph(let first) = blocks[0] else {
            Issue.record("the first block is not a paragraph")
            return
        }
        #expect(String(first.characters) == "Direct 占 86% 第二行同段")
        #expect(first.runs.contains { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true })
        #expect(blocks[1] == .item(marker: "•", text: ReportMarkdown.inline("无序")))
        #expect(blocks[2] == .item(marker: "1.", text: ReportMarkdown.inline("有序")))
        #expect(blocks[3] == .item(marker: "2)", text: ReportMarkdown.inline("另一种")))
        #expect(blocks[4] == .paragraph(ReportMarkdown.inline("普通")))
        #expect(ReportMarkdown.blocks(from: "").isEmpty)
    }

    @Test("a metric's sparkline needs two points")
    func sparkline() {
        #expect(ReportMetric.sparkline(["sparkline": [["x": "Mon", "y": 1]]]) == nil)
        #expect(ReportMetric.sparkline([:]) == nil)
        let points = ReportMetric.sparkline(["sparkline": [["x": "Mon", "y": 1], ["x": "Tue", "y": 2]]])
        #expect(points?.map(\.value) == [1, 2])
    }

    @Test("a grid's spans come from a map keyed by child and a row breaks before a span that does not fit")
    func gridSpans() {
        #expect(ReportGrid.spans(["columns": 3, "span": ["chart": 2, "k": 9]], ids: ["k", "chart", "x"]) == [3, 2, 1])
        #expect(ReportGrid.spans([:], ids: ["a", "b"]) == [1, 1])
        #expect(ReportGrid.gap("lg") == 20 && ReportGrid.gap(.number(6)) == 6 && ReportGrid.gap(nil) == 12)

        let slots = ReportGridLayout.slots(spans: [1, 1, 2, 3, 1], count: 3)
        #expect(slots.map(\.row) == [0, 0, 1, 2, 3])
        #expect(slots.map(\.column) == [0, 1, 0, 0, 0])
        #expect(slots.map(\.span) == [1, 1, 2, 3, 1])
        #expect(ReportGridLayout.slots(spans: [2, 2], count: 6).map(\.span) == [2, 2])
    }
}
