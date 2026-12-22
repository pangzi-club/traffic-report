#!/bin/bash
# Renames the app template in one shot: package/target names in Package.swift,
# the Sources/ and Tests/ directories, the @main entry file, the identity in
# AppInfo.swift, and every mention in the READMEs, AGENTS.md, docs/ and the
# VS Code launch configuration.
# Finishes by reporting any file that still contains the old name.
#
# Usage:
#   ./Scripts/rename.sh <NewName> [com.example.newid]
#
# <NewName> must be a valid Swift identifier (it becomes the package name,
# library target name, directory name and struct prefix). The executable
# target becomes <NewName>App. The bundle ID defaults to
# com.example.<NewName>. The display name can be changed afterwards directly
# in AppInfo.swift (it may contain spaces).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

die() { echo "error: $*" >&2; exit 1; }

[[ $# -ge 1 ]] || die "usage: ./Scripts/rename.sh <NewName> [com.example.newid]"
NEW="$1"
BUNDLE_ID="${2:-}"

# --- Current name: the library target directory under Sources/ -----------------
# The library target is the one whose name does NOT end in "App".
SOURCE_DIRS=(Sources/*/)
[[ ${#SOURCE_DIRS[@]} -ge 2 ]] || die "expected at least two directories under Sources/"
OLD=""
for dir in "${SOURCE_DIRS[@]}"; do
    name="$(basename "$dir")"
    if [[ "$name" != *App ]]; then
        OLD="$name"
        break
    fi
done
[[ -n "$OLD" ]] || die "could not find library target directory under Sources/"
[[ "$OLD" != "$NEW" ]] || die "already named $OLD"

[[ "$NEW" =~ ^[A-Za-z][A-Za-z0-9_]*$ ]] || die "$NEW is not a valid Swift identifier"
if [[ -z "$BUNDLE_ID" ]]; then
    BUNDLE_ID="com.example.$NEW"
    echo "note: no bundle ID given, defaulting to $BUNDLE_ID (edit AppInfo.swift to change)"
fi

echo "==> Renaming $OLD -> $NEW (bundle ID: $BUNDLE_ID)"

# --- CLI and skill names: read from AppInfo.swift, derived for the new app ---
read_appinfo_constant() {
    sed -nE "s/^[[:space:]]*static let $1[[:space:]]*=[[:space:]]*\"([^\"]+)\".*/\1/p" \
        "Sources/$OLD/AppInfo.swift"
}
OLD_CLI="$(read_appinfo_constant commandName)"
OLD_SKILL="$(read_appinfo_constant skillName)"
[[ -n "$OLD_CLI" ]] || die "commandName not found in Sources/$OLD/AppInfo.swift"
[[ -n "$OLD_SKILL" ]] || die "skillName not found in Sources/$OLD/AppInfo.swift"
NEW_LOWER="$(printf '%s' "$NEW" | tr '[:upper:]' '[:lower:]')"
NEW_SKILL="$(printf '%s' "$NEW" | sed -E 's/([a-z0-9])([A-Z])/\1-\2/g; s/_/-/g' | tr '[:upper:]' '[:lower:]')"
NEW_CLI="${NEW_LOWER}ctl"

# --- Move directories and the @main entry file ----------------------------------
# Library target directory
git mv "Sources/$OLD" "Sources/$NEW"
# Executable target directory
if [[ -d "Sources/${OLD}App" ]]; then
    git mv "Sources/${OLD}App" "Sources/${NEW}App"
fi
if [[ -d "Tests/${OLD}Tests" ]]; then
    git mv "Tests/${OLD}Tests" "Tests/${NEW}Tests"
fi
if [[ -f "Sources/${NEW}App/${OLD}App.swift" ]]; then
    git mv "Sources/${NEW}App/${OLD}App.swift" "Sources/${NEW}App/${NEW}App.swift"
fi
if [[ -d "Sources/$NEW/AgentSkill/$OLD_SKILL" && "$OLD_SKILL" != "$NEW_SKILL" ]]; then
    git mv "Sources/$NEW/AgentSkill/$OLD_SKILL" "Sources/$NEW/AgentSkill/$NEW_SKILL"
fi

# --- Replace every occurrence in docs and sources ------------------------------
# Placeholders keep a replacement (for example NEW containing OLD) from being
# rewritten a second time by a later expression.
replace_identity() {
    sed -i '' \
        -e "s/$OLD_CLI/@@RENAME_CLI@@/g" \
        -e "s/$OLD_SKILL/@@RENAME_SKILL@@/g" \
        -e "s/$OLD/@@RENAME_APP@@/g" \
        -e "s/@@RENAME_CLI@@/$NEW_CLI/g" \
        -e "s/@@RENAME_SKILL@@/$NEW_SKILL/g" \
        -e "s/@@RENAME_APP@@/$NEW/g" "$@"
}
export OLD_CLI OLD_SKILL OLD NEW_CLI NEW_SKILL NEW
export -f replace_identity

for f in Package.swift README.md README.ZH.md AGENTS.md .vscode/launch.json; do
    [[ -f "$f" ]] && replace_identity "$f"
done
if [[ -d docs ]]; then
    find docs -type f -name '*.md' -exec bash -c 'replace_identity "$@"' _ {} +
fi
ROOTS=(Sources)
[[ -d Tests ]] && ROOTS+=(Tests)
find "${ROOTS[@]}" -type f \
    \( -name '*.swift' -o -name '*.strings' -o -name '*.md' -o -name '*.yaml' -o -name '*.yml' \) \
    -exec bash -c 'replace_identity "$@"' _ {} +

# --- Identity constants are rewritten explicitly ------------------------------
sed -i '' -E "s/^([[:space:]]*static let bundleID[[:space:]]*=[[:space:]]*)\"[^\"]+\".*/\1\"$BUNDLE_ID\"/" \
    "Sources/$NEW/AppInfo.swift"
sed -i '' -E "s/^([[:space:]]*static let commandName[[:space:]]*=[[:space:]]*)\"[^\"]+\".*/\1\"$NEW_CLI\"/" \
    "Sources/$NEW/AppInfo.swift"
sed -i '' -E "s/^([[:space:]]*static let skillName[[:space:]]*=[[:space:]]*)\"[^\"]+\".*/\1\"$NEW_SKILL\"/" \
    "Sources/$NEW/AppInfo.swift"

# --- Stale build caches reference the old target name --------------------------
rm -rf .build build

# --- Verify no stale identity remains ------------------------------------------
# Files added after the template was written (IDE configs, extra docs, scripts)
# are not covered by the rewrites above; surface them instead of silently
# leaving the old name behind.
GREP_PATTERNS=(-e "$OLD")
[[ "$OLD_CLI" != "$NEW_CLI" ]] && GREP_PATTERNS+=(-e "$OLD_CLI")
[[ "$OLD_SKILL" != "$NEW_SKILL" ]] && GREP_PATTERNS+=(-e "$OLD_SKILL")
LEFTOVERS="$(find . \( -name .git -o -name .build -o -name build -o -name .swiftpm \) -prune \
    -o -type f -exec grep -Il "${GREP_PATTERNS[@]}" {} + || true)"
if [[ -n "$LEFTOVERS" ]]; then
    echo "warning: old names ($OLD / $OLD_CLI / $OLD_SKILL) still appear in files not covered by this script:" >&2
    while IFS= read -r file; do
        echo "  $file" >&2
    done <<< "$LEFTOVERS"
fi

echo "==> Done. Next:"
echo "    make dev      # debug run"
echo "    make app      # assemble ${NEW}-<arch>.app"
echo "    CLI command:  $NEW_CLI   (edit commandName in AppInfo.swift to change)"
echo "    Skill name:   $NEW_SKILL (edit skillName in AppInfo.swift to change)"
echo "    swift test"
echo "Note: the UserDefaults domain follows the bundle ID, so previously saved"
echo "state (folders, theme, window frame) will not carry over."
