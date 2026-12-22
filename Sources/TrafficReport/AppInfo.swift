/// Canonical app identity — the single source of truth for name, bundle ID,
/// versions, build number, CLI command and skill name. `Scripts/make-app.sh`
/// parses the identity constants to generate the app bundle's Info.plist, and
/// `Scripts/rename.sh` rewrites all of them, so they must stay simple
/// single-line string literals.
enum AppInfo {
    /// Display name shown in Finder, Dock and the menu bar.
    static let displayName = "TrafficReport"

    /// Reverse-DNS bundle identifier; doubles as the preferences domain.
    static let bundleID = "org.bhwang.TrafficReport"

    /// Marketing version, written to CFBundleShortVersionString.
    static let version = "0.1"

    /// Build number, written to CFBundleVersion; bump it for every App Store upload.
    static let build = "1"

    /// Short CLI command the app's binary answers as (linked into ~/.local/bin).
    static let commandName = "trafficreportctl"

    /// Bundled skill folder name and the ~/.agents/skills link name.
    static let skillName = "traffic-report"
}
