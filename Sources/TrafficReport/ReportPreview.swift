import AppKit
import JSONRenderSwiftUI
import SwiftUI

/// Renders a report to a PNG offscreen, for `trafficreportctl preview`: an
/// agent cannot see the window, so it looks at a picture of the report
/// instead of guessing at the layout.
@MainActor
public enum ReportPreview {
    public enum Failure: Error {
        case render
        case encode
    }

    /// The page as the window lays it out: the same content column and
    /// padding as `ReportDetailView`, at `width` points, full height.
    @ViewBuilder
    static func page(for report: Report, width: CGFloat, dark: Bool?) -> some View {
        let content = JSONRenderView(spec: ReportDocument.spec(for: report), registry: ReportComponents.previewRegistry)
            .padding(.horizontal, 28)
            .padding(.top, 14)
            .padding(.bottom, 24)
            .frame(width: width, alignment: .top)
            .background(Color(nsColor: .windowBackgroundColor))
        if let dark {
            content.environment(\.colorScheme, dark ? .dark : .light)
        } else {
            content
        }
    }

    /// The report as PNG data at twice the points, so the picture is crisp
    /// when the agent's viewer zooms in.
    public static func png(for report: Report, width: CGFloat = 860, dark: Bool? = nil) throws -> Data {
        let renderer = ImageRenderer(content: page(for: report, width: width, dark: dark))
        renderer.proposedSize = ProposedViewSize(width: width, height: nil)
        renderer.scale = 2
        guard let image = renderer.cgImage else { throw Failure.render }
        guard let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw Failure.encode
        }
        return data
    }
}
