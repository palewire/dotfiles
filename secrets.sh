#!/usr/bin/env bash
# Manage the private values in ~/.zshrc.local without ever printing them.
#
# Usage:
#   ./secrets.sh list            show each value's name, when it was last changed, and its age
#   ./secrets.sh set NAME        type a new value (hidden) and swap it in, stamped with today's date
#
# Rotating a key: get the new one from wherever it is issued, run `./secrets.sh set NAME`,
# then revoke the old one at the source. Claude Code values (ANTHROPIC_*), and the shared
# TR_GATEWAY_TOKEN that ANTHROPIC_AUTH_TOKEN points to, are copied into
# ~/.claude/settings.json automatically. Open shells need `source ~/.zshrc.local`
# or a new terminal to see the change.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
file="$HOME/.zshrc.local"
max_age_days=90

# Days between a YYYY-MM-DD date and today (works on macOS and Linux).
age_days() {
  local past now
  past="$(date -j -f %Y-%m-%d "$1" +%s 2>/dev/null || date -d "$1" +%s)"
  now="$(date +%s)"
  echo $(( (now - past) / 86400 ))
}

list_secrets() {
  [[ -f "$file" ]] || { echo "No $file yet." >&2; return 1; }
  printf '%-34s %-12s %s\n' NAME CHANGED NOTE
  local line name stamp age note
  while IFS= read -r line; do
    [[ "$line" =~ ^(export[[:space:]]+)?([A-Z][A-Z0-9_]*)= ]] || continue
    name="${BASH_REMATCH[2]}"
    stamp=""
    [[ "$line" =~ \#[[:space:]]*rotated[[:space:]]+([0-9]{4}-[0-9]{2}-[0-9]{2}) ]] && stamp="${BASH_REMATCH[1]}"
    if [[ -z "$stamp" ]]; then
      printf '%-34s %-12s %s\n' "$name" unknown "never stamped: rotate it to start tracking"
    else
      age="$(age_days "$stamp")"
      note="$age days old"
      (( age > max_age_days )) && note="$note: OVERDUE (over $max_age_days days)"
      printf '%-34s %-12s %s\n' "$name" "$stamp" "$note"
    fi
  done < "$file"
}

set_secret() {
  local name="${1:-}" value prefix="export " tmp found=false line
  [[ "$name" =~ ^[A-Z][A-Z0-9_]*$ ]] || { echo "Give a name in capitals, like TR_GATEWAY_TOKEN." >&2; exit 1; }
  # The Claude settings hold a copy of these, so changing one rebuilds them.
  local feeds_claude=false
  [[ "$name" == ANTHROPIC_* || "$name" == TR_GATEWAY_TOKEN ]] && feeds_claude=true
  if $feeds_claude; then "$repo/scripts/check-worktree.sh"; fi
  # Claude Code values are plain lines so they are not passed to every program.
  [[ "$name" == ANTHROPIC_* ]] && prefix=""
  if [[ -t 0 ]]; then
    read -rsp "New value for $name (hidden): " value; echo
  else
    IFS= read -r value
  fi
  [[ -n "$value" ]] || { echo "Nothing entered, nothing changed." >&2; exit 1; }

  touch "$file"; chmod 600 "$file"
  tmp="$(umask 077; mktemp "$file.XXXXXX")"
  trap 'rm -f "$tmp"' EXIT
  local new
  new="${prefix}${name}=$(printf '%q' "$value")  # rotated $(date +%Y-%m-%d)"
  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" =~ ^(export[[:space:]]+)?"$name"= ]]; then
      # Keep the line's existing export/plain style.
      [[ "$line" == export* ]] && new="export ${new#export }" || new="${new#export }"
      printf '%s\n' "$new"; found=true
    else
      printf '%s\n' "$line"
    fi
  done < "$file" > "$tmp"
  $found || printf '%s\n' "$new" >> "$tmp"
  mv "$tmp" "$file"; trap - EXIT
  echo "Updated $name in $file (stamped $(date +%Y-%m-%d))."

  if $feeds_claude; then
    "$repo/install.sh" | grep -E 'built|up to date|note' || true
  fi
  echo "Now revoke the old $name where it was issued."
}

case "${1:-}" in
  list) list_secrets ;;
  set) set_secret "${2:-}" ;;
  *) sed -n '2,11p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
