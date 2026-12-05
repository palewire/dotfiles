#!/usr/bin/env bash
# Install or update desktop apps from official vendor packages on Ubuntu.
set -uo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
mode=install
dry_run=false
for arg in "$@"; do
  case "$arg" in
    install|update) mode=$arg ;;
    --dry-run) dry_run=true ;;
    *) echo "Unknown option: $arg" >&2; exit 1 ;;
  esac
done
if ! $dry_run; then "$repo/check-worktree.sh"; fi

case "$(uname -s)" in
  Darwin)
    echo "Mac desktop apps are managed by Brewfile.mac and Homebrew."
    exit 0
    ;;
  Linux) ;;
  *) echo "Desktop app setup supports macOS and Ubuntu only." >&2; exit 1 ;;
esac

os_release="${DESKTOP_APPS_OS_RELEASE:-/etc/os-release}"
if [[ ! -r $os_release ]]; then
  echo "Could not read the operating system release information." >&2
  exit 1
fi
os_id="$(awk -F= '$1 == "ID" { gsub(/"/, "", $2); print $2 }' "$os_release")"
if [[ $os_id != ubuntu ]]; then
  echo "Desktop app setup supports Ubuntu only." >&2
  exit 1
fi
os_version="$(awk -F= '$1 == "VERSION_ID" { gsub(/"/, "", $2); print $2 }' "$os_release")"
codename="$(awk -F= '$1 == "VERSION_CODENAME" { gsub(/"/, "", $2); print $2 }' "$os_release")"

step() { echo; echo "==> $*"; }
run() {
  if $dry_run; then
    printf '  would run:'
    printf ' %q' "$@"
    printf '\n'
  else
    "$@"
  fi
}
fail_app() {
  printf 'FAILED: %s: %s\n' "$1" "$2" >&2
  apps_failed=true
}
manual_app() {
  printf 'MANUAL: %s: %s\n' "$1" "$2"
}
is_installed() {
  dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q '^install ok installed$'
}

work="$repo/.desktop-apps-work-$$"
system_root="${DESKTOP_APPS_SYSTEM_ROOT:-}"
system_root="${system_root%/}"
system_path() { printf '%s%s' "$system_root" "$1"; }
if ! $dry_run; then
  if [[ -e $work ]]; then
    echo "Refusing to overwrite existing app setup work folder: $work" >&2
    exit 1
  fi
  mkdir -m 700 "$work" || exit 1
  trap 'rm -rf "$work"' EXIT
fi

apps_failed=false
arch="$(dpkg --print-architecture 2>/dev/null || true)"
desktop_available=false
if [[ -n ${DISPLAY:-} || -n ${WAYLAND_DISPLAY:-} ]]; then
  desktop_available=true
fi

step "Ubuntu desktop apps ($mode)"
echo "Detected Ubuntu ${os_version:-unknown}, architecture ${arch:-unknown}."
if ! $desktop_available; then
  echo "No graphical session detected; graphical apps are left unchanged."
  echo "Run this command from a desktop session to install or update them."
fi

apt_ready=()

prepare_repo() {
  local app=$1 key_url=$2 source_path=$3 key_path=$4 source_kind=$5 fingerprint=$6
  local key_file="$work/$app.key" source_file="$work/$app.sources"
  local key_fingerprint

  if $dry_run; then
    echo "  would configure $app's signed apt repository from its official vendor URL"
    return 0
  fi
  if ! curl -fsSL "$key_url" -o "$key_file"; then
    fail_app "$app" "could not download the official repository signing key"
    return 1
  fi
  key_fingerprint="$(gpg --show-keys --with-colons --fingerprint "$key_file" 2>/dev/null |
    awk -F: '$1 == "fpr" { print $10; exit }')"
  if [[ -z $key_fingerprint || $key_fingerprint != "$fingerprint" ]]; then
    fail_app "$app" "the downloaded signing key did not match the vendor's published fingerprint"
    return 1
  fi
  if [[ $source_kind == signal ]]; then
    local armored_key=$key_file
    key_file="$work/$app.keyring.gpg"
    if ! gpg --dearmor --output "$key_file" "$armored_key"; then
      fail_app "$app" "could not prepare Signal's verified signing key"
      return 1
    fi
  fi

  case "$source_kind" in
    claude)
      printf '%s\n' \
        "deb [arch=amd64,arm64 signed-by=$key_path] https://downloads.claude.ai/claude-desktop/apt/stable stable main" \
        > "$source_file"
      ;;
    signal)
      if ! curl -fsSL https://updates.signal.org/static/desktop/apt/signal-desktop.sources -o "$source_file"; then
        fail_app "$app" "could not download Signal's official apt source"
        return 1
      fi
      if ! grep -qFx "URIs: https://updates.signal.org/desktop/apt" "$source_file" ||
         ! grep -qFx "Types: deb" "$source_file" ||
         ! grep -qFx "Suites: xenial" "$source_file" ||
         ! grep -qFx "Components: main" "$source_file" ||
         ! grep -qFx "Architectures: amd64" "$source_file" ||
         ! grep -qFx "Signed-By: $key_path" "$source_file"; then
        fail_app "$app" "Signal's apt source did not match its documented repository"
        return 1
      fi
      ;;
    tailscale)
      if ! curl -fsSL "https://pkgs.tailscale.com/stable/ubuntu/$codename.tailscale-keyring.list" -o "$source_file"; then
        fail_app "$app" "Tailscale does not publish an apt source for Ubuntu ${codename:-unknown}"
        return 1
      fi
      if ! grep -qF "https://pkgs.tailscale.com/stable/ubuntu $codename main" "$source_file" ||
         ! grep -qFx "deb [signed-by=$key_path] https://pkgs.tailscale.com/stable/ubuntu $codename main" "$source_file"; then
        fail_app "$app" "Tailscale's apt source did not match its documented repository"
        return 1
      fi
      ;;
  esac

  if [[ -e $key_path ]] && ! cmp -s "$key_file" "$key_path"; then
    fail_app "$app" "existing repository key differs; review it manually before changing it"
    return 1
  fi
  if [[ -e $source_path ]] && ! cmp -s "$source_file" "$source_path"; then
    fail_app "$app" "existing apt source differs; review it manually before changing it"
    return 1
  fi
  if [[ ! -e $key_path ]] && ! run sudo install -D -m 0644 "$key_file" "$key_path"; then
    fail_app "$app" "could not install the verified repository signing key"
    return 1
  fi
  if [[ ! -e $source_path ]] && ! run sudo install -D -m 0644 "$source_file" "$source_path"; then
    fail_app "$app" "could not install the official apt source"
    return 1
  fi
  return 0
}

if ! $desktop_available; then
  manual_app "Slack, Signal, Telegram, Claude Desktop, GitHub Copilot, Obsidian and Firefox" \
    "no graphical session was detected; run make desktop-apps after opening an Ubuntu desktop"
  manual_app "Tailscale" \
    "this routine skipped it without a graphical session; install it from Tailscale's official Linux guide if needed"
else
  # Official Snap Store packages for these apps are verified, but their
  # published Linux builds are only selected automatically on amd64 here.
  if [[ $arch == amd64 ]]; then
    if command -v snap >/dev/null 2>&1 &&
       { $dry_run || snap list >/dev/null 2>&1; }; then
      for snap_app in slack telegram-desktop firefox; do
        if $dry_run; then
          if [[ $mode == update ]]; then run sudo snap refresh "$snap_app"
          else run sudo snap install "$snap_app"; fi
          continue
        fi
        if snap list "$snap_app" >/dev/null 2>&1; then
          if [[ $mode == update ]]; then
            run sudo snap refresh "$snap_app" || fail_app "$snap_app" "Snap refresh failed"
          else
            echo "$snap_app is already installed."
          fi
        else
          run sudo snap install "$snap_app" || fail_app "$snap_app" "Snap installation failed"
        fi
      done
    else
      for snap_app in slack telegram-desktop firefox; do
        fail_app "$snap_app" "snapd is unavailable; enable Ubuntu's existing Snap support, then retry"
      done
    fi
  else
    manual_app "Slack and Telegram" \
      "this setup only selects their verified amd64 packages; use the official vendor download pages to check current ARM64 support"
    manual_app "Firefox" \
      "the official Ubuntu Snap package is only enabled here on amd64; use Mozilla's official download page for ARM64"
  fi

  if [[ $arch == amd64 || $arch == arm64 ]]; then
    if [[ -n $os_version ]] && awk -v version="$os_version" 'BEGIN { exit !(version + 0 >= 22.04) }'; then
      if [[ $mode == update ]] || ! is_installed claude-desktop; then
        if prepare_repo "Claude Desktop" \
          https://downloads.claude.ai/claude-desktop/key.asc \
          "$(system_path /etc/apt/sources.list.d/claude-desktop.list)" \
          "$(system_path /usr/share/keyrings/claude-desktop-archive-keyring.asc)" \
          claude 31DDDE24DDFAB679F42D7BD2BAA929FF1A7ECACE; then
          apt_ready+=(claude-desktop)
        fi
      else
        echo "Claude Desktop is already installed."
      fi
    else
      manual_app "Claude Desktop" "Anthropic supports Ubuntu 22.04+ on amd64 and arm64"
    fi

    if [[ $arch == amd64 ]]; then
      if [[ $mode == update ]] || ! is_installed signal-desktop; then
        if prepare_repo "Signal" \
          https://updates.signal.org/desktop/apt/keys.asc \
          "$(system_path /etc/apt/sources.list.d/signal-desktop.sources)" \
          "$(system_path /usr/share/keyrings/signal-desktop-keyring.gpg)" \
          signal DBA36B5181D0C816F630E889D980A17457F6FB06; then
          apt_ready+=(signal-desktop)
        fi
      else
        echo "Signal is already installed."
      fi
    else
      manual_app "Signal" "Signal's documented Ubuntu apt repository supports amd64 only"
    fi

    if [[ -n $codename ]] && { [[ $mode == update ]] || ! is_installed tailscale; }; then
      if prepare_repo "Tailscale" \
        "https://pkgs.tailscale.com/stable/ubuntu/$codename.noarmor.gpg" \
        "$(system_path /etc/apt/sources.list.d/tailscale.list)" \
        "$(system_path /usr/share/keyrings/tailscale-archive-keyring.gpg)" \
        tailscale 2596A99EAAB33821893C0A79458CA832957F5868; then
        apt_ready+=(tailscale)
      fi
    elif [[ -z $codename ]]; then
      manual_app "Tailscale" "Ubuntu release codename was unavailable; see Tailscale's official Linux install guide"
    else
      echo "Tailscale is already installed."
    fi

    if ((${#apt_ready[@]})); then
      if ! run sudo apt-get update; then
        fail_app "Ubuntu apt apps" "apt-get update failed; package installs will still be attempted"
      fi
      for apt_app in "${apt_ready[@]}"; do
        run sudo apt-get install -y --no-install-recommends "$apt_app" ||
          fail_app "$apt_app" "apt installation or update failed"
      done
    fi

    # GitHub distributes the official desktop app as a standalone .deb. It has
    # no verified apt repository, so each run fetches and installs the latest
    # release from GitHub's own release assets.
    copilot_asset="https://github.com/github/app/releases/latest/download/GitHub-Copilot-linux-$arch.deb"
    copilot_deb="$work/github-copilot.deb"
    if $dry_run; then
      run curl -fL "$copilot_asset" -o "$copilot_deb"
      run sudo apt-get install -y --no-install-recommends "$copilot_deb"
    elif curl -fL "$copilot_asset" -o "$copilot_deb"; then
      run sudo apt-get install -y --no-install-recommends "$copilot_deb" ||
        fail_app "GitHub Copilot app" "official release package installation or update failed"
    else
      fail_app "GitHub Copilot app" "could not download the official $arch release package"
    fi

    # Obsidian publishes versioned AppImages in its official GitHub releases.
    # Resolve the current asset name from the release metadata instead of
    # hard-coding a version.
    obsidian_arch=x64
    [[ $arch != arm64 ]] || obsidian_arch=arm64
    obsidian_api="$work/obsidian-release.json"
    obsidian_app="$work/obsidian.AppImage"
    obsidian_url=""
    if $dry_run; then
      run curl -fL https://api.github.com/repos/obsidianmd/obsidian-releases/releases/latest -o "$obsidian_api"
      echo "  would select the official Obsidian $obsidian_arch AppImage from latest release metadata"
      run install -D -m 0755 "$obsidian_app" "$HOME/.local/share/dotfiles-desktop-apps/obsidian/Obsidian.AppImage"
    elif curl -fsSL https://api.github.com/repos/obsidianmd/obsidian-releases/releases/latest -o "$obsidian_api"; then
      obsidian_url="$(python3 - "$obsidian_api" "$obsidian_arch" <<'PY'
import json
import sys
from pathlib import Path

release = json.loads(Path(sys.argv[1]).read_text())
tag = release.get("tag_name", "").removeprefix("v")
suffix = "-arm64.AppImage" if sys.argv[2] == "arm64" else ".AppImage"
asset_name = f"Obsidian-{tag}{suffix}"
for asset in release.get("assets", []):
    if asset.get("name") == asset_name:
        print(asset.get("browser_download_url", ""))
        break
PY
)"
      if [[ -z $obsidian_url ]]; then
        fail_app "Obsidian" "the official latest release has no $obsidian_arch AppImage"
      elif curl -fL "$obsidian_url" -o "$obsidian_app"; then
        app_path="$HOME/.local/share/dotfiles-desktop-apps/obsidian/Obsidian.AppImage"
        launcher="$HOME/.local/bin/obsidian"
        if [[ -e $launcher && ! -L $launcher ]] ||
           { [[ -L $launcher ]] && [[ $(readlink "$launcher") != "$app_path" ]]; }; then
          fail_app "Obsidian" "$launcher already exists and is not managed by this setup"
        elif run install -D -m 0755 "$obsidian_app" "$app_path" &&
             run install -d "$HOME/.local/bin" &&
             run ln -sfn "$app_path" "$launcher"; then
          echo "Obsidian AppImage installed at $app_path."
        else
          fail_app "Obsidian" "could not install its official AppImage"
        fi
      else
        fail_app "Obsidian" "could not download its official AppImage"
      fi
    else
      fail_app "Obsidian" "could not read the official latest release metadata"
    fi
  else
    manual_app "Claude Desktop, Signal, Tailscale, GitHub Copilot and Obsidian" \
      "official Linux packages are verified here only for amd64 and arm64"
  fi
fi

step "Tailscale sign-in"
echo "No Tailscale connection was activated. If installed, run 'sudo tailscale up' yourself only when ready to join a tailnet."

if $apps_failed; then
  echo "One or more desktop apps failed. Other apps were still attempted; fix the messages above and rerun make desktop-apps." >&2
  exit 1
fi
echo "Desktop app setup finished."
