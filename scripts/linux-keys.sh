#!/usr/bin/env bash
# Set up the custom keys on an Ubuntu GNOME desktop: the GNOME shortcuts (Compose,
# Calculator, dictation, Settings, Ask Kip and the media keys) and the keyd remap.
#
# Usage:
#   ./scripts/linux-keys.sh [install] [--dry-run]   apply the saved settings
#   ./scripts/linux-keys.sh capture                 save this desktop's current
#                                                   settings into the repo
#
# The settings live in linux/gnome-keys.dconf and linux/keyd.conf. Your home
# folder is written as __HOME__ in the saved file and filled in when applied.
# These files are copied, not linked, so removing a worktree cannot break them.
set -uo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
gnome_file="$repo/linux/gnome-keys.dconf"
keyd_file="$repo/linux/keyd.conf"
system_root="${LINUX_KEYS_SYSTEM_ROOT:-}"
keyd_dest="${system_root%/}/etc/keyd/default.conf"
# Each of these is saved and restored as a whole, so the repo is the source of truth.
gnome_paths=(/org/gnome/settings-daemon/plugins/media-keys/ /org/gnome/desktop/input-sources/)

mode=install
dry_run=false
for arg in "$@"; do
  case "$arg" in
    install|capture) mode=$arg ;;
    --dry-run) dry_run=true ;;
    *) echo "Unknown option: $arg" >&2; exit 1 ;;
  esac
done

run() {
  if $dry_run; then
    printf '  would run:'
    printf ' %q' "$@"
    printf '\n'
  else
    "$@"
  fi
}
failed=false
fail_step() { printf 'FAILED: %s: %s\n' "$1" "$2" >&2; failed=true; }

if [[ "$(uname -s)" != Linux ]]; then
  echo "The desktop keys are for Ubuntu with GNOME; skipping on this system."
  exit 0
fi
if [[ "${XDG_CURRENT_DESKTOP:-}" != *GNOME* ]] || ! command -v dconf >/dev/null 2>&1; then
  echo "No GNOME desktop found (or dconf is missing); the desktop keys were left alone."
  exit 0
fi

# Print this desktop's key settings in the saved form: whole paths in the section
# names, and the home folder written as __HOME__.
dump_gnome_keys() {
  local path first=true
  for path in "${gnome_paths[@]}"; do
    $first || echo
    first=false
    dconf dump "$path" | awk -v base="${path#/}" '
      /^\[.*\]$/ {
        name = substr($0, 2, length($0) - 2)
        if (name == "/") print "[" substr(base, 1, length(base) - 1) "]"
        else print "[" base name "]"
        next
      }
      { print }'
  done | sed "s|$HOME|__HOME__|g"
}

capture() {
  mkdir -p "$repo/linux"
  # The $(...) drops trailing blank lines, so the file ends with exactly one newline.
  printf '%s\n' "$(dump_gnome_keys)" > "$gnome_file"
  echo "saved the GNOME key settings to linux/gnome-keys.dconf"
  if [[ -r $keyd_dest ]]; then
    printf '%s\n' "$(cat "$keyd_dest")" > "$keyd_file"
    echo "saved the keyd config to linux/keyd.conf"
  else
    echo "no keyd config at $keyd_dest, so linux/keyd.conf was not changed"
  fi
}

apply_gnome_keys() {
  local wanted current backup_dir stamp
  [[ -f $gnome_file ]] || { fail_step "GNOME keys" "linux/gnome-keys.dconf is missing"; return; }
  wanted="$(sed "s|__HOME__|$HOME|g" "$gnome_file")"
  current="$(dump_gnome_keys | sed "s|__HOME__|$HOME|g")"
  if [[ "$current" == "$wanted" ]]; then
    echo "GNOME keys are up to date."
    return
  fi
  if $dry_run; then
    echo "  would save the current GNOME key settings, then load linux/gnome-keys.dconf"
    return
  fi
  # Keep what was there before, so nothing is lost.
  backup_dir="$HOME/.local/share/dotfiles-linux-keys"
  stamp="$(date +%Y%m%d%H%M%S)"
  mkdir -p "$backup_dir"
  printf '%s\n' "$current" > "$backup_dir/before-$stamp.dconf"
  if printf '%s\n' "$wanted" | dconf load /; then
    echo "GNOME keys loaded. The settings from before are saved in $backup_dir/before-$stamp.dconf"
  else
    fail_step "GNOME keys" "dconf could not load linux/gnome-keys.dconf"
  fi
}

apply_keyd() {
  local stamp
  [[ -f $keyd_file ]] || { fail_step "keyd" "linux/keyd.conf is missing"; return; }
  if ! dpkg -s keyd >/dev/null 2>&1; then
    run sudo apt-get -o DPkg::Lock::Timeout=600 install -y keyd ||
      { fail_step "keyd" "could not install the keyd package"; return; }
  fi
  if [[ -f $keyd_dest ]] && cmp -s "$keyd_file" "$keyd_dest"; then
    echo "keyd config is up to date."
    return
  fi
  if [[ -f $keyd_dest ]]; then
    stamp="$(date +%Y%m%d%H%M%S)"
    run sudo install -D -m 0644 "$keyd_dest" "$keyd_dest.$stamp.bak" ||
      { fail_step "keyd" "could not save the existing config first"; return; }
  fi
  run sudo install -D -m 0644 "$keyd_file" "$keyd_dest" ||
    { fail_step "keyd" "could not install the keyd config"; return; }
  run sudo systemctl restart keyd || fail_step "keyd" "could not restart the keyd service"
  $dry_run || echo "keyd config installed."
}

if [[ $mode == capture ]]; then
  capture
  exit 0
fi

echo "==> Desktop keys (GNOME shortcuts and keyd)"
apply_gnome_keys
apply_keyd
if $failed; then
  echo "Some key settings failed. Fix the messages above and run: make keys" >&2
  exit 1
fi
$dry_run && echo "(dry run: nothing was changed)"
exit 0
