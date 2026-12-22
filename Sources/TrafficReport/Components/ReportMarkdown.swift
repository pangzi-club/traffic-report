import SwiftUI

/// The markdown `Text` understands with `markdown: true`: paragraphs split
/// on blank lines, bullets written `- `, `* ` or `1. `, and inline bold,
/// italic, code and links. Nothing nests.
enum ReportMarkdown {
    enum Block: Equatable {
        case paragraph(AttributedString)
        case item(marker: String, text: AttributedString)
    }

    static func blocks(from text: String) -> [Block] {
        var blocks: [Block] = []
        var paragraph: [String] = []
        func flush() {
            guard !paragraph.isEmpty else { return }
            blocks.append(.paragraph(inline(paragraph.joined(separator: " "))))
            paragraph = []
        }
        for line in text.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                flush()
            } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                flush()
                blocks.append(.item(marker: "•", text: inline(String(trimmed.dropFirst(2)))))
            } else if let marker = orderedMarker(trimmed) {
                flush()
                blocks.append(.item(marker: marker, text: inline(String(trimmed.dropFirst(marker.count + 1)))))
            } else {
                paragraph.append(trimmed)
            }
        }
        flush()
        return blocks
    }

    /// `1.` or `2)` at the start of a line, before its space.
    private static func orderedMarker(_ line: String) -> String? {
        let digits = line.prefix { $0.isNumber }
        guard !digits.isEmpty, digits.count <= 3 else { return nil }
        let rest = line.dropFirst(digits.count)
        guard rest.hasPrefix(". ") || rest.hasPrefix(") ") else { return nil }
        return digits + String(rest.prefix(1))
    }

    /// Inline styles only: a stray `#` or `>` stays visible as typed.
    static func inline(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }
}

/// Markdown blocks at one of the text sizes, with a hanging indent on lists.
struct ReportMarkdownView: View {
    let blocks: [ReportMarkdown.Block]
    let size: CGFloat
    var color: Color = .primary

    var body: some View {
        VStack(alignment: .leading, spacing: size >= 13 ? 6 : 4) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                switch block {
                case .paragraph(let text):
                    Text(text)
                        .lineSpacing(3)
                case .item(let marker, let text):
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(marker)
                            .foregroundStyle(.secondary)
                        Text(text)
                            .lineSpacing(3)
                    }
                }
            }
        }
        .reportFont(size: size)
        .foregroundStyle(color)
        .fixedSize(horizontal: false, vertical: true)
    }
}
