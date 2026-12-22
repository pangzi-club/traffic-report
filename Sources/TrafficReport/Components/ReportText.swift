import JSONRenderCore
import SwiftUI

/// `Text`: the catalog's variants at report sizes. Chinese prose needs a
/// little more leading than the platform default, and `lead` is the summary
/// the report opens with, so it is primary rather than secondary.
struct ReportText: View {
    let props: [String: JSONValue]

    var body: some View {
        let text = props.string("text") ?? ""
        Group {
            if props.bool("markdown") == true {
                ReportMarkdownView(blocks: ReportMarkdown.blocks(from: text), size: Self.size(props), color: Self.color(props))
            } else {
                switch props.string("variant") {
                case "lead":
                    Text(text).reportFont(size: 14).lineSpacing(4)
                case "caption":
                    Text(text).reportFont(size: 11).lineSpacing(2).foregroundStyle(.secondary)
                case "muted":
                    Text(text).reportFont(size: 12).lineSpacing(2).foregroundStyle(.secondary)
                case "code":
                    Text(text)
                        .reportFont(size: 12, design: .monospaced)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(ReportTheme.well, in: RoundedRectangle(cornerRadius: 5))
                default:
                    Text(text).reportFont(size: 13).lineSpacing(3)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private static func size(_ props: [String: JSONValue]) -> CGFloat {
        switch props.string("variant") {
        case "lead": return 14
        case "caption": return 11
        case "muted": return 12
        default: return 13
        }
    }

    private static func color(_ props: [String: JSONValue]) -> Color {
        switch props.string("variant") {
        case "caption", "muted": return .secondary
        default: return .primary
        }
    }
}

/// `Alert`: a callout with a title, a message with room to breathe, and the
/// type's color. A report leans on alerts for its findings, so the text is a
/// size up from the catalog's.
struct ReportAlert: View {
    let props: [String: JSONValue]

    var body: some View {
        let type = props.string("type") ?? "info"
        let color = Self.color(for: type)

        HStack(alignment: .top, spacing: 10) {
            Image(systemName: Self.symbol(for: type))
                .reportFont(size: 15, weight: .semibold)
                .foregroundStyle(color)
                .frame(width: 18)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                Text(props.string("title") ?? "")
                    .reportFont(size: 12, weight: .semibold)
                if let message = props.string("message"), !message.isEmpty {
                    Text(message)
                        .reportFont(size: 12)
                        .lineSpacing(3)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(color.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(color.opacity(0.2), lineWidth: 1)
        )
    }

    private static func color(for type: String) -> Color {
        switch type {
        case "success": return .green
        case "warning": return .orange
        case "error": return .red
        default: return .blue
        }
    }

    private static func symbol(for type: String) -> String {
        switch type {
        case "success": return "checkmark.circle.fill"
        case "warning": return "exclamationmark.triangle.fill"
        case "error": return "xmark.octagon.fill"
        default: return "info.circle.fill"
        }
    }
}
