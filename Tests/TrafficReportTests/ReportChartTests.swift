import Foundation
import JSONRenderCore
import Testing
@testable import TrafficReport

struct ReportChartTests {
    @Test("the x axis keeps the first and last label and spreads the rest evenly")
    func xAxisLabelIndices() {
        #expect(ReportChart.xLabelIndices(count: 28, maxLabels: 6) == [0, 5, 11, 16, 22, 27])
        #expect(ReportChart.xLabelIndices(count: 7, maxLabels: 6) == [0, 1, 2, 4, 5, 6])
        #expect(ReportChart.xLabelIndices(count: 5, maxLabels: 6) == [0, 1, 2, 3, 4])
        #expect(ReportChart.xLabelIndices(count: 2, maxLabels: 6) == [0, 1])
        #expect(ReportChart.xLabelIndices(count: 1, maxLabels: 6) == [0])
        #expect(ReportChart.xLabelIndices(count: 0, maxLabels: 6).isEmpty)

        for count in 2...60 {
            for maxLabels in [0, 2, 6, 12, 40] {
                let indices = ReportChart.xLabelIndices(count: count, maxLabels: maxLabels)
                let limit = min(max(maxLabels, 2), count)
                #expect(indices.count == limit)
                #expect(indices.first == 0 && indices.last == count - 1)
                #expect(indices == indices.sorted())
                #expect(Set(indices).count == indices.count)
            }
        }
    }

    @Test("chart rows become points, through xKey and yKey")
    func points() throws {
        let props: [String: JSONValue] = [
            "xKey": "day", "yKey": "visits",
            "data": [
                ["day": "Mon", "visits": 1840],
                ["day": "Tue", "visits": "1,910"],
                ["day": "Wed"],
                ["day": "Thu", "visits": -3],
            ],
        ]
        let points = ReportChart.points(props)
        #expect(points.map(\.label) == ["Mon", "Tue", "Thu"])
        #expect(points.map(\.value) == [1840, 1910, -3])
    }

    @Test("y-axis numbers are compact and take the unit")
    func yAxisLabels() {
        let english = Locale(identifier: "en_US")
        #expect(ReportChart.yLabel(1500, unit: nil, locale: english) == "1.5K")
        #expect(ReportChart.yLabel(15000, unit: nil, locale: english) == "15K")
        #expect(ReportChart.yLabel(212, unit: "人", locale: english) == "212人")
        #expect(ReportChart.yLabel(0, unit: "", locale: english) == "0")
    }

    @Test("long category labels wrap at the first space only when bars are tight")
    func axisLabelWrapping() {
        #expect(ReportChart.axisLabel("Organic Search", count: 6) == "Organic\nSearch")
        #expect(ReportChart.axisLabel("Organic Search", count: 3) == "Organic Search")
        #expect(ReportChart.axisLabel("Direct", count: 7) == "Direct")
    }

    @Test("every x label shows when the labels fit the plot width")
    func labelsFit() {
        let week = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
        #expect(ReportChart.labelsFit(week, count: 7, width: 750))
        let month = (0..<28).map { $0 < 7 ? "11/\(24 + $0)" : "12/\($0 - 6)" }
        #expect(!ReportChart.labelsFit(month, count: 28, width: 750))
        #expect(ReportChart.labelsFit(["United States", "China"], count: 2, width: 200))
        #expect(ReportChart.labelsFit([], count: 0, width: 750))
    }
}
