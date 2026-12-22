#if DEBUG
import Foundation

/// Sample reports for Xcode Previews, written under the temporary directory so
/// previews never depend on the developer's real report folder.
@MainActor
enum PreviewFixtures {
    static let reportDirectory: URL = FileManager.default.temporaryDirectory
        .appendingPathComponent("TrafficReportPreviews", isDirectory: true)

    static let store: ReportStore = {
        let store = ReportStore(directory: reportDirectory)
        if store.reports.isEmpty {
            _ = try? store.add(
                title: "Weekly traffic",
                site: "example.com",
                text: ReportSamples.weekly
            )
            _ = try? store.add(
                title: "Pricing page deep-dive",
                site: "example.com",
                text: ReportSamples.weeklyStreamPrefix,
                isComplete: false
            )
            _ = try? store.add(title: "Launch day", site: "docs.example.com", text: ReportSamples.weekly)
        }
        return store
    }()

    static var weekly: Report {
        store.reports.first { $0.title == "Weekly traffic" }!
    }
}
#endif

