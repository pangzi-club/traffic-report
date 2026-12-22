import SwiftUI

/// What the detail pane currently shows: the selected sidebar report.
public enum SidebarSelection: Hashable, Sendable {
    case report(UUID)
}

/// Window navigation shared by the views and the agent request handler, so an
/// agent can drive the same selection the UI uses even while the main window
/// is closed.
@MainActor
public final class NavigationStore: ObservableObject {
    @Published public var selection: SidebarSelection?

    public init() {}
}

