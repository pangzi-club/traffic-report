import SwiftUI
import UniformTypeIdentifiers

/// The main window: a sidebar of reports under the titlebar, and the selected
/// report in the detail column.
public struct ContentView: View {
    @EnvironmentObject private var store: ReportStore
    @EnvironmentObject private var navigation: NavigationStore
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var toolbarStripHeight: CGFloat = 52
    @State private var isFullScreen = false
    @State private var isOpeningFile = false
    @State private var importError: String?

    public init() {}

    public var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView(
                store: store,
                selection: $navigation.selection,
                topPadding: isFullScreen ? 8 : toolbarStripHeight + 8,
                onOpenFile: presentFilePicker,
                openFile: openFile
            )
                .toolbar(removing: .sidebarToggle)
                .navigationSplitViewColumnWidth(min: 220, ideal: 260)
        } detail: {
            detailContent
                .overlay(alignment: .top) {
                    if !isFullScreen {
                        pageColor
                            .frame(height: toolbarStripHeight)
                            .frame(maxHeight: .infinity, alignment: .top)
                            .ignoresSafeArea(.container, edges: .top)
                            .allowsHitTesting(false)
                    }
                }
        }
        .navigationSplitViewStyle(.balanced)
        .background(pageColor)
        .toolbarBackground(.hidden, for: .windowToolbar)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button(action: toggleSidebar) {
                    Label {
                        l10n("Toggle Sidebar")
                    } icon: {
                        Image(systemName: "sidebar.leading")
                    }
                }
                .labelStyle(.iconOnly)
                .help(l10n("Toggle Sidebar"))
                .focusEffectDisabled()
                // Toolbar adds 5pt; this puts the visible glyph on the list card's 20pt inset.
                .padding(.leading, 8)
            }
            ToolbarItem {
                Spacer()
            }
            ToolbarItemGroup(placement: .primaryAction) {
                Button(action: presentFilePicker) {
                    Label {
                        l10n("Open Report…")
                    } icon: {
                        Image(systemName: "doc.badge.plus")
                    }
                }
                .help(l10n("Open Report…"))
                .focusEffectDisabled()
            }
        }
        .background(
            GeometryReader { geometry in
                Color.clear
                    .onAppear {
                        updateToolbarStrip(geometry.safeAreaInsets.top)
                    }
                    .onChange(of: geometry.safeAreaInsets.top) { _, height in
                        updateToolbarStrip(height)
                    }
            }
        )
        .background(WindowChrome(isFullScreen: $isFullScreen))
        .onAppear {
            if case .report(let id) = navigation.selection,
               !store.reports.contains(where: { $0.id == id }) {
                navigation.selection = store.reports.first.map { .report($0.id) }
            } else if navigation.selection == nil {
                navigation.selection = store.reports.first.map { .report($0.id) }
            }
        }
        .fileImporter(
            isPresented: $isOpeningFile,
            allowedContentTypes: ContentView.importableTypes
        ) { result in
            switch result {
            case .success(let url):
                openFile(url)
            case .failure(let error):
                Log.reports.error("File picker failed: \(error.localizedDescription)")
            }
        }
        .alert(
            l10nString("Couldn't open the report"),
            isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })
        ) {
            Button(role: .cancel) {} label: { l10n("OK") }
        } message: {
            Text(importError ?? "")
        }
    }

    /// Report documents a person can open by hand: a spec or a JSONL stream.
    static var importableTypes: [UTType] {
        var types: [UTType] = [.json, .text, .plainText]
        if let jsonl = UTType(filenameExtension: "jsonl") {
            types.append(jsonl)
        }
        return types
    }

    private var pageColor: Color {
        Color(nsColor: .controlBackgroundColor)
    }

    /// Keeps the page-colored strip above the detail column in sync with the
    /// transparent toolbar.
    private func updateToolbarStrip(_ height: CGFloat) {
        // Retain the last windowed height while full screen removes the safe
        // area, so the strip is ready in the same frame as the toolbar returns.
        guard height > 0.5, abs(height - toolbarStripHeight) > 0.5 else { return }
        toolbarStripHeight = height
    }

    @ViewBuilder
    private var detailContent: some View {
        switch navigation.selection {
        case .report(let id):
            if store.report(id: id) != nil {
                ReportDetailView(reportID: id)
                    .id(id)
            } else {
                placeholder
            }
        case nil:
            placeholder
        }
    }

    private var placeholder: some View {
        PlaceholderView(hasReports: !store.reports.isEmpty) {
            presentFilePicker()
        }
    }

    private func presentFilePicker() {
        isOpeningFile = true
    }

    /// Adds a report from a file the person chose or dropped on the sidebar.
    func openFile(_ url: URL) {
        do {
            let text = try String(contentsOf: url, encoding: .utf8)
            let title = url.deletingPathExtension().lastPathComponent
            let report = try store.add(title: title, text: text, isComplete: true)
            navigation.selection = .report(report.id)
        } catch let error as ReportStore.StoreError {
            importError = error.localizedDescription
            Log.reports.error("Open report failed: \(error)")
        } catch {
            importError = error.localizedDescription
            Log.reports.error("Open report failed: \(error.localizedDescription)")
        }
    }

    private func toggleSidebar() {
        withAnimation {
            columnVisibility = columnVisibility == .detailOnly ? .all : .detailOnly
        }
    }
}

///
/// `.toolbar(.hidden, for: .windowToolbar)` only empties the titlebar: the top
/// safe area keeps the toolbar height and, before macOS 26, the full-screen
/// auto-hide overlay loses its traffic lights. `NSToolbar.isVisible` collapses
/// the safe area and leaves the buttons alone.
private struct WindowChrome: NSViewRepresentable {
    @Binding var isFullScreen: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(isFullScreen: $isFullScreen)
    }

    func makeNSView(context: Context) -> WindowTrackingView {
        let view = WindowTrackingView()
        view.onWindowChange = { [weak coordinator = context.coordinator] window in
            coordinator?.attach(to: window)
        }
        return view
    }

    func updateNSView(_ view: WindowTrackingView, context: Context) {
        context.coordinator.isFullScreen = $isFullScreen
        context.coordinator.attach(to: view.window)
    }

    static func dismantleNSView(_ view: WindowTrackingView, coordinator: Coordinator) {
        view.onWindowChange = nil
        coordinator.attach(to: nil)
    }

    final class Coordinator {
        var isFullScreen: Binding<Bool>

        private weak var window: NSWindow?
        private var styleMaskObservation: NSKeyValueObservation?
        private var observations: [NSObjectProtocol] = []
        private var isExitingFullScreen = false

        init(isFullScreen: Binding<Bool>) {
            self.isFullScreen = isFullScreen
        }

        deinit {
            removeObservations()
        }

        func attach(to window: NSWindow?) {
            if self.window === window {
                if let window {
                    sync(to: window)
                }
                return
            }
            removeObservations()
            isExitingFullScreen = false
            self.window = window

            guard let window else { return }

            sync(to: window)
            DispatchQueue.main.async { [weak self, weak window] in
                if let window {
                    self?.sync(to: window)
                }
            }

            styleMaskObservation = window.observe(\.styleMask, options: [.new]) { [weak self, weak window] _, _ in
                DispatchQueue.main.async {
                    if let window {
                        self?.sync(to: window)
                    }
                }
            }

            let center = NotificationCenter.default
            observations.append(center.addObserver(
                forName: NSWindow.willEnterFullScreenNotification,
                object: window,
                queue: .main
            ) { [weak self] _ in
                self?.isExitingFullScreen = false
                self?.publish(true)
            })
            observations.append(center.addObserver(
                forName: NSWindow.didEnterFullScreenNotification,
                object: window,
                queue: .main
            ) { [weak self, weak window] _ in
                guard let self, let window else { return }
                self.setToolbar(window, visible: false)
            })
            observations.append(center.addObserver(
                forName: NSWindow.willExitFullScreenNotification,
                object: window,
                queue: .main
            ) { [weak self] _ in
                self?.isExitingFullScreen = true
            })
            observations.append(center.addObserver(
                forName: NSWindow.didExitFullScreenNotification,
                object: window,
                queue: .main
            ) { [weak self] _ in
                self?.isExitingFullScreen = false
                self?.publish(false)
            })
        }

        private func sync(to window: NSWindow) {
            let isActuallyFullScreen = window.styleMask.contains(.fullScreen)
            guard isActuallyFullScreen || !isExitingFullScreen else { return }
            setToolbar(window, visible: !isActuallyFullScreen)
            publish(isActuallyFullScreen)
        }

        /// The toolbar can come back on its own during the transition, and it may
        /// not exist yet on the first pass, so every sync re-asserts the state.
        private func setToolbar(_ window: NSWindow, visible: Bool) {
            guard let toolbar = window.toolbar, toolbar.isVisible != visible else { return }
            toolbar.isVisible = visible
        }

        private func publish(_ value: Bool) {
            guard isFullScreen.wrappedValue != value else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isFullScreen.wrappedValue != value else { return }
                self.isFullScreen.wrappedValue = value
            }
        }

        private func removeObservations() {
            styleMaskObservation = nil
            let center = NotificationCenter.default
            observations.forEach(center.removeObserver)
            observations.removeAll()
        }
    }

    final class WindowTrackingView: NSView {
        var onWindowChange: ((NSWindow?) -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            onWindowChange?(window)
        }
    }
}


private struct PlaceholderView: View {
    let hasReports: Bool
    let openFile: () -> Void

    private var message: String {
        hasReports ? "Select a report on the left" : "No reports yet"
    }

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "chart.bar.xaxis")
                .font(.system(size: 40, weight: .light))
                .foregroundColor(.secondary.opacity(0.5))
                .padding(24)
                .background(Circle().fill(Color.primary.opacity(0.04)))
            l10n(message)
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(.secondary)
            if !hasReports {
                l10n("Ask your agent to look at a site's traffic and push a report, or open a report file.")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 360)
                Button(action: openFile) {
                    l10n("Open Report…")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .controlBackgroundColor))
    }
}

// MARK: - Sidebar

private struct SidebarView: View {
    @ObservedObject var store: ReportStore
    @Binding var selection: SidebarSelection?
    let topPadding: CGFloat
    let onOpenFile: () -> Void
    let openFile: (URL) -> Void

    @State private var hoveredReportID: UUID?
    @State private var addHovered = false
    @State private var dropTargeted = false

    private var selectedReportID: UUID? {
        if case .report(let id) = selection { return id }
        return nil
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                l10n("Reports")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.secondary)
                Spacer()
                if !store.reports.isEmpty {
                    Text("\(store.reports.count)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.primary.opacity(0.06)))
                }
            }
            .frame(height: 20)
            .padding(.horizontal, 16)
            .padding(.top, topPadding)
            .padding(.bottom, 8)

            if store.reports.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "chart.bar.doc.horizontal")
                        .font(.system(size: 30, weight: .light))
                        .foregroundColor(.secondary.opacity(0.4))
                    l10n("Reports your agent pushes appear here")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary.opacity(0.7))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(store.reports) { report in
                            let isSelected = report.id == selectedReportID
                            Button {
                                selection = .report(report.id)
                            } label: {
                                SidebarRowView(
                                    report: report,
                                    isSelected: isSelected,
                                    isHovered: report.id == hoveredReportID
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                            .onHover { hovering in
                                hoveredReportID = hovering ? report.id : nil
                            }
                            .contextMenu {
                                Button(role: .destructive) {
                                    if selectedReportID == report.id { selection = nil }
                                    store.remove(report.id)
                                } label: {
                                    l10n("Remove")
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 10)
                }
            }

            addButton
                .padding(.horizontal, 10)
                .padding(.top, 6)
                .padding(.bottom, 12)
        }
        // The sidebar is drawn under the transparent titlebar; reserve the
        // traffic-light strip in the header padding instead of letting
        // NavigationSplitView add its own (doubled) top inset. No background is
        // painted here: the split view's native translucent sidebar material
        // shows the desktop through.
        .ignoresSafeArea(.container, edges: .top)
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            var isDirectory: ObjCBool = false
            guard !FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) || !isDirectory.boolValue else {
                return false
            }
            openFile(url)
            return true
        } isTargeted: { dropTargeted = $0 }
        .overlay {
            if dropTargeted {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.accentColor.opacity(0.08))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.accentColor, lineWidth: 2)
                    )
                    .padding(5)
                    .allowsHitTesting(false)
            }
        }
    }

    private var addButton: some View {
        Button(action: onOpenFile) {
            HStack(spacing: 10) {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(addHovered ? .primary : .secondary)
                    .frame(width: 28, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.primary.opacity(0.06))
                    )
                l10n("Open Report…")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.secondary)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(addHovered ? Color.primary.opacity(0.05) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { addHovered = $0 }
    }
}

private struct SidebarRowView: View {
    let report: Report
    let isSelected: Bool
    let isHovered: Bool

    private var tint: Color { SitePalette.color(for: report.site ?? report.title) }

    private var subtitle: String {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.doesRelativeDateFormatting = true
        return [report.site, formatter.string(from: report.updatedAt)].compactMap { $0 }.joined(separator: "  ·  ")
    }

    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(tint.gradient)
                .frame(width: 28, height: 28)
                .overlay(
                    Image(systemName: "chart.bar.xaxis")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white)
                )
                .shadow(color: tint.opacity(0.4), radius: 2, y: 1)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(report.title)
                        .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                        .foregroundColor(isSelected ? .white : .primary)
                        .lineLimit(1)
                    if !report.isComplete {
                        Text(l10nString("Streaming"))
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundColor(isSelected ? .white : .accentColor)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill((isSelected ? Color.white : Color.accentColor).opacity(0.18)))
                    }
                }
                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundColor(isSelected ? .white.opacity(0.7) : .secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? Color.accentColor : isHovered ? Color.primary.opacity(0.05) : Color.clear)
        )
        .contentShape(Rectangle())
    }
}

/// A stable tint per site, so two reports about the same site share a color.
enum SitePalette {
    static let colors: [Color] = [.blue, .purple, .pink, .red, .orange, .green, .teal, .cyan, .indigo, .brown]

    /// djb2 hash: `hashValue` changes on every launch, this keeps each site's
    /// color stable across launches.
    static func color(for key: String) -> Color {
        var hash: UInt64 = 5381
        for byte in key.utf8 {
            hash = (hash &<< 5) &+ hash &+ UInt64(byte)
        }
        return colors[Int(hash % UInt64(colors.count))]
    }
}

#if DEBUG
#Preview {
    ContentView()
        .environmentObject(ReportStore(directory: PreviewFixtures.reportDirectory))
        .environmentObject(NavigationStore())
        .frame(width: 1080, height: 720)
        .background(Color(nsColor: .controlBackgroundColor))
}
#endif
