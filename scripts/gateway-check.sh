#!/usr/bin/env bash
# Check that this computer can reach the company AI gateway, and say why if it cannot.
# The address comes from ANTHROPIC_BASE_URL (or CODEX_BASE_URL) in ~/.zshrc.local and is
# never printed. No sign-in details are sent: it only asks the address for its front page.
#
# Usage:
#   scripts/gateway-check.sh     prints one verdict line, then details. Exits 0 only if reachable.
#
# The gateway's name usually exists only on company DNS or inside Zscaler's private tunnel (ZPA),
# so away from the office the usual cause of a failure is that ZPA is not connected or signed in.
# Public DNS gives no address for it, so a computer that cannot see company DNS cannot find it.
set -uo pipefail

local_file="$HOME/.zshrc.local"

# Read one value from ~/.zshrc.local without trusting the current shell's environment.
local_value() {
  [[ -f "$local_file" ]] || return 0
  # shellcheck disable=SC2016  # the single quotes are on purpose: bash -c expands them
  env -i HOME="$HOME" PATH="$PATH" bash -c 'source "$1" >/dev/null 2>&1 || true; printf "%s" "${!2:-}"' _ "$local_file" "$1"
}

# Say whether an IPv4 address looks like Zscaler's private tunnel, a company network, or the open internet.
classify_ip() {
  local a b
  IFS=. read -r a b _ <<<"$1"
  if [[ -z $a ]]; then echo "none"
  elif [[ $a == 100 && $b -ge 64 && $b -le 127 ]]; then echo "Zscaler private tunnel (ZPA)"
  elif [[ $a == 10 || ($a == 192 && $b == 168) || ($a == 172 && $b -ge 16 && $b -le 31) ]]; then echo "a private company network"
  else echo "a public address"; fi
}

url="$(local_value ANTHROPIC_BASE_URL)"
[[ -n $url ]] || url="$(local_value CODEX_BASE_URL)"
if [[ -z $url ]]; then
  echo "NOT CONFIGURED: no ANTHROPIC_BASE_URL or CODEX_BASE_URL line in ~/.zshrc.local."
  exit 1
fi

out="$(curl -sS -o /dev/null -m 12 -w '%{remote_ip} %{http_code}' "$url" 2>/dev/null)"
rc=$?
ip="${out% *}"; code="${out#* }"
verdict="" ; hint=""
case $rc in
  0) verdict="OK: the gateway answered (HTTP $code) over $(classify_ip "$ip")." ;;
  6) verdict="FAIL: the gateway's name could not be found."
     hint="It exists only on company DNS or inside Zscaler's private tunnel (ZPA). Join the company network or VPN, open Zscaler and finish any 'Reauthenticate' sign-in, and give it a few minutes after waking the computer." ;;
  7|28) verdict="FAIL: the name was found but the gateway could not be reached."
     hint="Check the network connection. If Zscaler is on, check that its ZIA and ZPA both show healthy." ;;
  35|51|58|60|77) verdict="FAIL: reached the gateway but did not trust its certificate."
     hint="Run 'make certs' (Mac) so Node and Python trust the company proxy, and check the company certificate tool ran." ;;
  *) verdict="FAIL: the gateway check failed (curl error $rc)." ;;
esac
echo "$verdict"
[[ -z $hint ]] || echo "  $hint"

# Ask each DNS server this computer uses for the gateway's address, and say what kind of answer
# each gives. This shows which path can find the name, for example Zscaler's private resolver
# answering when the home router's resolver cannot. Names and full addresses are not printed.
dns_report() {
  command -v dig >/dev/null 2>&1 || return 0
  local host servers ns label ans reply result
  host="$(sed -E 's#^[a-z]+://([^/:]+).*#\1#' <<<"$url")"
  if command -v scutil >/dev/null 2>&1; then
    servers="$(scutil --dns | awk '/nameserver\[0\]/ {print $3}' | awk '!seen[$0]++')"
  else
    servers="$(awk '/^nameserver/ {print $2}' /etc/resolv.conf 2>/dev/null)"
  fi
  echo "  Name lookup, by DNS server:"
  for ns in $servers; do
    case $ns in
      100.64.*) label="Zscaler resolver" ;;
      100.100.*) label="Tailscale resolver" ;;
      *:*) continue ;;
      *) label="network resolver ($(cut -d. -f1-2 <<<"$ns").x.x)" ;;
    esac
    reply="$(dig +time=4 +tries=2 @"$ns" "$host" A 2>&1)"
    if grep -qE 'timed out|no servers could be reached' <<<"$reply"; then
      result="no reply (could not reach this DNS server)"
    else
      ans="$(awk '$4 == "A" {print $5; exit}' <<<"$reply")"
      result="$(classify_ip "${ans:-}" | sed 's/^none$/no address/')"
    fi
    printf '    %-34s -> %s\n' "$label" "$result"
  done
}
dns_report

# Zscaler's log stamps lines in UTC even though each says "(-0500)". Turn "YYYY-MM-DD HH:MM:SS"
# from the log into the local time of day, so it matches the clock on the wall.
log_time_to_local() {
  local epoch
  epoch="$(date -j -u -f '%Y-%m-%d %H:%M:%S' "$1" +%s 2>/dev/null)" || { echo "$1 UTC"; return; }
  date -r "$epoch" '+%H:%M:%S'
}

# Zscaler's own view of itself (Mac only): what it last logged about its two paths.
if [[ "$(uname -s)" == Darwin ]]; then
  log=""
  for f in "$HOME/Library/Application Support/com.zscaler.zscaler"/ZSATray_*.log; do
    [[ -f $f ]] || continue
    if [[ -z $log || $f -nt $log ]]; then log="$f"; fi
  done
  if pgrep -qx Zscaler 2>/dev/null; then echo "  Zscaler app: running"; else echo "  Zscaler app: NOT running"; fi
  if [[ -n $log ]]; then
    for path in ZIA ZPA; do
      line="$(grep -a "sendKeepAlive: $path Enabled" "$log" 2>/dev/null | tail -1)"
      if [[ -n $line ]]; then
        health="$(sed -E 's/.*Health: ([0-9]+).*/\1/' <<<"$line")"
        when="$(log_time_to_local "$(sed -E 's/^([0-9-]+ [0-9:]{8}).*/\1/' <<<"$line")")"
        if [[ $health == 1 ]]; then state="healthy"; else state="NOT healthy"; fi
        echo "  Zscaler $path: $state (last logged at $when)"
      fi
    done
    prompt="$(grep -a 'ZPA_REAUTH' "$log" 2>/dev/null | tail -1 | sed -E 's/^([0-9-]+ [0-9:]{8}).*/\1/')"
    if [[ -n $prompt ]]; then
      echo "  Last 'Reauthenticate' prompt from Zscaler: ${prompt% *} $(log_time_to_local "$prompt")"
    fi
  fi
fi
[[ $rc -eq 0 ]]
