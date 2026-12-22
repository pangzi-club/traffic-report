import AppKit
import MSP
import SwiftUI

/// Settings window content, laid out like a preferences window: categories
/// in a left rail, the selected category's cards on the right. A separate
/// fixed-size window opened with ⌘, from the App menu.
public struct SettingsView: View {
    @EnvironmentObject private var settings: SettingsStore

    @State private var category: SettingsCategory = .general
    @State private var skillState: AgentSkillLink.State = .notInstalled
    @State private var skillRunning: SkillRowAction?
    @State private var skillSuccess: String?
    @State private var skillError: String?
    @State private var usageExampleCopied = false

    public init() {}

    public var body: some View {
        HStack(spacing: 0) {
            categoryList
            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(width: 1)
            detailPane
        }
        .frame(width: 760, height: 480)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: Category rail

    private var categoryList: some View {
        VStack(alignment: .leading, spacing: 2) {
            l10n("Settings")
                .font(.system(size: 14, weight: .semibold))
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 10)

            ForEach(SettingsCategory.allCases) { item in
                CategoryRow(category: item, isSelected: item == category) {
                    category = item
                }
                .padding(.horizontal, 10)
            }

            Spacer(minLength: 0)
        }
        .frame(width: 180)
        .background(Color(nsColor: .controlBackgroundColor))
    }

    // MARK: Detail pane

    private var detailPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                l10n(category.titleKey)
                    .font(.system(size: 18, weight: .semibold))
                    .padding(.bottom, 6)
                categoryContent
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    @ViewBuilder
    private var categoryContent: some View {
        switch category {
        case .general:
            themeCard
            languageCard
            if needsRelaunch {
                relaunchNotice
            }
        case .agent:
            skillCard
        }
    }

    private func settingCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardShape)
    }

    private var cardShape: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(Color.primary.opacity(0.03))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )
    }

    // MARK: General

    private var themeCard: some View {
        settingCard {
            HStack(spacing: 12) {
                Image(systemName: "circle.lefthalf.filled")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.secondary)
                l10n("Theme")
                    .font(.system(size: 13, weight: .medium))
                Spacer(minLength: 16)
                Picker(selection: $settings.theme) {
                    ForEach(ThemePreference.allCases, id: \.self) { theme in
                        l10n(theme.labelKey).tag(theme)
                    }
                } label: {
                    l10n("Theme")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 240)
            }
        }
    }

    private var languageCard: some View {
        settingCard {
            HStack(spacing: 12) {
                Image(systemName: "globe")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.secondary)
                l10n("Language")
                    .font(.system(size: 13, weight: .medium))
                Spacer(minLength: 16)
                Picker(selection: $settings.language) {
                    ForEach(LanguagePreference.allCases, id: \.self) { language in
                        l10n(language.labelKey).tag(language)
                    }
                } label: {
                    l10n("Language")
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(width: 200)
            }
        }
    }

    private var relaunchNotice: some View {
        HStack(spacing: 6) {
            Image(systemName: "info.circle")
            l10n("Restart to apply the new language")
        }
        .font(.system(size: 11))
        .foregroundColor(.secondary)
        .padding(.horizontal, 4)
    }

    /// L10n bakes the UI language at launch, so a change only applies on
    /// relaunch — point that out while the stored choice would still resolve
    /// to a different language than the one running now.
    private var needsRelaunch: Bool {
        let chosen = settings.language == .system ? L10n.systemLanguage : settings.language
        return chosen != L10n.launchLanguage
    }

    // MARK: Agent

    private var skillCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: "terminal")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    l10n("TrafficReport Skill")
                        .font(.system(size: 13, weight: .medium))
                    l10n("Lets coding agents operate this app through trafficreportctl. Installing links ~/.agents/skills/traffic-report to the copy inside the app, so upgrading the app upgrades the skill")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if let status = skillState.rowStatus {
                skillStatusRow(status)
                skillUsageExample
            } else {
                l10n("The skill can only be installed from the .app, not from a bare binary")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }

            skillResultViews
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardShape)
        .onAppear { skillState = AgentSkillLink.state(for: .app, in: .module) }
    }

    private func skillStatusRow(_ status: SkillStatus) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(status.dotColor)
                .frame(width: 6, height: 6)
            l10n(status.labelKey)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(status.color)
                .fixedSize()
            Text(verbatim: AgentSkillLink.linkURL(for: .app).path)
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 12)
            if status != .notInstalled {
                Button {
                    removeSkill()
                } label: {
                    l10n(skillRunning == .remove ? "Removing…" : "Remove")
                }
                .controlSize(.small)
                .disabled(skillRunning != nil)
            }
            if status == .notInstalled || status == .needsUpdate {
                if status == .needsUpdate {
                    installSkillButton(status)
                        .help(l10nString("Reinstall replaces whatever sits at the link path"))
                } else {
                    installSkillButton(status)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
    }

    private func installSkillButton(_ status: SkillStatus) -> some View {
        Button {
            installSkill()
        } label: {
            l10n(skillRunning == .install ? "Installing…" : status == .needsUpdate ? "Reinstall" : "Install")
        }
        .controlSize(.small)
        .disabled(skillRunning != nil)
    }

    private static let usageExampleKey = "/traffic-report analyze last week's traffic for example.com and push a report"

    private var skillUsageExample: some View {
        VStack(alignment: .leading, spacing: 6) {
            l10n("In your coding agent, type:")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
            HStack(spacing: 8) {
                Text(l10nString(Self.usageExampleKey))
                    .font(.system(size: 11, design: .monospaced))
                    .textSelection(.enabled)
                Spacer(minLength: 8)
                Button(action: copyUsageExample) {
                    Image(systemName: usageExampleCopied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help(l10nString("Copy"))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(0.04))
            )
            l10n("In Codex, write $traffic-report instead; mentioning TrafficReport also works. trafficreportctl skill prints the full guide.")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var skillResultViews: some View {
        if let skillSuccess {
            HStack(spacing: 4) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.green)
                Text(skillSuccess)
            }
            .font(.system(size: 11))
            .foregroundColor(.secondary)
        }
        if let skillError {
            Text(skillError)
                .font(.system(size: 11))
                .foregroundColor(.red)
        }
    }

    // MARK: Actions

    private func copyUsageExample() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(l10nString(Self.usageExampleKey), forType: .string)
        usageExampleCopied = true
        Task {
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            usageExampleCopied = false
        }
    }

    private func installSkill() {
        updateSkill(.install) { try AgentSkillLink.install(for: .app, in: .module) }
    }

    private func removeSkill() {
        updateSkill(.remove) { try AgentSkillLink.remove(for: .app) }
    }

    /// Links or unlinks the bundled skill on the user's click, then re-reads
    /// the row. The file system work runs off the main actor.
    private func updateSkill(_ action: SkillRowAction, operation: @escaping () throws -> Void) {
        skillRunning = action
        skillError = nil
        skillSuccess = nil
        Task {
            do {
                try await Task.detached(priority: .userInitiated) { try operation() }.value
                let message = String(
                    format: l10nString(action == .install ? "Skill installed to %@" : "Skill removed: %@"),
                    AgentSkillLink.linkURL(for: .app).path
                )
                skillSuccess = message
                Task {
                    try? await Task.sleep(nanoseconds: 5_000_000_000)
                    if skillSuccess == message {
                        skillSuccess = nil
                    }
                }
            } catch {
                skillError = String(
                    format: l10nString(action == .install ? "Couldn't install the skill: %@" : "Couldn't remove the skill: %@"),
                    error.localizedDescription
                )
            }
            skillRunning = nil
            skillState = AgentSkillLink.state(for: .app, in: .module)
        }
    }
}

/// The settings rail's sections.
enum SettingsCategory: CaseIterable, Identifiable {
    case general
    case agent

    var id: Self { self }

    var titleKey: String {
        switch self {
        case .general: return "General"
        case .agent: return "Agent"
        }
    }

    var symbolName: String {
        switch self {
        case .general: return "gearshape"
        case .agent: return "sparkles"
        }
    }
}

/// Which of a skill row's buttons is busy.
private enum SkillRowAction {
    case install
    case remove
}

/// The visual state of the skill row; `unavailable` has no row.
enum SkillStatus: Equatable {
    case notInstalled
    case installed
    case needsUpdate

    var labelKey: String {
        switch self {
        case .notInstalled: return "Not Installed"
        case .installed: return "Installed"
        case .needsUpdate: return "Needs Update"
        }
    }

    var color: Color {
        switch self {
        case .notInstalled: return .secondary
        case .installed: return .green
        case .needsUpdate: return .orange
        }
    }

    var dotColor: Color {
        switch self {
        case .notInstalled: return .secondary.opacity(0.45)
        case .installed: return .green
        case .needsUpdate: return .orange
        }
    }
}

private extension AgentSkillLink.State {
    var rowStatus: SkillStatus? {
        switch self {
        case .notInstalled: return .notInstalled
        case .installed: return .installed
        case .needsUpdate: return .needsUpdate
        case .unavailable: return nil
        }
    }
}

/// One category entry in the settings rail: icon + label on a rounded fill,
/// gray when selected — quieter than the accent fill the main sidebar uses.
private struct CategoryRow: View {
    let category: SettingsCategory
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: category.symbolName)
                .font(.system(size: 12))
                .foregroundColor(.secondary)
                .frame(width: 16)
            l10n(category.titleKey)
                .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                .foregroundColor(.primary)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(height: 32)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(
                    isSelected
                        ? Color.primary.opacity(0.08)
                        : isHovered ? Color.primary.opacity(0.05) : Color.clear
                )
        )
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture(perform: action)
    }
}

#Preview {
    SettingsView()
        .environmentObject(SettingsStore())
        .frame(width: 760, height: 480)
}
