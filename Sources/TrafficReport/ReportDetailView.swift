import SwiftUI
import JSONRenderCore
import JSONRenderCatalog
import JSONRenderSwiftUI

/// One report: a metadata line with the site, the time and any issues, then
/// the spec rendered with the native catalog, all in one scroll. A stream
/// that is still arriving renders with `loading`, so children that have not
/// come yet are skipped quietly.
public struct ReportDetailView: View {
    @EnvironmentObject private var store: ReportStore
    let reportID: UUID

    @State private var showsIssues = false

    /// One registry for every report: the native catalog with the app's
    /// components on top, and appearance animation, so an appended chunk
    /// fades its new elements in.
    static let registry = ReportComponents.registry

    public init(reportID: UUID) {
        self.reportID = reportID
    }

    public var body: some View {
        if let report = store.report(id: reportID) {
            let issues = ReportDocument.issues(for: report) ?? []
            let spec = ReportDocument.spec(for: report)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        header(report, issues: issues)
                        if showsIssues, !issues.isEmpty {
                            issuesList(issues)
                        }
                        outline(ReportDocument.outline(for: spec), proxy: proxy)
                        JSONRenderView(
                            spec: spec,
                            registry: Self.registry,
                            loading: !report.isComplete,
                            animation: .default
                        )
                            .padding(.horizontal, 28)
                            .padding(.top, 14)
                            .padding(.bottom, 24)
                            .frame(maxWidth: 860, alignment: .top)
                            .frame(maxWidth: .infinity, alignment: .top)
                    }
                }
            }
            .navigationTitle(report.title)
            .toolbar {
                ToolbarItem(placement: .navigation) {
                    Text(report.title)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                }
            }
        } else {
            EmptyView()
        }
    }

    // MARK: Header

    /// The report's sections as a row of anchors: a heading the reader clicks
    /// scrolls to. Only a report with several sections gets one.
    @ViewBuilder
    private func outline(_ items: [ReportOutlineItem], proxy: ScrollViewProxy) -> some View {
        if items.count >= 2 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(items) { item in
                        Button {
                            withAnimation(.easeInOut(duration: 0.3)) {
                                proxy.scrollTo(item.key, anchor: .top)
                            }
                        } label: {
                            Text(item.text)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    Color.primary.opacity(0.05),
                                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                                )
                        }
                        .buttonStyle(.plain)
                        .padding(.vertical, 2)
                    }
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 6)
        }
    }

    /// One slim line under the toolbar. The window already names the report
    /// in its title, and a report usually opens with its own heading, so this
    /// row carries only the metadata and the issue count.
    private func header(_ report: Report, issues: [ReportIssue]) -> some View {
        HStack(spacing: 8) {
            if let site = report.site {
                Text(site)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.accentColor)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.accentColor.opacity(0.12)))
            }
            Text(Self.formatter.string(from: report.updatedAt))
                .font(.system(size: 11))
                .foregroundColor(.secondary)
            if !report.isComplete {
                Label {
                    l10n("Streaming")
                } icon: {
                    Image(systemName: "dot.radiowaves.left.and.right")
                }
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(.secondary)
                .labelStyle(.titleAndIcon)
            }
            l10n("%lld elements", ReportDocument.elementCount(of: report))
                .font(.system(size: 11))
                .foregroundColor(.secondary)
            Spacer()
            if !issues.isEmpty {
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        showsIssues.toggle()
                    }
                } label: {
                    Label {
                        Text("\(issues.count)")
                    } icon: {
                        Image(systemName: issues.allSatisfy { $0.severity == .warning }
                            ? "exclamationmark.triangle.fill"
                            : "xmark.octagon.fill")
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(issues.allSatisfy { $0.severity == .warning } ? .orange : .red)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help(l10nString("Show issues"))
            }
        }
        .frame(height: 22)
        .padding(.horizontal, 28)
        .padding(.top, 8)
        .padding(.bottom, 2)
    }

    private func issuesList(_ issues: [ReportIssue]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(issues.enumerated()), id: \.offset) { _, issue in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: issue.severity == .error ? "xmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 11))
                        .foregroundColor(issue.severity == .error ? .red : .orange)
                    VStack(alignment: .leading, spacing: 1) {
                        if let key = issue.elementKey {
                            Text(key)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundColor(.secondary)
                        }
                        Text(issue.message)
                            .font(.system(size: 12))
                            .textSelection(.enabled)
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 10)
        }
        .background(Color.primary.opacity(0.035))
    }

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.doesRelativeDateFormatting = true
        return formatter
    }()
}

#if DEBUG
#Preview {
    ReportDetailView(reportID: PreviewFixtures.weekly.id)
        .environmentObject(PreviewFixtures.store)
        .frame(width: 720, height: 900)
        .background(Color(nsColor: .controlBackgroundColor))
}
#endif

