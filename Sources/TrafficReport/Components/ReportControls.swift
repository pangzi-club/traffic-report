import JSONRenderCore
import SwiftUI

/// Selection state for a control the spec did not bind to a state path. It
/// lives with the view's identity, as the catalog's own switch does, so a
/// rebuild of the render tree keeps the choice.
final class LocalSelection: ObservableObject {
    @Published var value: JSONValue?
}

/// `Segmented`: a row of mutually exclusive options. Bind `value` with
/// `$bindState` and the report switches sections on it through `visible`:
/// a range, a metric or a channel to look at.
struct ReportSegmented: View {
    let context: ComponentRenderContext<AnyView>
    @StateObject private var local = LocalSelection()

    struct Option: Identifiable {
        let label: String
        let value: JSONValue
        var id: String { value.displayString }
    }

    var body: some View {
        let options = Self.options(context.props)
        let path = context.binding("value")
        let selection = Binding<String>(
            get: {
                Self.selected(options, state: path.flatMap { context.stateValue(at: $0) }, local: local.value)
                    ?? ""
            },
            set: { chosen in
                guard let option = options.first(where: { $0.id == chosen }) else { return }
                if let path {
                    context.setState(at: path, to: option.value)
                } else {
                    local.value = option.value
                }
                Task { await context.emit("change") }
            }
        )

        HStack(spacing: 10) {
            if let label = context.props.string("label"), !label.isEmpty {
                Text(label)
                    .reportFont(size: 12)
                    .foregroundStyle(.secondary)
            }
            ReportSegmentTrack(segments: options.map(\.label), selection: selection.wrappedValue) { selection.wrappedValue = $0 }
            Spacer(minLength: 0)
        }
    }

    /// `options` as `{label, value}` entries or plain strings.
    static func options(_ props: [String: JSONValue]) -> [Option] {
        (props["options"]?.arrayValue ?? []).compactMap { item in
            if let text = item.stringValue, !text.isEmpty {
                return Option(label: text, value: item)
            }
            guard let object = item.objectValue, let label = object["label"]?.stringValue, !label.isEmpty else { return nil }
            return Option(label: label, value: object["value"] ?? .string(label))
        }
    }

    /// The chosen option's key: the bound state's value, else the local
    /// choice, else the `value` prop, else the first option.
    static func selected(_ options: [Option], state: JSONValue?, local: JSONValue?) -> String? {
        let preferred = [state, local].compactMap { $0 }.first { value in
            options.contains { $0.id == value.displayString }
        }
        return preferred?.displayString ?? options.first?.id
    }
}

/// A segmented control drawn in SwiftUI rather than `Picker`: the window and
/// an offscreen `preview` render it the same, where AppKit-backed controls
//  come out as the system's "not allowed" placeholder.
struct ReportSegmentTrack: View {
    let segments: [String]
    let selection: String
    let choose: (String) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(segments, id: \.self) { segment in
                let selected = segment == selection
                Button {
                    choose(segment)
                } label: {
                    Text(segment)
                        .reportFont(size: 11, weight: selected ? .semibold : .regular)
                        .foregroundStyle(selected ? Color.primary : Color.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(
                            selected ? ReportTheme.surface : Color.clear,
                            in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                        )
                        .shadow(color: selected ? Color.black.opacity(0.08) : .clear, radius: 1, y: 1)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .fixedSize()
    }
}

/// `Tabs`: a tab row over the element's children, one panel per tab. `value`
/// may be bound to a state path so the rest of the report can follow the
/// selected tab; it holds the tab's label.
struct ReportTabs: View {
    let context: ComponentRenderContext<AnyView>
    @StateObject private var local = LocalSelection()

    var body: some View {
        let tabs = Self.tabs(context.props)
        let path = context.binding("value")
        let index = Self.index(tabs, state: path.flatMap { context.stateValue(at: $0) }, local: local.value)

        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 4) {
                ForEach(tabs.indices, id: \.self) { position in
                    Button {
                        if let path {
                            context.setState(at: path, to: .string(tabs[position]))
                        } else {
                            local.value = .number(Double(position))
                        }
                        Task { await context.emit("change") }
                    } label: {
                        Text(tabs[position])
                            .reportFont(size: 12, weight: position == index ? .semibold : .regular)
                            .foregroundStyle(position == index ? Color.primary : Color.secondary)
                            .padding(.bottom, 6)
                            .overlay(alignment: .bottom) {
                                Capsule()
                                    .fill(position == index ? Color.accentColor : Color.clear)
                                    .frame(height: 2)
                                    .padding(.horizontal, 2)
                            }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
            if context.children.indices.contains(index) {
                context.children[index]
            }
        }
    }

    /// `tabs` as an array of strings.
    static func tabs(_ props: [String: JSONValue]) -> [String] {
        (props["tabs"]?.arrayValue ?? []).compactMap { item in
            item.stringValue ?? item.objectValue?["label"]?.stringValue
        }.filter { !$0.isEmpty }
    }

    /// The panel to show: a numeric state is a position, a string one is a
    /// tab label; the local choice is a position. Zero when nothing matches.
    static func index(_ tabs: [String], state: JSONValue?, local: JSONValue?) -> Int {
        if let state {
            if let position = state.intValue, tabs.indices.contains(position) { return position }
            if let label = state.stringValue, let position = tabs.firstIndex(of: label) { return position }
        }
        if let position = local?.intValue, tabs.indices.contains(position) { return position }
        return 0
    }
}

/// `Collapsible`: a title the reader clicks to show or hide the children.
/// `open` sets the first state; a report usually opens with the summary
/// visible and the detail folded.
struct ReportCollapsible: View {
    let context: ComponentRenderContext<AnyView>
    @StateObject private var local = LocalSelection()

    private var isExpanded: Binding<Bool> {
        Binding(
            get: { local.value?.boolValue ?? context.props.bool("open") ?? false },
            set: { local.value = .bool($0) }
        )
    }

    var body: some View {
        DisclosureGroup(isExpanded: isExpanded) {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(zip(context.childIDs, context.children)), id: \.0) { _, child in
                    child
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
            .padding(.top, 12)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(context.props.string("title") ?? "")
                    .reportFont(size: 13, weight: .semibold)
                if let description = context.props.string("description"), !description.isEmpty {
                    Text(description)
                        .reportFont(size: 11)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .reportFont(size: 13)
    }
}
