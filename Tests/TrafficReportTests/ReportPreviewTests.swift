import AppKit
import Testing
@testable import TrafficReport

struct ReportPreviewTests {
    @MainActor
    @Test("a report renders to a full-height PNG at twice the width")
    func rendersPNG() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ReportPreviewTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ReportStore(directory: directory)
        let report = try store.add(title: "Weekly", site: "example.com", text: ReportSamples.weekly)

        for dark in [nil, true] as [Bool?] {
            let data = try ReportPreview.png(for: report, width: 600, dark: dark)
            let bitmap = try #require(NSBitmapImageRep(data: data))
            #expect(bitmap.pixelsWide == 1200)
            #expect(bitmap.pixelsHigh > 1000, "the whole report, not a window-sized crop")
        }
    }
}
