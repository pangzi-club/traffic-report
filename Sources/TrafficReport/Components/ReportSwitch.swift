import JSONRenderCore
import SwiftUI

/// `Switch`: a label row with a toggle. Drawn in SwiftUI rather than
/// `Toggle`, which AppKit backs: that control comes out as the system's
/// "not allowed" placeholder in an offscreen `preview`, and on some macOS
/// releases it shows a literal `checked: true` as off. Props as upstream:
/// `label`, `description`, and `checked`, bound with `$bindState` to last.
struct ReportSwitch: View {
    let context: ComponentRenderContext<AnyView>
    @StateObject private var local = LocalSelection()

    var body: some View {
        let path = context.binding("checked")
        let isOn = Binding<Bool>(
            get: {
                if let path { return context.stateValue(at: path)?.boolValue ?? false }
                return local.value?.boolValue ?? context.props.bool("checked") ?? false
            },
            set: { value in
                if let path {
                    context.setState(at: path, to: .bool(value))
                } else {
                    local.value = .bool(value)
                }
                Task { await context.emit("change") }
            }
        )

        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(context.props.string("label") ?? "")
                    .reportFont(size: 13)
                if let description = context.props.string("description"), !description.isEmpty {
                    Text(description)
                        .reportFont(size: 11)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            ReportToggle(isOn: isOn)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture { isOn.wrappedValue.toggle() }
    }
}

/// A macOS-style switch: a capsule track and a knob that slides to the side
/// of the state.
struct ReportToggle: View {
    @Binding var isOn: Bool

    var body: some View {
        ZStack(alignment: isOn ? .trailing : .leading) {
            Capsule()
                .fill(isOn ? Color.accentColor : Color.primary.opacity(0.16))
            Circle()
                .fill(ReportTheme.surface)
                .shadow(color: .black.opacity(0.15), radius: 1, y: 1)
                .padding(2)
        }
        .frame(width: 38, height: 22)
        .animation(.easeInOut(duration: 0.18), value: isOn)
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }
}
