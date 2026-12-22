import AppKit
import MSP
import TrafficReport
import SwiftUI

@main
struct TrafficReportApp: App {
    @StateObject private var settings = SettingsStore()
    @StateObject private var store = ReportStore()
    @StateObject private var navigation = NavigationStore()
    @StateObject private var agentServer = AgentServer(for: .app)
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.openWindow) private var openWindow

    init() {
        // CLI subcommands (`TrafficReportApp push` / `skill` / `help`) print
        // and exit before the GUI comes up; anything else falls through to
        // the normal launch below.
        AgentCLI.shared.handleIfNeeded()
        // From a bundle: link ~/.local/bin/trafficreportctl to this binary so
        // the agent has a short command. The bundled skill is the user's call
        // — Settings › Agent links and unlinks it — so nothing else is written
        // at launch.
        AgentCLI.shared.installCommandLinkIfNeeded()
        Log.bootstrap()
    }

    var body: some Scene {
        // A Window scene is a single unique instance, so the default reopen
        // handling and openWindow(id:) can never produce a second main window.
        Window("", id: "main") {
            ContentView()
                .environmentObject(settings)
                .environmentObject(store)
                .environmentObject(navigation)
                .preferredColorScheme(settings.theme.colorScheme)
                .frame(minWidth: 760, minHeight: 500)
                .onAppear {
                    // `open` must not pull focus: it only makes sure a window
                    // exists for the selection to land in. `show` is what
                    // brings the app forward.
                    let reopenWindow = {
                        let visible = NSApplication.shared.windows.contains { $0.isVisible && $0.canBecomeMain }
                        if !visible { openWindow(id: "main") }
                    }
                    let showWindow = {
                        openWindow(id: "main")
                        NSApplication.shared.activate(ignoringOtherApps: true)
                    }
                    appDelegate.openMainWindow = { openWindow(id: "main") }
                    let handler = makeAgentHandler(reopenWindow: reopenWindow, showWindow: showWindow)
                    agentServer.provide { await handler.handle($0) }
                    agentServer.start()
                }
        }
        .defaultSize(width: 1080, height: 720)
        .defaultPosition(.center)
        .windowToolbarStyle(.unified(showsTitle: false))
        .windowStyle(.hiddenTitleBar)

        // A standard Settings scene: singleton, fixed to its content size,
        // centered, and opened from the app menu (⌘,). It is not restored at
        // launch and needs no programmatic opener.
        Settings {
            SettingsView()
                .environmentObject(settings)
                .preferredColorScheme(settings.theme.colorScheme)
        }
    }

    /// The trafficreportctl request handlers, closed over the app's stores.
    /// Installed from the scene so they stay valid while the main window is
    /// closed.
    @MainActor
    private func makeAgentHandler(
        reopenWindow: @escaping () -> Void,
        showWindow: @escaping () -> Void
    ) -> AgentRequestHandler {
        var handler = AgentRequestHandler()
        handler.reports = { store.reports }
        handler.selectedReportID = {
            if case .report(let id) = navigation.selection { return id }
            return nil
        }
        handler.selectReport = { id in
            navigation.selection = .report(id)
            reopenWindow()
        }
        handler.showWindow = showWindow
        handler.addReport = { title, site, text in
            // A pushed report becomes the selection, but a closed window stays
            // closed: `open` is the agent's way to raise one.
            let report = try store.add(title: title, site: site, text: text)
            navigation.selection = .report(report.id)
            return report
        }
        handler.replaceReport = { id, title, site, text in
            try store.replace(id, title: title, site: site, text: text)
        }
        handler.appendToReport = { id, chunk in
            try store.append(id, chunk: chunk)
        }
        handler.finishReport = { id in
            try store.finish(id)
        }
        handler.removeReport = { id in
            if case .report(let selected) = navigation.selection, selected == id {
                navigation.selection = nil
            }
            store.remove(id)
        }
        handler.currentTheme = { settings.theme }
        handler.setTheme = { settings.theme = $0 }
        handler.currentLanguage = { settings.language }
        handler.previewDirectory = {
            store.directory.deletingLastPathComponent().appendingPathComponent("Previews", isDirectory: true)
        }
        return handler
    }
}

/// A Dock click (or `open`) on a running app arrives as
/// `applicationShouldHandleReopen`. On macOS 14/15 the default handling already
/// re-shows the closed window, so returning `true` is enough on its own. The
/// delayed fallback covers older systems whose default handling opens nothing,
/// and a single-flight flag absorbs the second event of a Dock double click.
/// The main scene is a `Window`, so the fallback cannot create a duplicate
/// window even if it fires after the system restored one.
final class AppDelegate: NSObject, NSApplicationDelegate {
    var openMainWindow: (() -> Void)?
    private var reopenPending = false

    /// SwiftUI terminates an app whose only remaining scene is a closed
    /// `Window`, so keep it resident like a `WindowGroup` app: closing the last
    /// window must leave the Dock icon active for the reopen path above.
    func applicationShouldTerminateAfterLastWindowClosed(
        _ sender: NSApplication
    ) -> Bool {
        false
    }

    func applicationShouldHandleReopen(
        _ sender: NSApplication,
        hasVisibleWindows flag: Bool
    ) -> Bool {
        guard !flag, !reopenPending else { return true }
        reopenPending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self else { return }
            self.reopenPending = false
            let restored = NSApplication.shared.windows.contains {
                $0.isVisible && $0.canBecomeMain
            }
            if !restored { self.openMainWindow?() }
        }
        return true
    }
}

