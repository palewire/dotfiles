#!/usr/bin/env bash
# Copy the newest screenshot to the clipboard. launchd runs this whenever the screenshot
# folder changes (see mac/com.palewire.screenshot-clipboard.plist), so every screenshot is
# saved as a file and also ready to paste, like GNOME.
set -uo pipefail

dir="${1:-$HOME/Pictures/Screenshots}"
state="$HOME/.local/share/dotfiles-mac-keys/last-screenshot"

sleep 0.4  # let macOS finish writing the file
newest="$(find "$dir" -maxdepth 1 -type f \( -iname '*.png' -o -iname '*.jpg' \) ! -name '.*' -print0 2>/dev/null |
  xargs -0 ls -t 2>/dev/null | head -1)"
[[ -n $newest ]] || exit 0
# Only act on a screenshot taken in the last 20 seconds, and only once per file.
age=$(( $(date +%s) - $(stat -f %m "$newest") ))
(( age <= 20 )) || exit 0
signature="$newest $(stat -f %m "$newest")"
[[ -f $state && "$(cat "$state")" == "$signature" ]] && exit 0

case "$newest" in
  *.[Jj][Pp][Gg]) class="JPEG" ;;
  *) class="PNGf" ;;
esac
if osascript -e "set the clipboard to (read (POSIX file \"$newest\") as «class $class»)" >/dev/null 2>&1; then
  mkdir -p "$(dirname "$state")"
  printf '%s\n' "$signature" > "$state"
fi
