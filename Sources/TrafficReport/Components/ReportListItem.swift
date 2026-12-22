import JSONRenderCore
import SwiftUI

/// `ListItem`: an icon, a title with an optional `badge` beside it, a
/// subtitle, the trailing value and any accessory children. The badge is
/// `{ "text", "variant" }` or plain text, so a row can say "new" or
/// "internal traffic" without spending its subtitle on it.
struct ReportListItem: View {
    let context: ComponentRenderContext<AnyView>

    private var props: [String: JSONValue] { context.props }

    var body: some View {
        // Accessories keep their full size and stay on the row; the title
        // and subtitle truncate when space is short.
        HStack(spacing: 12) {
            leading
                .layoutPriority(-1)
            Spacer(minLength: 8)
            trailingText
            HStack(spacing: 8) {
                accessories
            }
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }

    private var leading: some View {
        HStack(spacing: 12) {
            if let icon = props.string("icon"), !icon.isEmpty {
                ReportSymbolTile(symbol: icon, tint: ReportTheme.tint(props.string("tint")))
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(props.string("title") ?? "")
                        .reportFont(size: 13)
                        .lineLimit(1)
                    if let badge = Self.badge(props) {
                        ReportBadge(text: badge.text, variant: badge.variant)
                    }
                }
                if let subtitle = props.string("subtitle"), !subtitle.isEmpty {
                    Text(subtitle)
                        .reportFont(size: 11)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
        }
    }

    @ViewBuilder
    private var trailingText: some View {
        if let trailing = props.string("trailing"), !trailing.isEmpty {
            Text(trailing)
                .reportFont(size: 13)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .fixedSize()
        }
    }

    private var accessories: some View {
        ForEach(Array(zip(context.childIDs, context.children)), id: \.0) { _, child in
            child
                .fixedSize()
        }
    }

    /// The `badge` prop as text and variant, from an object or a string.
    static func badge(_ props: [String: JSONValue]) -> (text: String, variant: String)? {
        guard let value = props["badge"] else { return nil }
        if let text = value.stringValue, !text.isEmpty {
            return (text, "default")
        }
        guard let object = value.objectValue, let text = object["text"]?.stringValue, !text.isEmpty else {
            return nil
        }
        return (text, object["variant"]?.stringValue ?? "default")
    }
}

/// A small status label, as the catalog's `Badge`.
struct ReportBadge: View {
    let text: String
    let variant: String

    var body: some View {
        let color = Self.color(for: variant)
        Text(text)
            .reportFont(size: 10, weight: .semibold)
            .lineLimit(1)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .foregroundStyle(variant == "secondary" || variant == "outline" ? Color.secondary : color)
            .background {
                if variant == "outline" {
                    Capsule().strokeBorder(ReportTheme.hairline, lineWidth: 1)
                } else {
                    Capsule().fill(color.opacity(variant == "secondary" ? 0.12 : 0.15))
                }
            }
            .fixedSize()
    }

    private static func color(for variant: String) -> Color {
        switch variant {
        case "success": return .green
        case "warning": return .orange
        case "destructive": return .red
        case "secondary", "outline": return .gray
        default: return .accentColor
        }
    }
}

/// An SF Symbol on a tinted rounded square, like the icons in System Settings.
struct ReportSymbolTile: View {
    let symbol: String
    let tint: Color
    var size: CGFloat = 26

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.52, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                    .fill(tint.gradient)
            )
    }
}
