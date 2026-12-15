#!/usr/bin/env bash
# Set up the Ubuntu-style keys on a Mac: the Karabiner-Elements rules and the US Compose
# keyboard layout (which makes Right Option a Compose key).
#
# Usage:
#   ./scripts/mac-keys.sh [install] [--dry-run]   apply the saved settings
#   ./scripts/mac-keys.sh capture                 save this Mac's current settings
#                                                 into the repo
#
# The settings live in mac/karabiner.json and mac/US-Compose.keylayout. They are
# copied, not linked, because Karabiner rewrites its own file and removing a worktree
# must not break them. Whatever was there before is saved first.
set -uo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
home_dir="${MAC_KEYS_HOME:-$HOME}"
karabiner_src="$repo/mac/karabiner.json"
karabiner_dest="$home_dir/.config/karabiner/karabiner.json"
layout_src="$repo/mac/US-Compose.keylayout"
layout_dest="$home_dir/Library/Keyboard Layouts/US-Compose.keylayout"
backup_dir="$home_dir/.local/share/dotfiles-mac-keys"

mode=install
dry_run=false
for arg in "$@"; do
  case "$arg" in
    install|capture) mode=$arg ;;
    --dry-run) dry_run=true ;;
    *) echo "Unknown option: $arg" >&2; exit 1 ;;
  esac
done

if [[ "$(uname -s)" != Darwin ]]; then
  echo "These keys are for a Mac; skipping on this system."
  exit 0
fi

failed=false
fail_step() { printf 'FAILED: %s: %s\n' "$1" "$2" >&2; failed=true; }

# Copy one file into place, saving the old one first. Does nothing when they match.
copy_in() {
  local label=$1 src=$2 dest=$3 stamp saved=""
  [[ -f $src ]] || { fail_step "$label" "$src is missing"; return; }
  if [[ -f $dest ]] && cmp -s "$src" "$dest"; then
    echo "$label is up to date."
    return
  fi
  if $dry_run; then
    echo "  would copy ${src#"$repo"/} to $dest"
    return
  fi
  if [[ -f $dest ]]; then
    stamp="$(date +%Y%m%d%H%M%S)"
    mkdir -p "$backup_dir"
    cp "$dest" "$backup_dir/$(basename "$dest").before-$stamp" ||
      { fail_step "$label" "could not save the existing file first"; return; }
    saved=" The old file is saved in $backup_dir"
  fi
  if ! mkdir -p "$(dirname "$dest")" || ! cp "$src" "$dest"; then
    fail_step "$label" "could not copy the file into place"
    return
  fi
  echo "$label installed.$saved"
}

if [[ $mode == capture ]]; then
  mkdir -p "$repo/mac"
  # Karabiner stores many settings of its own. Keep only the rules and the profile name.
  if [[ -r $karabiner_dest ]] && command -v jq >/dev/null 2>&1; then
    jq '{profiles: [.profiles[] | select(.selected) | {name, selected, complex_modifications, virtual_hid_keyboard}]}' \
      "$karabiner_dest" > "$karabiner_src.tmp" && mv "$karabiner_src.tmp" "$karabiner_src"
    echo "saved the Karabiner rules to mac/karabiner.json"
  else
    echo "no readable Karabiner file (or jq is missing), so mac/karabiner.json was not changed"
  fi
  exit 0
fi

echo "==> Mac keys (Karabiner rules and the US Compose layout)"
if [[ ! -d "/Applications/Karabiner-Elements.app" ]]; then
  echo "Karabiner-Elements is not installed. Run: brew install --cask karabiner-elements" >&2
fi
copy_in "Karabiner rules" "$karabiner_src" "$karabiner_dest"
copy_in "US Compose keyboard layout" "$layout_src" "$layout_dest"
# Window management belongs to the Cmd (Super) key, as on GNOME, so Ctrl+Up and Ctrl+Down
# are free for apps (Teams uses Ctrl+Up to edit your last message). Cmd+Up is Mission
# Control, Cmd+Down is App Exposé and Cmd+Page Up and Page Down switch Spaces.
set_hotkey() {
  local id=$1 keycode=$2
  # 9437184 = Cmd + the Fn flag macOS adds to arrow and page keys
  defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add "$id" \
    "<dict><key>enabled</key><true/><key>value</key><dict><key>parameters</key><array><integer>65535</integer><integer>$keycode</integer><integer>9437184</integer></array><key>type</key><string>standard</string></dict></dict>"
}
if $dry_run; then
  echo "  would move Mission Control, App Exposé and Spaces shortcuts from Ctrl to Cmd"
else
  set_hotkey 32 126  # Mission Control: Cmd+Up
  set_hotkey 33 125  # App Exposé: Cmd+Down
  set_hotkey 79 116  # Move left a Space: Cmd+Page Up
  set_hotkey 81 121  # Move right a Space: Cmd+Page Down
  /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u 2>/dev/null || true
  echo "Window management shortcuts moved to the Cmd key."
fi
# The mouse wheel scrolls the way it does on Ubuntu (natural scrolling off). macOS shares
# this one setting with the trackpad.
if $dry_run; then
  echo "  would turn natural scrolling off"
else
  defaults write -g com.apple.swipescrolldirection -bool false
  echo "Natural scrolling is off."
fi
echo "Then add it once: System Settings > Keyboard > Input Sources > Edit > + > Others > US Compose."
if $failed; then
  echo "Some key settings failed. Fix the messages above and run: make keys" >&2
  exit 1
fi
$dry_run && echo "(dry run: nothing was changed)"
exit 0
