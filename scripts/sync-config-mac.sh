#!/usr/bin/env bash
# Copy the latest macOS app configurations into keymaps/, then commit and push
# if anything changed. Apps that are not installed are skipped with a warning.
#
# Usually called through ./sync-config at the repo root.

set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

app_support="$HOME/Library/Application Support"
copied=0
skipped=0

# Never commit to master: syncs go on a sync-config-YYYY-MM-DD branch.
# If today's branch already exists, switch to it before copying so the copies
# land on top of it (switching after copying would conflict).
today="$(date +%Y-%m-%d)"
branch="sync-config-$today"
if [[ "$(git rev-parse --abbrev-ref HEAD)" != "$branch" ]] \
    && git show-ref --verify --quiet "refs/heads/$branch"; then
    git switch "$branch"
fi

copy_if_exists() {
    local src="$1" dest="$2"
    if [[ -f "$src" ]]; then
        mkdir -p "$(dirname "$dest")"
        cp "$src" "$dest"
        echo "  copied  $dest"
        copied=$((copied + 1))
    else
        echo "  skipped $dest (not found: $src)" >&2
        skipped=$((skipped + 1))
    fi
}

echo "Syncing macOS configs into $repo_root/keymaps"

echo "Cursor"
copy_if_exists "$app_support/Cursor/User/keybindings.json" "keymaps/cursor/keybindings_mac.json"
copy_if_exists "$app_support/Cursor/User/settings.json"    "keymaps/cursor/setting-vscode-mac.json"
# Export to a temp file first so a failed export never wipes the committed list.
ext_tmp="$(mktemp)"
if bash "keymaps/cursor/export-extensions.sh" "$ext_tmp" >/dev/null 2>&1 && [[ -s "$ext_tmp" ]]; then
    mv "$ext_tmp" "keymaps/cursor/extensions.txt"
    echo "  copied  keymaps/cursor/extensions.txt"
    copied=$((copied + 1))
else
    rm -f "$ext_tmp"
    echo "  skipped keymaps/cursor/extensions.txt (Cursor CLI export failed or returned nothing)" >&2
    skipped=$((skipped + 1))
fi

echo "Visual Studio Code"
copy_if_exists "$app_support/Code/User/keybindings.json" "keymaps/visual-studio-code/keybindings-mac.json"

echo "Sublime Text 4"
copy_if_exists "$app_support/Sublime Text/Packages/User/Default (OSX).sublime-keymap" "keymaps/sublime-4/keymap-mac.json"

echo "Karabiner-Elements"
copy_if_exists "$HOME/.config/karabiner/karabiner.json" "keymaps/karabiner/karabiner.json"

echo "Done: $copied copied, $skipped skipped."

# Commit and push if keymaps/ changed.
if [[ -z "$(git status --porcelain -- keymaps)" ]]; then
    echo "No config changes."
    exit 0
fi

git status --short -- keymaps

# Create today's branch from the current branch (local changes carry over).
if [[ "$(git rev-parse --abbrev-ref HEAD)" != "$branch" ]]; then
    git switch -c "$branch"
fi

git add -- keymaps
git commit -m "Sync configs from mac $today"
git push -u origin "$branch"
echo "Pushed config changes to $branch."
