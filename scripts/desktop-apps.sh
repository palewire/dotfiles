#!/usr/bin/env bash
# Install or update desktop apps from official vendor packages on Ubuntu.
set -uo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
mode=install
dry_run=false
for arg in "$@"; do
  case "$arg" in
    install|update) mode=$arg ;;
    --dry-run) dry_run=true ;;
    *) echo "Unknown option: $arg" >&2; exit 1 ;;
  esac
done
if ! $dry_run && ! "$repo/scripts/check-worktree.sh"; then
  echo "Refusing to install desktop apps because the worktree guard failed." >&2
  exit 1
fi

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
# True when a vendor's "latest" download link points at the version that is
# already installed. The link redirects to an address that contains the
# version, so nothing is downloaded to find out. If the version cannot be read,
# say no and let the caller download, as it always did.
download_is_current() {
  local url=$1 pattern=$2 package=$3 location latest installed
  location="$(curl -sI --proto '=https' -o /dev/null -w '%{redirect_url}' "$url" 2>/dev/null)" || return 1
  latest="$(sed -nE "s#$pattern#\\1#p" <<<"$location")"
  [[ -n $latest ]] || return 1
  installed="$(dpkg-query -W -f='${Version}' "$package" 2>/dev/null)" || return 1
  [[ $installed == "$latest" ]]
}

# Refresh one Snap. snap cannot replace an app that is running (Firefox is
# usually open), and snapd retries on its own, so say so instead of failing.
snap_refresh_app() {
  local app=$1 status log="$work/snap-refresh.log"
  if $dry_run; then run sudo snap refresh "$app"; return 0; fi
  run sudo snap refresh "$app" 2>&1 | tee "$log"
  status=${PIPESTATUS[0]}
  if ((status != 0)) && grep -qF 'has running apps' "$log"; then
    manual_app "$app" "it is running, so Snap could not refresh it now; snapd tries again by itself, or close it and run make desktop-apps"
    return 0
  fi
  return "$status"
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
# Ubuntu's background updater holds the package lock for minutes at a time.
# Make apt wait for it (up to ten minutes) instead of giving up at once.
apt_lock_wait=(-o DPkg::Lock::Timeout=600)


chrome_sources_safe() {
  local source_dir legacy legacy_key file
  source_dir="$(system_path /etc/apt/sources.list.d)"
  legacy="$source_dir/google-chrome.list"
  legacy_key="$(system_path /etc/apt/trusted.gpg.d/google-chrome.gpg)"

  if [[ -e $legacy_key || -L $legacy_key ]]; then
    fail_app "Google Chrome" "existing legacy trusted key needs manual review before Google's package can remove it"
    return 1
  fi

  if [[ -e $legacy || -L $legacy ]]; then
    printf '%s\n' \
      "deb [arch=amd64,arm64 signed-by=$(system_path /usr/share/keyrings/google-chrome-keyring.asc)] https://dl.google.com/linux/chrome/deb/ stable main" \
      > "$work/chrome-legacy.list"
    if [[ -L $legacy ]] || ! cmp -s "$legacy" "$work/chrome-legacy.list"; then
      fail_app "Google Chrome" "existing google-chrome.list needs manual review before Google's package can change it"
      return 1
    fi
  fi

  for file in "$(system_path /etc/apt/sources.list)" "$source_dir"/*.list "$source_dir"/*.sources; do
    [[ -f $file ]] || continue
    [[ $file != "$source_dir/google-chrome.sources" ]] || continue
    if grep -qF 'dl.google.com/linux/chrome-stable/deb' "$file"; then
      fail_app "Google Chrome" "another apt source references Chrome's stable repository; review it manually"
      return 1
    fi
  done
}

# The address each vendor's apt repository is recognised by.
vendor_uri() {
  case "$1" in
    claude) echo "downloads.claude.ai/claude-desktop/apt" ;;
    chrome) echo "dl.google.com/linux/chrome-stable/deb" ;;
    signal) echo "updates.signal.org/desktop/apt" ;;
    tailscale) echo "pkgs.tailscale.com/stable/ubuntu" ;;
  esac
}

# True when apt is ignoring this vendor source: an Ubuntu release upgrade
# switches third-party sources off with "Enabled: no". Only a regular .sources
# file that names this vendor's own address counts, so a file the user wrote
# for something else is never treated as ours to replace.
source_is_switched_off() {
  local file=$1 kind=$2
  [[ -f $file && ! -L $file && $file == *.sources ]] || return 1
  grep -qiE '^Enabled:[[:space:]]*(no|false|0)[[:space:]]*$' "$file" || return 1
  grep -qF "$(vendor_uri "$kind")" "$file"
}

# True when an older one-line .list file for this vendor is still active (an
# earlier version of this script wrote those). Writing a second file for the
# same repository would make apt warn that it is configured twice.
legacy_list_is_active() {
  local file=$1 kind=$2
  [[ -f $file && ! -L $file ]] || return 1
  awk -v uri="$(vendor_uri "$kind")" '!/^[[:space:]]*#/ && index($0, uri) { found = 1 } END { exit !found }' "$file"
}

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
    awk -F: -v kind="$source_kind" '$1 == "pub" { count++ } $1 == "fpr" && !first { first = $10 } END { if (kind != "chrome" || count == 1) print first }')"
  if [[ -z $key_fingerprint || $key_fingerprint != "$fingerprint" ]]; then
    fail_app "$app" "the downloaded signing key did not match the vendor's published fingerprint"
    return 1
  fi
  if [[ $source_kind == signal || $source_kind == chrome ]]; then
    local armored_key=$key_file
    key_file="$work/$app.keyring.gpg"
    if ! gpg --dearmor --output "$key_file" "$armored_key"; then
      fail_app "$app" "could not prepare the verified signing key"
      return 1
    fi
  fi

  case "$source_kind" in
    claude)
      printf '%s\n' \
        "Types: deb" \
        "URIs: https://downloads.claude.ai/claude-desktop/apt/stable" \
        "Suites: stable" \
        "Components: main" \
        "Architectures: amd64 arm64" \
        "Signed-By: $key_path" \
        > "$source_file"
      ;;
    chrome)
      printf '%s\n' \
        "### THIS FILE IS AUTOMATICALLY CONFIGURED ###" \
        "# Changes to this file will not be preserved." \
        "# This file will not be recreated if removed." \
        "X-Repolib-Name: Google Chrome" \
        "Types: deb" \
        "URIs: https://dl.google.com/linux/chrome-stable/deb/" \
        "Suites: stable" \
        "Components: main" \
        "Architectures: $arch" \
        "Signed-By: $key_path" \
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
      # Tailscale publishes a one-line .list; write the same repository in the
      # .sources format Ubuntu now uses, so each vendor has one file.
      printf '%s\n' \
        "Types: deb" \
        "URIs: https://pkgs.tailscale.com/stable/ubuntu/" \
        "Suites: $codename" \
        "Components: main" \
        "Signed-By: $key_path" \
        > "$source_file"
      ;;
  esac

  if [[ -e $key_path || -L $key_path ]]; then
    if [[ -L $key_path ]]; then
      fail_app "$app" "existing repository key is a symbolic link; review it manually"
      return 1
    fi
    if [[ $source_kind == chrome ]]; then
      key_fingerprint="$(gpg --show-keys --with-colons --fingerprint "$key_path" 2>/dev/null |
        awk -F: '$1 == "pub" { count++ } $1 == "fpr" && !first { first = $10 } END { if (count == 1) print first }')"
      if [[ $key_fingerprint != "$fingerprint" ]]; then
        fail_app "$app" "existing repository key differs; review it manually before changing it"
        return 1
      fi
    elif ! cmp -s "$key_file" "$key_path"; then
      fail_app "$app" "existing repository key differs; review it manually before changing it"
      return 1
    fi
  fi
  local replace_source=false legacy_list="${source_path%.sources}.list"
  if source_is_switched_off "$source_path" "$source_kind" && ! cmp -s "$source_file" "$source_path"; then
    replace_source=true
  elif [[ $source_path == *.sources ]] && legacy_list_is_active "$legacy_list" "$source_kind"; then
    echo "$app's apt source is already set up in $(basename "$legacy_list"); leaving it as it is."
    source_file=""
  elif [[ -L $source_path ]] || { [[ -e $source_path ]] && ! cmp -s "$source_file" "$source_path"; }; then
    fail_app "$app" "existing apt source differs; review it manually before changing it"
    return 1
  fi
  if [[ ! -e $key_path ]] && ! run sudo install -D -m 0644 "$key_file" "$key_path"; then
    fail_app "$app" "could not install the verified repository signing key"
    return 1
  fi
  if $replace_source; then
    # Keep the switched-off file. apt ignores names ending in .save, as it does
    # for the copies Ubuntu's upgrade tool leaves behind.
    local saved
    saved="$source_path.$(date +%Y%m%d%H%M%S).save"
    if ! run sudo install -D -m 0644 "$source_path" "$saved"; then
      fail_app "$app" "could not save the switched-off apt source before replacing it"
      return 1
    fi
    echo "$app's apt source was switched off (an Ubuntu upgrade does this); saved a copy as $(basename "$saved") and turning it back on."
  fi
  if [[ -n $source_file ]] && { [[ ! -e $source_path ]] || $replace_source; } &&
     ! run sudo install -D -m 0644 "$source_file" "$source_path"; then
    fail_app "$app" "could not install the official apt source"
    return 1
  fi
  return 0
}

obsidian_paths_ready() {
  if [[ -e $obsidian_dir || -L $obsidian_dir ]]; then
    if [[ -L $obsidian_dir || ! -d $obsidian_dir || ! -f $marker_path || -L $marker_path ]] ||
       ! cmp -s "$work/obsidian.managed" "$marker_path"; then
      fail_app "Obsidian" "$obsidian_dir is not marked as managed by this setup"
      return 1
    fi
  fi
  if [[ -L $app_path || ( -e $app_path && ! -f $app_path ) ]]; then
    fail_app "Obsidian" "$app_path is not a regular managed file"
    return 1
  fi
  if [[ -e $launcher_path || -L $launcher_path ]]; then
    if [[ -L $launcher_path ]] || ! cmp -s "$work/obsidian.desktop" "$launcher_path"; then
      fail_app "Obsidian" "$launcher_path is not the launcher created by this setup"
      return 1
    fi
  fi
  return 0
}

if ! $desktop_available; then
  manual_app "Slack, Signal, Telegram, Claude Desktop, GitHub Copilot, Obsidian, Firefox, Zoom, Discord, Google Chrome, Raspberry Pi Imager and QGIS" \
    "no graphical session was detected; run make desktop-apps after opening an Ubuntu desktop"
  manual_app "Tailscale" \
    "this routine skipped it without a graphical session; install it from Tailscale's official Linux guide if needed"
else
  # Official Snap Store packages are selected only for verified architectures.
  snap_apps=()
  case "$arch" in
    amd64) snap_apps=(slack telegram-desktop firefox) ;;
    arm64)
      snap_apps=(firefox)
      manual_app "Slack and Telegram" \
        "this setup only selects their verified amd64 packages; check the vendors' download pages for current ARM64 support"
      ;;
    *)
      manual_app "Slack and Telegram" \
        "this setup only selects their verified amd64 packages; check the vendors' download pages for current architecture support"
      manual_app "Firefox" \
        "the official Ubuntu Snap package is only enabled here on amd64 and arm64; check Mozilla's download page for current support"
      ;;
  esac
  if ((${#snap_apps[@]})); then
    if command -v snap >/dev/null 2>&1 &&
       { $dry_run || snap list >/dev/null 2>&1; }; then
      for snap_app in "${snap_apps[@]}"; do
        if $dry_run; then
          if [[ $mode == update ]]; then run sudo snap refresh "$snap_app"
          else run sudo snap install "$snap_app"; fi
          continue
        fi
        if snap list "$snap_app" >/dev/null 2>&1; then
          if [[ $mode == update ]]; then
            snap_refresh_app "$snap_app" || fail_app "$snap_app" "Snap refresh failed"
          else
            echo "$snap_app is already installed."
          fi
        else
          run sudo snap install "$snap_app" || fail_app "$snap_app" "Snap installation failed"
        fi
      done
    else
      for snap_app in "${snap_apps[@]}"; do
        fail_app "$snap_app" "snapd is unavailable; enable Ubuntu's existing Snap support, then retry"
      done
    fi
  fi

  if [[ $arch == amd64 || $arch == arm64 ]]; then
    if [[ $mode == update ]] || ! is_installed google-chrome-stable; then
      if { $dry_run || chrome_sources_safe; } && prepare_repo "Google Chrome" \
        https://dl.google.com/linux/linux_signing_key.pub \
        "$(system_path /etc/apt/sources.list.d/google-chrome.sources)" \
        "$(system_path /usr/share/keyrings/google-chrome.gpg)" \
        chrome EB4C1BFD4F042F6DDDCCEC917721F63BD38B4796; then
        apt_ready+=(google-chrome-stable)
      fi
    else
      echo "Google Chrome is already installed."
    fi
    if [[ $mode == update ]] || ! is_installed rpi-imager; then
      apt_ready+=(rpi-imager)
    else
      echo "Raspberry Pi Imager is already installed."
    fi
    if [[ $mode == update ]] || ! is_installed qgis; then
      apt_ready+=(qgis)
    else
      echo "QGIS is already installed."
    fi

    if [[ -n $os_version ]] && awk -v version="$os_version" 'BEGIN { exit !(version + 0 >= 22.04) }'; then
      if [[ $mode == update ]] || ! is_installed claude-desktop; then
        if prepare_repo "Claude Desktop" \
          https://downloads.claude.ai/claude-desktop/key.asc \
          "$(system_path /etc/apt/sources.list.d/claude-desktop.sources)" \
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
        "$(system_path /etc/apt/sources.list.d/tailscale.sources)" \
        "$(system_path /usr/share/keyrings/tailscale-archive-keyring.gpg)" \
        tailscale 2596A99EAAB33821893C0A79458CA832957F5868; then
        apt_ready+=(tailscale)
      fi
    elif [[ -z $codename ]]; then
      manual_app "Tailscale" "Ubuntu release codename was unavailable; see Tailscale's official Linux install guide"
    else
      echo "Tailscale is already installed."
    fi

    apt_refresh_ok=true
    if run sudo apt-get update; then
      if ((${#apt_ready[@]})); then
        for apt_app in "${apt_ready[@]}"; do
          apt_options=(-y --no-install-recommends)
          [[ $apt_app != rpi-imager ]] || apt_options=(-y)
          if ! run sudo apt-get "${apt_lock_wait[@]}" install "${apt_options[@]}" "$apt_app"; then
            if [[ $apt_app == qgis ]]; then
              fail_app "QGIS" "apt installation or update failed; check that Ubuntu Universe is enabled and QGIS is available for this release"
            else
              fail_app "$apt_app" "apt installation or update failed"
            fi
          fi
        done
      fi
    else
      apt_refresh_ok=false
      fail_app "Ubuntu apt apps" "apt-get update failed; package installs were skipped"
      echo "Skipping apt installations because repository metadata could not be refreshed." >&2
    fi

    if [[ $arch == amd64 ]]; then
      for vendor_app in zoom discord; do
        if [[ $mode == install ]] && is_installed "$vendor_app"; then
          echo "$vendor_app is already installed."
          continue
        fi
        # Discord installed as a Snap stays a Snap; a second copy from the .deb would clash.
        if [[ $vendor_app == discord ]] && command -v snap >/dev/null 2>&1 && snap list discord >/dev/null 2>&1; then
          if [[ $mode == update ]]; then
            snap_refresh_app discord || fail_app "discord" "Snap refresh failed"
          else
            echo "discord is already installed as a Snap."
          fi
          continue
        fi
        case "$vendor_app" in
          zoom) vendor_url="https://zoom.us/client/latest/zoom_amd64.deb" ;;
          discord) vendor_url="https://discord.com/api/download?platform=linux&format=deb" ;;
        esac
        if [[ $vendor_app == zoom ]] && $apt_refresh_ok && ! $dry_run &&
           download_is_current "$vendor_url" 'https://cdn\.zoom\.us/prod/([^/]+)/zoom_amd64\.deb' zoom; then
          echo "zoom is already up to date."
          continue
        fi
        vendor_deb="$work/$vendor_app.deb"
        if ! $apt_refresh_ok; then
          fail_app "$vendor_app" "installation was skipped because apt-get update failed"
        elif $dry_run; then
          run curl --proto '=https' --proto-redir '=https' -fL "$vendor_url" -o "$vendor_deb"
          echo "  would verify the package name and architecture before installing"
          run sudo apt-get "${apt_lock_wait[@]}" install -y --no-install-recommends "$vendor_deb"
        elif ! curl --proto '=https' --proto-redir '=https' -fL "$vendor_url" -o "$vendor_deb"; then
          fail_app "$vendor_app" "could not download the official package"
        elif [[ "$(dpkg-deb -f "$vendor_deb" Package 2>/dev/null)" != "$vendor_app" ||
                "$(dpkg-deb -f "$vendor_deb" Architecture 2>/dev/null)" != amd64 ]]; then
          fail_app "$vendor_app" "the downloaded package name or architecture did not match"
        else
          run sudo apt-get "${apt_lock_wait[@]}" install -y --no-install-recommends "$vendor_deb" ||
            fail_app "$vendor_app" "official package installation or update failed"
        fi
      done
    else
      manual_app "Zoom and Discord" "this setup has verified official Ubuntu packages only for amd64"
    fi

    # GitHub distributes the official desktop app as a standalone .deb. It has
    # no verified apt repository, so each run fetches and installs the latest
    # release from GitHub's own release assets.
    case "$arch" in
      amd64) copilot_arch=x64 ;;
      arm64) copilot_arch=arm64 ;;
      *) copilot_arch="" ;;
    esac
    copilot_asset="https://github.com/github/app/releases/latest/download/GitHub-Copilot-linux-$copilot_arch.deb"
    copilot_deb="$work/github-copilot.deb"
    if ! $apt_refresh_ok; then
      fail_app "GitHub Copilot app" "installation was skipped because apt-get update failed"
    elif $dry_run; then
      run curl -fL "$copilot_asset" -o "$copilot_deb"
      run sudo apt-get "${apt_lock_wait[@]}" install -y --no-install-recommends "$copilot_deb"
    elif download_is_current "$copilot_asset" 'https://github\.com/github/app/releases/download/v?([^/]+)/.*\.deb' github; then
      echo "GitHub Copilot app is already up to date."
    elif curl -fL "$copilot_asset" -o "$copilot_deb"; then
      run sudo apt-get "${apt_lock_wait[@]}" install -y --no-install-recommends "$copilot_deb" ||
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
    obsidian_dir="$HOME/.local/share/dotfiles-desktop-apps/obsidian"
    app_path="$obsidian_dir/Obsidian.AppImage"
    marker_path="$obsidian_dir/.managed-by-dotfiles-desktop-apps"
    launcher_dir="$HOME/.local/share/applications"
    launcher_path="$launcher_dir/obsidian.desktop"
    marker_content="Managed by desktop-apps.sh for Obsidian."
    launcher_contents="$(python3 - "$app_path" <<'PY'
import sys

def quote_exec(value: str) -> str:
    """Quote an executable path for a desktop entry's Exec field.

    Args:
        value: Absolute executable path to show in the launcher.

    Returns:
        The path with desktop-entry quoting and escaping applied.

    Examples:
        >>> quote_exec("/home/user/Obsidian App.AppImage")
        '"/home/user/Obsidian App.AppImage"'
    """
    escaped = value.replace("\\", "\\\\").replace('"', '\\"')
    return f'"{escaped}"'


print("# Managed by desktop-apps.sh for Obsidian.")
print("[Desktop Entry]")
print("Type=Application")
print("Name=Obsidian")
print(f"Exec={quote_exec(sys.argv[1])} %U")
print("Icon=applications-office")
print("Terminal=false")
print("Categories=Office;")
PY
)"
    if ! $dry_run; then
      printf '%s\n' "$marker_content" > "$work/obsidian.managed"
      printf '%s\n' "$launcher_contents" > "$work/obsidian.desktop"
    fi
    obsidian_url=""
    if $dry_run; then
      run curl -fL https://api.github.com/repos/obsidianmd/obsidian-releases/releases/latest -o "$obsidian_api"
      echo "  would select the official Obsidian $obsidian_arch AppImage from latest release metadata"
      run install -D -m 0755 "$obsidian_app" "$app_path"
      run install -D -m 0644 "$work/obsidian.desktop" "$launcher_path"
    elif obsidian_paths_ready; then
      if curl -fsSL https://api.github.com/repos/obsidianmd/obsidian-releases/releases/latest -o "$obsidian_api"; then
        obsidian_url="$(python3 - "$obsidian_api" "$obsidian_arch" <<'PY'
import json
import sys
from pathlib import Path
from urllib.parse import quote, urlsplit

release = json.loads(Path(sys.argv[1]).read_text())
tag = release.get("tag_name", "")
version = tag.removeprefix("v")
suffix = "-arm64.AppImage" if sys.argv[2] == "arm64" else ".AppImage"
asset_name = f"Obsidian-{version}{suffix}"
expected_path = (
    f"/obsidianmd/obsidian-releases/releases/download/"
    f"{quote(tag, safe='')}/{asset_name}"
)
for asset in release.get("assets", []):
    if asset.get("name") == asset_name:
        url = asset.get("browser_download_url", "")
        parsed = urlsplit(url)
        if (
            parsed.scheme == "https"
            and parsed.netloc == "github.com"
            and parsed.path == expected_path
            and not parsed.query
            and not parsed.fragment
        ):
            print(url)
        break
PY
)"
        obsidian_version="${obsidian_url#*/releases/download/}"
        obsidian_version="${obsidian_version%%/*}"
        obsidian_version="${obsidian_version#v}"
        obsidian_version_path="$obsidian_dir/.installed-version"
        if [[ -z $obsidian_url ]]; then
          fail_app "Obsidian" "the latest release has no valid official $obsidian_arch AppImage URL"
        elif [[ -f $app_path && -f $obsidian_version_path && "$(cat "$obsidian_version_path")" == "$obsidian_version" ]]; then
          echo "Obsidian is already up to date ($obsidian_version)."
        elif curl -fL "$obsidian_url" -o "$obsidian_app"; then
          if [[ ! -e $marker_path ]] &&
             ! run install -D -m 0644 "$work/obsidian.managed" "$marker_path"; then
            fail_app "Obsidian" "could not create the managed-app marker"
          elif run install -D -m 0755 "$obsidian_app" "$app_path" &&
               { [[ -e $launcher_path ]] || run install -D -m 0644 "$work/obsidian.desktop" "$launcher_path"; } &&
               printf '%s\n' "$obsidian_version" > "$work/obsidian.version" &&
               run install -D -m 0644 "$work/obsidian.version" "$obsidian_version_path"; then
            echo "Obsidian AppImage and desktop launcher installed."
          else
            fail_app "Obsidian" "could not install its official AppImage and launcher"
          fi
        else
          fail_app "Obsidian" "could not download its official AppImage"
        fi
      else
        fail_app "Obsidian" "could not read the official latest release metadata"
      fi
    fi
  else
    manual_app "Claude Desktop, Signal, Tailscale, GitHub Copilot, Obsidian, Zoom, Discord, Google Chrome, Raspberry Pi Imager and QGIS" \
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
