#!/usr/bin/env bash
# Exercise Ubuntu app selection with command stand-ins; never install packages.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$repo/tests/.desktop-apps-test-$$"
trap 'rm -rf "$scratch"' EXIT
mkdir -p "$scratch/bin" "$scratch/home" "$scratch/fixture/scripts" "$scratch/system"
cp "$repo/scripts/desktop-apps.sh" "$scratch/fixture/scripts/desktop-apps.sh"
cat > "$scratch/fixture/scripts/check-worktree.sh" <<'EOF'
#!/bin/sh
printf 'guard %s\n' "${TEST_OS:-Linux}" >> "$TEST_GUARD_CALLS"
[ "${TEST_FAIL_WORKTREE_GUARD:-0}" = 0 ]
EOF
chmod +x "$scratch/fixture/scripts/check-worktree.sh"
cat > "$scratch/ubuntu-release" <<'EOF'
ID=ubuntu
VERSION_ID="24.04"
VERSION_CODENAME=noble
EOF
cat > "$scratch/bin/uname" <<'EOF'
#!/bin/sh
[ -z "${TEST_MAKE_CALLS:-}" ] || printf 'uname\n' >> "$TEST_MAKE_CALLS"
printf '%s\n' "${TEST_OS:-Linux}"
EOF
cat > "$scratch/bin/dpkg" <<'EOF'
#!/bin/sh
printf '%s\n' "$TEST_ARCH"
EOF
cat > "$scratch/bin/dpkg-query" <<'EOF'
#!/bin/sh
for arg in "$@"; do package=$arg; done
case "$*" in
  *'${Version}'*)
    case "$package" in
      zoom) [ -n "${TEST_ZOOM_VERSION:-}" ] && printf '%s' "$TEST_ZOOM_VERSION" && exit 0 ;;
      github) [ -n "${TEST_GITHUB_VERSION:-}" ] && printf '%s' "$TEST_GITHUB_VERSION" && exit 0 ;;
    esac
    exit 1 ;;
esac
case ",${TEST_INSTALLED:-}," in
  *,"$package",*) printf 'install ok installed\n' ;;
  *) exit 1 ;;
esac
EOF
cat > "$scratch/bin/dpkg-deb" <<'EOF'
#!/bin/sh
case "$3" in
  Package)
    if [ "${TEST_BAD_PACKAGE:-}" = "$(basename "$2" .deb)" ]; then
      printf 'unexpected\n'
    else
      basename "$2" .deb
    fi
    ;;
  Architecture) printf '%s\n' "${TEST_DEB_ARCH:-amd64}" ;;
  *) exit 2 ;;
esac
EOF
cat > "$scratch/bin/install" <<'EOF'
#!/bin/sh
mode=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    -D) mode=copy; shift ;;
    -d) mode=directory; shift ;;
    -m) shift 2 ;;
    -*) shift ;;
    *) break ;;
  esac
done
if [ "$mode" = directory ]; then
  for destination in "$@"; do
    case "$destination" in "$HOME"/*|"$TEST_SYSTEM_ROOT"/*) ;; *) exit 97 ;; esac
  done
  mkdir -p "$@"
else
  source=$1
  destination=$2
  case "$destination" in "$HOME"/*|"$TEST_SYSTEM_ROOT"/*) ;; *) exit 97 ;; esac
  mkdir -p "$(dirname "$destination")"
  cp "$source" "$destination"
  chmod 755 "$destination"
fi
EOF
for command in apt apt-get brew; do
  cat > "$scratch/bin/$command" <<'EOF'
#!/bin/sh
printf 'BLOCKED %s %s\n' "$(basename "$0")" "$*" >> "$TEST_CALLS"
exit 97
EOF
done
cat > "$scratch/bin/snap" <<'EOF'
#!/bin/sh
if [ "$1" = list ]; then
  if [ "$#" -eq 1 ]; then
    [ "${TEST_SNAPD_AVAILABLE:-1}" = 1 ]
  else
    case ",${TEST_SNAP_INSTALLED:-}," in
      *,"$2",*) exit 0 ;;
      *) exit 1 ;;
    esac
  fi
fi
EOF
cat > "$scratch/bin/sudo" <<'EOF'
#!/bin/sh
printf 'sudo %s\n' "$*" >> "$TEST_CALLS"
case "$*" in
  *"${TEST_FAIL_COMMAND:-__no_failure__}"*) exit 88 ;;
esac
case "$*" in
  "snap refresh ${TEST_SNAP_RUNNING:-__none__}")
    printf 'error: cannot refresh "%s": snap "%s" has running apps (%s), pids: 1\n' \
      "$TEST_SNAP_RUNNING" "$TEST_SNAP_RUNNING" "$TEST_SNAP_RUNNING"
    exit 1 ;;
esac
if [ "${TEST_SIMULATE_CHROME:-0}" = 1 ]; then
  if [ "$1" = install ]; then
    "$@"
  elif [ "$*" = "apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends google-chrome-stable" ]; then
    source="$TEST_SYSTEM_ROOT/etc/apt/sources.list.d/google-chrome.sources"
    key="$TEST_SYSTEM_ROOT/usr/share/keyrings/google-chrome.gpg"
    cat > "$source" <<CHROME_SOURCE
### THIS FILE IS AUTOMATICALLY CONFIGURED ###
# Changes to this file will not be preserved.
# This file will not be recreated if removed.
X-Repolib-Name: Google Chrome
Types: deb
URIs: https://dl.google.com/linux/chrome-stable/deb/
Suites: stable
Components: main
Architectures: $TEST_ARCH
Signed-By: $key
CHROME_SOURCE
    printf 'synthetic Google package key with updated subkeys\n' > "$key"
    rm -f "$TEST_SYSTEM_ROOT/etc/apt/sources.list.d/google-chrome.list"
  fi
fi
exit 0
EOF
cat > "$scratch/bin/curl" <<'EOF'
#!/bin/sh
url=""
output=""
head_only=0
while [ "$#" -gt 0 ]; do
  case "$1" in
    -o) output=$2; shift 2 ;;
    -sI) head_only=1; shift ;;
    http*) url=$1; shift ;;
    *) shift ;;
  esac
done
# A header-only request (used to read the latest version) downloads nothing.
if [ "$head_only" = 1 ]; then
  printf 'curl-head %s\n' "$url" >> "$TEST_CALLS"
  case "$url" in
    *zoom.us/client/latest*) printf '%s' "${TEST_ZOOM_REDIRECT:-}" ;;
    *github/app/releases/latest*) printf '%s' "${TEST_COPILOT_REDIRECT:-}" ;;
  esac
  exit 0
fi
printf 'curl %s\n' "$url" >> "$TEST_CALLS"
[ -n "$output" ] || exit 2
case "$output" in "$TEST_FIXTURE_ROOT"/*) ;; *) exit 97 ;; esac
case "$url" in *"${TEST_FAIL_DOWNLOAD:-__no_failure__}"*) exit 88 ;; esac
case "$url" in
  *claude-desktop/key.asc) printf 'CLAUDE KEY\n' > "$output" ;;
  https://dl.google.com/linux/linux_signing_key.pub) printf 'GOOGLE KEY\n' > "$output" ;;
  *updates.signal.org/desktop/apt/keys.asc) printf 'SIGNAL KEY\n' > "$output" ;;
  *signal-desktop.sources)
    cat > "$output" <<'SIGNAL_SOURCE'
Types: deb
URIs: https://updates.signal.org/desktop/apt
Suites: xenial
Components: main
Architectures: amd64
SIGNAL_SOURCE
    printf 'Signed-By: %s/usr/share/keyrings/signal-desktop-keyring.gpg\n' \
      "$TEST_SYSTEM_ROOT" >> "$output"
    ;;
  *noble.noarmor.gpg) printf 'TAILSCALE KEY\n' > "$output" ;;
  *noble.tailscale-keyring.list)
    printf '# Tailscale packages for ubuntu noble\ndeb [signed-by=%s/usr/share/keyrings/tailscale-archive-keyring.gpg] https://pkgs.tailscale.com/stable/ubuntu noble main\n' \
      "$TEST_SYSTEM_ROOT" > "$output"
    ;;
  *github/app/releases/latest/download/GitHub-Copilot-linux-*.deb)
    printf 'synthetic Copilot package\n' > "$output"
    ;;
  https://zoom.us/client/latest/zoom_amd64.deb|https://discord.com/api/download*)
    printf 'synthetic vendor package\n' > "$output"
    ;;
  *api.github.com/repos/obsidianmd/obsidian-releases/releases/latest)
    version="${TEST_OBSIDIAN_VERSION:-1.0.0}"
    host="${TEST_OBSIDIAN_HOST:-github.com}"
    printf '{"tag_name":"v%s","assets":[{"name":"Obsidian-%s.AppImage","browser_download_url":"https://%s/obsidianmd/obsidian-releases/releases/download/v%s/Obsidian-%s.AppImage"},{"name":"Obsidian-%s-arm64.AppImage","browser_download_url":"https://%s/obsidianmd/obsidian-releases/releases/download/v%s/Obsidian-%s-arm64.AppImage"}]}\n' \
      "$version" "$version" "$host" "$version" "$version" \
      "$version" "$host" "$version" "$version" > "$output"
    ;;
  https://github.com/obsidianmd/obsidian-releases/releases/download/*AppImage)
    printf 'synthetic Obsidian %s AppImage\n' "${TEST_OBSIDIAN_VERSION:-1.0.0}" > "$output"
    ;;
  *) echo "Unexpected download URL" >&2; exit 2 ;;
esac
EOF
cat > "$scratch/bin/gpg" <<'EOF'
#!/bin/sh
case " $* " in
  *" --show-keys "*)
    for arg in "$@"; do key_file=$arg; done
    case "$key_file" in
      *Claude*) fingerprint=31DDDE24DDFAB679F42D7BD2BAA929FF1A7ECACE ;;
      *Signal*) fingerprint=DBA36B5181D0C816F630E889D980A17457F6FB06 ;;
      *Tailscale*) fingerprint=2596A99EAAB33821893C0A79458CA832957F5868 ;;
      *google-chrome.gpg) fingerprint="${TEST_EXISTING_GOOGLE_FINGERPRINT:-EB4C1BFD4F042F6DDDCCEC917721F63BD38B4796}" ;;
      *Google*) fingerprint="${TEST_GOOGLE_FINGERPRINT:-EB4C1BFD4F042F6DDDCCEC917721F63BD38B4796}" ;;
      *) exit 2 ;;
    esac
    printf 'pub:::::::::\nfpr:::::::::%s:\n' "$fingerprint"
    ;;
  *)
    output=""
    while [ "$#" -gt 0 ]; do
      case "$1" in
        --output) output=$2; shift 2 ;;
        *) shift ;;
      esac
    done
    case "$output" in "$TEST_FIXTURE_ROOT"/*) ;; *) exit 97 ;; esac
    printf 'synthetic binary key\n' > "$output"
    ;;
esac
EOF
chmod +x "$scratch/bin/"*
export HOME="$scratch/home"
export PATH="$scratch/bin:/usr/bin:/bin"
export TEST_CALLS="$scratch/calls"
export TEST_GUARD_CALLS="$scratch/guard-calls"
export TEST_SYSTEM_ROOT="$scratch/system"
export TEST_FIXTURE_ROOT="$scratch/fixture"
export DESKTOP_APPS_SYSTEM_ROOT="$scratch/system"
export DESKTOP_APPS_OS_RELEASE="$scratch/ubuntu-release"
export DISPLAY=:99 WAYLAND_DISPLAY=
export TEST_ARCH=amd64 TEST_INSTALLED='' TEST_SNAP_INSTALLED='' TEST_SNAPD_AVAILABLE=1

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_contains() { grep -qF "$2" "$1" || fail "expected $2"; }
assert_absent() { ! grep -qF "$2" "$1" || fail "unexpected $2"; }
assert_obsidian_attempted() {
  grep -qF "Obsidian-1.0.0.AppImage" "$TEST_CALLS" ||
    grep -qF "Obsidian is already up to date" "$scratch/out" ||
    fail "Obsidian was not attempted"
}
for command in sudo apt apt-get snap brew curl gpg install dpkg dpkg-query dpkg-deb uname; do
  resolved="$(command -v "$command")"
  case "$resolved" in "$scratch/bin/"*) ;; *) fail "$command is not isolated by a test stub" ;; esac
done

# A failed worktree guard must stop the installer on either platform.
for os in Linux Darwin; do
  : > "$TEST_GUARD_CALLS"
  : > "$TEST_CALLS"
  if TEST_OS="$os" TEST_FAIL_WORKTREE_GUARD=1 \
    "$scratch/fixture/scripts/desktop-apps.sh" install > "$scratch/out" 2>&1; then
    fail "desktop app install continued after the worktree guard failed on $os"
  fi
  assert_contains "$scratch/out" "worktree guard failed"
  printf 'guard %s\n' "$os" > "$scratch/expected-guard"
  diff -u "$scratch/expected-guard" "$TEST_GUARD_CALLS" ||
    fail "worktree guard was not called on $os"
  [[ ! -s "$TEST_CALLS" ]] || fail "installer ran after the $os worktree guard failed"
done

# Dry runs identify architecture-specific packages and never reach wrappers.
: > "$TEST_GUARD_CALLS"
TEST_FAIL_WORKTREE_GUARD=1 "$scratch/fixture/scripts/desktop-apps.sh" install --dry-run > "$scratch/out" 2>&1 ||
  fail "amd64 dry run failed"
assert_contains "$scratch/out" "GitHub-Copilot-linux-x64.deb"
assert_contains "$scratch/out" "Obsidian x64 AppImage"
assert_contains "$scratch/out" "snap install slack"
assert_contains "$scratch/out" "zoom_amd64.deb"
assert_contains "$scratch/out" "discord.com/api/download"
assert_contains "$scratch/out" "google-chrome-stable"
assert_contains "$scratch/out" "apt-get -o DPkg::Lock::Timeout=600 install -y rpi-imager"
assert_contains "$scratch/out" "apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends qgis"
[[ ! -s "$TEST_GUARD_CALLS" ]] || fail "dry run called the worktree guard"
[[ ! -s "$TEST_CALLS" ]] || fail "dry run called package or network tools"

export TEST_ARCH=arm64
"$scratch/fixture/scripts/desktop-apps.sh" install --dry-run > "$scratch/out" 2>&1 ||
  fail "arm64 dry run failed"
assert_contains "$scratch/out" "GitHub-Copilot-linux-arm64.deb"
assert_contains "$scratch/out" "Obsidian arm64 AppImage"
assert_contains "$scratch/out" "Claude Desktop"
assert_contains "$scratch/out" "Signal's documented Ubuntu apt repository supports amd64 only"
assert_contains "$scratch/out" "snap install firefox"
assert_absent "$scratch/out" "snap install slack"
assert_absent "$scratch/out" "snap install telegram-desktop"
assert_contains "$scratch/out" "Zoom and Discord"
assert_contains "$scratch/out" "google-chrome-stable"
assert_contains "$scratch/out" "apt-get -o DPkg::Lock::Timeout=600 install -y rpi-imager"
assert_contains "$scratch/out" "apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends qgis"
assert_absent "$scratch/out" "zoom_amd64.deb"
assert_absent "$scratch/out" "discord.com/api/download"

# Architectures outside the supported set must not select these packages.
TEST_ARCH=riscv64 "$scratch/fixture/scripts/desktop-apps.sh" update --dry-run > "$scratch/out" 2>&1 ||
  fail "unsupported architecture dry run failed"
assert_contains "$scratch/out" "Zoom, Discord, Google Chrome, Raspberry Pi Imager and QGIS"
assert_absent "$scratch/out" "google-chrome-stable"
assert_absent "$scratch/out" "rpi-imager"
assert_absent "$scratch/out" "apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends qgis"
assert_absent "$scratch/out" "zoom_amd64.deb"
assert_absent "$scratch/out" "discord.com/api/download"

# Headless setup explicitly leaves desktop apps alone and performs no installs.
unset DISPLAY WAYLAND_DISPLAY
: > "$TEST_CALLS"
"$scratch/fixture/scripts/desktop-apps.sh" install > "$scratch/out" 2>&1 ||
  fail "headless app setup failed"
assert_contains "$scratch/out" "No graphical session detected"
assert_contains "$scratch/out" "Tailscale"
assert_contains "$scratch/out" "QGIS"
[[ ! -s "$TEST_CALLS" ]] || fail "headless setup attempted app changes"
export DISPLAY=:99 WAYLAND_DISPLAY=

# Firefox's official Snap is selected on arm64, without selecting Slack or
# Telegram's amd64-only packages.
arm_home="$scratch/arm-home"
mkdir -p "$arm_home"
export HOME="$arm_home" TEST_ARCH=arm64 TEST_SNAP_INSTALLED=
: > "$TEST_CALLS"
"$scratch/fixture/scripts/desktop-apps.sh" install > "$scratch/out" 2>&1 ||
  { cat "$scratch/out" >&2; fail "arm64 fixture app installation failed"; }
assert_contains "$TEST_CALLS" "sudo snap install firefox"
assert_absent "$TEST_CALLS" "sudo snap install slack"
assert_absent "$TEST_CALLS" "sudo snap install telegram-desktop"
assert_absent "$TEST_CALLS" "sudo apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends signal-desktop"
assert_contains "$TEST_CALLS" "sudo apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends google-chrome-stable"
assert_contains "$TEST_CALLS" "sudo apt-get -o DPkg::Lock::Timeout=600 install -y rpi-imager"
assert_contains "$TEST_CALLS" "sudo apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends qgis"
assert_absent "$TEST_CALLS" "zoom_amd64.deb"
assert_absent "$TEST_CALLS" "discord.com/api/download"

# Install with fake package tools. Verify all selected package sources and
# that the desktop setup never activates a Tailscale connection.
export HOME="$scratch/home" TEST_ARCH=amd64
: > "$TEST_CALLS"
"$scratch/fixture/scripts/desktop-apps.sh" install > "$scratch/out" 2>&1 ||
  { cat "$scratch/out" >&2; fail "fixture app installation failed"; }
for expected in \
  "sudo snap install slack" \
  "sudo snap install telegram-desktop" \
  "sudo snap install firefox" \
  "sudo apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends claude-desktop" \
  "sudo apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends signal-desktop" \
  "sudo apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends tailscale" \
  "sudo apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends google-chrome-stable" \
  "sudo apt-get -o DPkg::Lock::Timeout=600 install -y rpi-imager" \
  "sudo apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends qgis" \
  "https://zoom.us/client/latest/zoom_amd64.deb" \
  "https://discord.com/api/download?platform=linux&format=deb" \
  "GitHub-Copilot-linux-x64.deb" \
  "Obsidian-1.0.0.AppImage"; do
  assert_contains "$TEST_CALLS" "$expected"
done
assert_absent "$TEST_CALLS" "tailscale up"
launcher="$HOME/.local/share/applications/obsidian.desktop"
marker="$HOME/.local/share/dotfiles-desktop-apps/obsidian/.managed-by-dotfiles-desktop-apps"
assert_contains "$launcher" "# Managed by desktop-apps.sh for Obsidian."
assert_contains "$launcher" "Exec=\"$HOME/.local/share/dotfiles-desktop-apps/obsidian/Obsidian.AppImage\" %U"
[[ -f "$marker" ]] || fail "Obsidian managed-app marker was not created"
[[ -x "$HOME/.local/share/dotfiles-desktop-apps/obsidian/Obsidian.AppImage" ]] ||
  fail "Obsidian AppImage was not installed"
assert_contains "$HOME/.local/share/dotfiles-desktop-apps/obsidian/Obsidian.AppImage" \
  "synthetic Obsidian 1.0.0 AppImage"

# Updates replace only the marked app binary and retain its owned launcher.
export TEST_OBSIDIAN_VERSION=2.0.0
: > "$TEST_CALLS"
"$scratch/fixture/scripts/desktop-apps.sh" update > "$scratch/out" 2>&1 ||
  fail "managed Obsidian update failed"
assert_contains "$TEST_CALLS" "zoom_amd64.deb"
assert_contains "$TEST_CALLS" "discord.com/api/download"
assert_contains "$TEST_CALLS" "sudo apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends google-chrome-stable"
assert_contains "$TEST_CALLS" "sudo apt-get -o DPkg::Lock::Timeout=600 install -y rpi-imager"
assert_contains "$TEST_CALLS" "sudo apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends qgis"
assert_contains "$TEST_CALLS" "https://github.com/obsidianmd/obsidian-releases/releases/download/v2.0.0/Obsidian-2.0.0.AppImage"
assert_contains "$HOME/.local/share/dotfiles-desktop-apps/obsidian/Obsidian.AppImage" \
  "synthetic Obsidian 2.0.0 AppImage"
assert_contains "$launcher" "Name=Obsidian"

# Unmarked app folders and desktop launchers are preserved and refused.
app_conflict_home="$scratch/home-app-conflict"
mkdir -p "$app_conflict_home/.local/share/dotfiles-desktop-apps/obsidian"
printf 'user app data\n' > "$app_conflict_home/.local/share/dotfiles-desktop-apps/obsidian/Obsidian.AppImage"
export HOME="$app_conflict_home"
: > "$TEST_CALLS"
if "$scratch/fixture/scripts/desktop-apps.sh" install > "$scratch/out" 2>&1; then
  fail "an unmarked Obsidian app directory was overwritten"
fi
assert_contains "$scratch/out" "is not marked as managed"
assert_contains "$HOME/.local/share/dotfiles-desktop-apps/obsidian/Obsidian.AppImage" "user app data"
assert_absent "$TEST_CALLS" "api.github.com/repos/obsidianmd/obsidian-releases"

launcher_conflict_home="$scratch/home-launcher-conflict"
mkdir -p "$launcher_conflict_home/.local/share/applications"
printf 'user launcher data\n' > "$launcher_conflict_home/.local/share/applications/obsidian.desktop"
export HOME="$launcher_conflict_home"
: > "$TEST_CALLS"
if "$scratch/fixture/scripts/desktop-apps.sh" install > "$scratch/out" 2>&1; then
  fail "an unmarked Obsidian launcher was overwritten"
fi
assert_contains "$scratch/out" "is not the launcher created by this setup"
assert_contains "$HOME/.local/share/applications/obsidian.desktop" "user launcher data"
assert_absent "$TEST_CALLS" "api.github.com/repos/obsidianmd/obsidian-releases"
export HOME="$scratch/home"

# A release API URL that points outside Obsidian's official release repository
# is rejected before that asset is fetched.
export TEST_OBSIDIAN_HOST=downloads.example
: > "$TEST_CALLS"
if "$scratch/fixture/scripts/desktop-apps.sh" update > "$scratch/out" 2>&1; then
  fail "an external Obsidian AppImage URL was accepted"
fi
assert_contains "$scratch/out" "no valid official x64 AppImage URL"
assert_absent "$TEST_CALLS" "https://downloads.example/"
unset TEST_OBSIDIAN_HOST TEST_OBSIDIAN_VERSION

# A stale apt index is never used for vendor apps; independent downloads still run.
: > "$TEST_CALLS"
if TEST_FAIL_COMMAND='apt-get update' "$scratch/fixture/scripts/desktop-apps.sh" update > "$scratch/out" 2>&1; then
  fail "apt update failure was reported as success"
fi
assert_contains "$scratch/out" "apt-get update failed; package installs were skipped"
for package in claude-desktop signal-desktop tailscale google-chrome-stable qgis; do
  assert_absent "$TEST_CALLS" "sudo apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends $package"
done
assert_absent "$TEST_CALLS" "GitHub-Copilot-linux-x64.deb"
assert_absent "$TEST_CALLS" "zoom_amd64.deb"
assert_absent "$TEST_CALLS" "discord.com/api/download"
assert_absent "$TEST_CALLS" "sudo apt-get -o DPkg::Lock::Timeout=600 install -y rpi-imager"
assert_obsidian_attempted

# QGIS install and update failures are reported without stopping other apps.
for mode in install update; do
  : > "$TEST_CALLS"
  if TEST_FAIL_COMMAND='apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends qgis' \
    "$scratch/fixture/scripts/desktop-apps.sh" "$mode" > "$scratch/out" 2>&1; then
    fail "QGIS $mode failure was reported as success"
  fi
  assert_contains "$scratch/out" "FAILED: QGIS: apt installation or update failed"
  assert_contains "$scratch/out" "Ubuntu Universe"
  assert_contains "$TEST_CALLS" "sudo apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends claude-desktop"
  assert_obsidian_attempted
done

# A wrong package architecture is refused and an apt package failure is reported.
: > "$TEST_CALLS"
if TEST_DEB_ARCH=arm64 TEST_FAIL_COMMAND=rpi-imager \
  "$scratch/fixture/scripts/desktop-apps.sh" update > "$scratch/out" 2>&1; then
  fail "incorrect architecture and apt install failure were ignored"
fi
assert_contains "$scratch/out" "FAILED: zoom: the downloaded package name or architecture"
assert_contains "$scratch/out" "FAILED: discord: the downloaded package name or architecture"
assert_contains "$scratch/out" "FAILED: rpi-imager"
assert_absent "$TEST_CALLS" "/zoom.deb"
assert_absent "$TEST_CALLS" "/discord.deb"
assert_contains "$TEST_CALLS" "sudo apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends google-chrome-stable"

# An unexpected existing apt source is preserved, and other apps continue.
claude_source="$TEST_SYSTEM_ROOT/etc/apt/sources.list.d/claude-desktop.sources"
mkdir -p "$(dirname "$claude_source")"
printf 'user-managed repository\n' > "$claude_source"
: > "$TEST_CALLS"
if "$scratch/fixture/scripts/desktop-apps.sh" install > "$scratch/out" 2>&1; then
  fail "a conflicting apt source was treated as safe"
fi
assert_contains "$scratch/out" "existing apt source differs"
assert_contains "$TEST_CALLS" "sudo apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends signal-desktop"
assert_absent "$TEST_CALLS" "claude-desktop-archive-keyring"
[[ "$(cat "$claude_source")" == "user-managed repository" ]] ||
  fail "the conflicting apt source was changed"
rm "$claude_source"

# Reject a wrong signing key, an unexpected package and a failed download
# while still attempting the remaining applications.
: > "$TEST_CALLS"
if TEST_GOOGLE_FINGERPRINT=BAD TEST_BAD_PACKAGE=zoom TEST_FAIL_DOWNLOAD=discord.com \
  "$scratch/fixture/scripts/desktop-apps.sh" update > "$scratch/out" 2>&1; then
  fail "invalid vendor downloads were reported as success"
fi
assert_contains "$scratch/out" "FAILED: Google Chrome: the downloaded signing key"
assert_contains "$scratch/out" "FAILED: zoom: the downloaded package name or architecture"
assert_contains "$scratch/out" "FAILED: discord: could not download"
assert_absent "$TEST_CALLS" "sudo apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends google-chrome-stable"
assert_absent "$TEST_CALLS" "/zoom.deb"
assert_contains "$TEST_CALLS" "sudo apt-get -o DPkg::Lock::Timeout=600 install -y rpi-imager"
assert_obsidian_attempted

# One app failure must not stop other installs; retrying the same command can
# then finish successfully.
: > "$TEST_CALLS"
if TEST_FAIL_COMMAND=telegram-desktop "$scratch/fixture/scripts/desktop-apps.sh" install > "$scratch/out" 2>&1; then
  fail "Snap installation failure was ignored"
fi
assert_contains "$scratch/out" "FAILED: telegram-desktop"
assert_contains "$TEST_CALLS" "sudo snap install firefox"
export TEST_SNAP_INSTALLED=slack,firefox
"$scratch/fixture/scripts/desktop-apps.sh" install > "$scratch/out" 2>&1 ||
  fail "retry after an app failure did not succeed"
assert_contains "$TEST_CALLS" "sudo snap install telegram-desktop"
assert_contains "$scratch/out" "Desktop app setup finished."

# Missing snapd is reported, but independently managed apt and direct-download
# apps are still attempted. When snapd becomes available, make update refreshes
# installed snaps instead of trying to install them again.
export TEST_SNAPD_AVAILABLE=0 TEST_SNAP_INSTALLED=
if "$scratch/fixture/scripts/desktop-apps.sh" update > "$scratch/out" 2>&1; then
  fail "missing snapd was reported as success"
fi
assert_contains "$scratch/out" "snapd is unavailable"
assert_contains "$TEST_CALLS" "sudo apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends claude-desktop"
export TEST_SNAPD_AVAILABLE=1 TEST_SNAP_INSTALLED=slack,telegram-desktop,firefox
: > "$TEST_CALLS"
"$scratch/fixture/scripts/desktop-apps.sh" update > "$scratch/out" 2>&1 ||
  fail "update with available snapd failed"
for app in slack telegram-desktop firefox; do
  assert_contains "$TEST_CALLS" "sudo snap refresh $app"
done
assert_contains "$TEST_CALLS" "sudo apt-get update"
assert_contains "$TEST_CALLS" "sudo apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends $scratch/fixture/.desktop-apps-work"

# Mimic Google's post-install script: it replaces its deb822 source and key,
# and removes the old list it recognizes. Repeated updates must accept its key.
chrome_system="$scratch/chrome-system"
mkdir -p "$chrome_system/etc/apt/sources.list.d" "$scratch/chrome-home"
export HOME="$scratch/chrome-home" TEST_SYSTEM_ROOT="$chrome_system"
export DESKTOP_APPS_SYSTEM_ROOT="$chrome_system" TEST_SIMULATE_CHROME=1
export TEST_INSTALLED='' TEST_ARCH=amd64
legacy="$chrome_system/etc/apt/sources.list.d/google-chrome.list"
chrome_source="$chrome_system/etc/apt/sources.list.d/google-chrome.sources"
chrome_key="$chrome_system/usr/share/keyrings/google-chrome.gpg"
printf 'deb [arch=amd64,arm64 signed-by=%s/usr/share/keyrings/google-chrome-keyring.asc] https://dl.google.com/linux/chrome/deb/ stable main\n' \
  "$chrome_system" > "$legacy"
: > "$TEST_CALLS"
"$scratch/fixture/scripts/desktop-apps.sh" install > "$scratch/out" 2>&1 ||
  { cat "$scratch/out" >&2; fail "Chrome initial installation failed"; }
[[ ! -e $legacy ]] || fail "Google package fixture did not remove the legacy list"
assert_contains "$chrome_source" "URIs: https://dl.google.com/linux/chrome-stable/deb/"
assert_contains "$chrome_source" "Signed-By: $chrome_key"
assert_contains "$chrome_key" "updated subkeys"
export TEST_INSTALLED=google-chrome-stable,zoom,discord,qgis
: > "$TEST_CALLS"
"$scratch/fixture/scripts/desktop-apps.sh" install > "$scratch/out" 2>&1 ||
  fail "repeat install with installed Chrome, Zoom and Discord failed"
assert_absent "$TEST_CALLS" "zoom_amd64.deb"
assert_absent "$TEST_CALLS" "discord.com/api/download"
assert_absent "$TEST_CALLS" "sudo apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends google-chrome-stable"
assert_absent "$TEST_CALLS" "sudo apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends qgis"
assert_contains "$scratch/out" "QGIS is already installed."
assert_contains "$scratch/out" "zoom is already installed"
assert_contains "$scratch/out" "discord is already installed"
export TEST_INSTALLED=google-chrome-stable,zoom
: > "$TEST_CALLS"
"$scratch/fixture/scripts/desktop-apps.sh" install > "$scratch/out" 2>&1 ||
  fail "partial Zoom and Discord installation failed"
assert_absent "$TEST_CALLS" "zoom_amd64.deb"
assert_contains "$TEST_CALLS" "discord.com/api/download"
export TEST_INSTALLED=google-chrome-stable,zoom,discord,qgis
for iteration in 1 2; do
  : > "$TEST_CALLS"
  "$scratch/fixture/scripts/desktop-apps.sh" update > "$scratch/out" 2>&1 ||
    { cat "$scratch/out" >&2; fail "Chrome repeat update $iteration failed"; }
  assert_contains "$TEST_CALLS" "sudo apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends google-chrome-stable"
  assert_contains "$TEST_CALLS" "sudo apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends qgis"
  assert_contains "$TEST_CALLS" "zoom_amd64.deb"
  assert_contains "$TEST_CALLS" "discord.com/api/download"
  assert_contains "$chrome_key" "updated subkeys"
done

# Preserve unrelated legacy and deb822 files, and reject another definition
# of the stable repository before adding a conflicting Signed-By setting.
printf 'deb https://unrelated.invalid/ stable main\n' > "$legacy"
: > "$TEST_CALLS"
if "$scratch/fixture/scripts/desktop-apps.sh" update > "$scratch/out" 2>&1; then
  fail "unrelated Chrome legacy list was accepted"
fi
assert_contains "$scratch/out" "existing google-chrome.list needs manual review"
assert_contains "$legacy" "unrelated.invalid"
assert_absent "$TEST_CALLS" "sudo apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends google-chrome-stable"
rm "$legacy"
printf 'user-managed source\n' > "$chrome_source"
: > "$TEST_CALLS"
if "$scratch/fixture/scripts/desktop-apps.sh" update > "$scratch/out" 2>&1; then
  fail "unrelated Chrome deb822 source was accepted"
fi
assert_contains "$scratch/out" "existing apt source differs"
assert_contains "$chrome_source" "user-managed source"
assert_absent "$TEST_CALLS" "sudo apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends google-chrome-stable"
rm "$chrome_source"
printf 'deb [signed-by=/different.gpg] https://dl.google.com/linux/chrome-stable/deb/ stable main\n' \
  > "$chrome_system/etc/apt/sources.list.d/other.list"
: > "$TEST_CALLS"
if "$scratch/fixture/scripts/desktop-apps.sh" update > "$scratch/out" 2>&1; then
  fail "a competing Chrome source was accepted"
fi
assert_contains "$scratch/out" "another apt source references Chrome"
[[ ! -e $chrome_source ]] || fail "a conflicting Chrome source was added"
assert_absent "$TEST_CALLS" "sudo apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends google-chrome-stable"
rm "$chrome_system/etc/apt/sources.list.d/other.list"
mkdir -p "$chrome_system/etc/apt/trusted.gpg.d"
legacy_key="$chrome_system/etc/apt/trusted.gpg.d/google-chrome.gpg"
printf 'user-managed trusted key\n' > "$legacy_key"
: > "$TEST_CALLS"
if "$scratch/fixture/scripts/desktop-apps.sh" update > "$scratch/out" 2>&1; then
  fail "a user-managed legacy trusted key was accepted"
fi
assert_contains "$scratch/out" "existing legacy trusted key needs manual review"
assert_contains "$legacy_key" "user-managed trusted key"
assert_absent "$TEST_CALLS" "sudo apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends google-chrome-stable"
rm "$legacy_key"
if TEST_EXISTING_GOOGLE_FINGERPRINT=BAD \
  "$scratch/fixture/scripts/desktop-apps.sh" update > "$scratch/out" 2>&1; then
  fail "an unexpected existing Chrome signing key was accepted"
fi
assert_contains "$scratch/out" "existing repository key differs"
assert_contains "$chrome_key" "updated subkeys"
rm -rf "$chrome_system"
mkdir -p "$chrome_system"
export TEST_ARCH=arm64 TEST_INSTALLED=''
"$scratch/fixture/scripts/desktop-apps.sh" install > "$scratch/out" 2>&1 ||
  { cat "$scratch/out" >&2; fail "arm64 Chrome initial installation failed"; }
assert_contains "$chrome_source" "Architectures: arm64"
export TEST_INSTALLED=google-chrome-stable
"$scratch/fixture/scripts/desktop-apps.sh" update > "$scratch/out" 2>&1 ||
  { cat "$scratch/out" >&2; fail "arm64 Chrome repeat update failed"; }
# Zoom, the Copilot app and Obsidian are not downloaded again when the latest
# version is already installed. A newer version, or a version that cannot be
# read, still downloads.
previous_arch=$TEST_ARCH previous_installed=$TEST_INSTALLED
previous_system=$TEST_SYSTEM_ROOT previous_obsidian=${TEST_OBSIDIAN_VERSION:-}
fresh_system="$scratch/current-versions-system"
mkdir -p "$fresh_system/etc/apt/sources.list.d"
export TEST_SYSTEM_ROOT="$fresh_system" DESKTOP_APPS_SYSTEM_ROOT="$fresh_system"
export TEST_ARCH=amd64
export TEST_INSTALLED=zoom TEST_ZOOM_VERSION=7.2.5.6661 TEST_GITHUB_VERSION=1.6.2
export TEST_ZOOM_REDIRECT=https://cdn.zoom.us/prod/7.2.5.6661/zoom_amd64.deb
export TEST_COPILOT_REDIRECT=https://github.com/github/app/releases/download/v1.6.2/GitHub-Copilot-linux-x64.deb
export TEST_OBSIDIAN_VERSION=1.0.0
: > "$TEST_CALLS"
"$scratch/fixture/scripts/desktop-apps.sh" update > "$scratch/out" 2>&1 ||
  { cat "$scratch/out" >&2; fail "update with current versions failed"; }
assert_contains "$scratch/out" "zoom is already up to date."
assert_contains "$scratch/out" "GitHub Copilot app is already up to date."
assert_contains "$scratch/out" "Obsidian is already up to date (1.0.0)."
assert_absent "$TEST_CALLS" "curl https://zoom.us/client/latest/zoom_amd64.deb"
assert_absent "$TEST_CALLS" "GitHub-Copilot-linux-x64.deb -o"
assert_absent "$TEST_CALLS" "Obsidian-1.0.0.AppImage"
assert_contains "$TEST_CALLS" "curl-head https://zoom.us/client/latest/zoom_amd64.deb"

# A newer Zoom, a newer Copilot app and a newer Obsidian download again.
export TEST_ZOOM_VERSION=6.0.0.1 TEST_GITHUB_VERSION=1.0.0 TEST_OBSIDIAN_VERSION=3.0.0
: > "$TEST_CALLS"
"$scratch/fixture/scripts/desktop-apps.sh" update > "$scratch/out" 2>&1 ||
  { cat "$scratch/out" >&2; fail "update with newer versions failed"; }
assert_contains "$TEST_CALLS" "curl https://zoom.us/client/latest/zoom_amd64.deb"
assert_contains "$TEST_CALLS" "GitHub-Copilot-linux-x64.deb"
assert_contains "$TEST_CALLS" "Obsidian-3.0.0.AppImage"
assert_contains "$HOME/.local/share/dotfiles-desktop-apps/obsidian/.installed-version" "3.0.0"

# When the version cannot be read, the download still happens.
unset TEST_ZOOM_REDIRECT TEST_COPILOT_REDIRECT
: > "$TEST_CALLS"
"$scratch/fixture/scripts/desktop-apps.sh" update > "$scratch/out" 2>&1 ||
  { cat "$scratch/out" >&2; fail "update with unreadable versions failed"; }
assert_contains "$TEST_CALLS" "curl https://zoom.us/client/latest/zoom_amd64.deb"
assert_contains "$TEST_CALLS" "GitHub-Copilot-linux-x64.deb"
unset TEST_ZOOM_VERSION TEST_GITHUB_VERSION
export TEST_ARCH=$previous_arch TEST_INSTALLED=$previous_installed TEST_OBSIDIAN_VERSION=$previous_obsidian
export TEST_SYSTEM_ROOT="$previous_system" DESKTOP_APPS_SYSTEM_ROOT="$previous_system"
rm -rf "$fresh_system"

# A Snap app that is running (Firefox usually is) cannot be refreshed now. That
# is a note, not a failure; any other refresh error still fails.
export TEST_SNAP_INSTALLED=firefox TEST_SNAP_RUNNING=firefox
: > "$TEST_CALLS"
"$scratch/fixture/scripts/desktop-apps.sh" update > "$scratch/out" 2>&1 ||
  { cat "$scratch/out" >&2; fail "a running Snap app was treated as a failure"; }
assert_contains "$scratch/out" "has running apps"
assert_contains "$scratch/out" "MANUAL: firefox: it is running"
assert_absent "$scratch/out" "FAILED: firefox"
unset TEST_SNAP_RUNNING
if TEST_FAIL_COMMAND='snap refresh firefox' "$scratch/fixture/scripts/desktop-apps.sh" update > "$scratch/out" 2>&1; then
  fail "a real Snap refresh error was ignored"
fi
assert_contains "$scratch/out" "FAILED: firefox: Snap refresh failed"
export TEST_SNAP_INSTALLED=''

# An Ubuntu release upgrade switches third-party apt sources off. A switched-off
# source for the vendor's own address is saved and refreshed; a file the user
# wrote, or one that is still switched on, is never replaced. (The sudo stand-in
# runs file installs for real in this mode, so the files can be checked.)
apt_system="$scratch/apt-system"
mkdir -p "$apt_system/etc/apt/sources.list.d" "$scratch/apt-home"
export HOME="$scratch/apt-home" TEST_SYSTEM_ROOT="$apt_system"
export DESKTOP_APPS_SYSTEM_ROOT="$apt_system" TEST_SIMULATE_CHROME=1
export TEST_INSTALLED='' TEST_ARCH=amd64
sources_dir="$apt_system/etc/apt/sources.list.d"

# A fresh install writes Claude Desktop and Tailscale in the .sources format.
: > "$TEST_CALLS"
"$scratch/fixture/scripts/desktop-apps.sh" install > "$scratch/out" 2>&1 ||
  { cat "$scratch/out" >&2; fail "fresh apt source install failed"; }
assert_contains "$sources_dir/claude-desktop.sources" "URIs: https://downloads.claude.ai/claude-desktop/apt/stable"
assert_contains "$sources_dir/claude-desktop.sources" "Signed-By: $apt_system/usr/share/keyrings/claude-desktop-archive-keyring.asc"
assert_contains "$sources_dir/tailscale.sources" "Suites: noble"
assert_contains "$sources_dir/tailscale.sources" "Signed-By: $apt_system/usr/share/keyrings/tailscale-archive-keyring.gpg"
[[ ! -e $sources_dir/tailscale.list && ! -e $sources_dir/claude-desktop.list ]] ||
  fail "a one-line .list file was written"

# Switched-off Signal and Tailscale sources (Tailscale's names an older release).
printf 'Types: deb\nURIs: https://updates.signal.org/desktop/apt\nSuites: xenial\nComponents: main\nSigned-By: /old.gpg\nEnabled: no\n' \
  > "$sources_dir/signal-desktop.sources"
printf 'Types: deb\nURIs: https://pkgs.tailscale.com/stable/ubuntu/\nSuites: questing\nComponents: main\nSigned-By: /old.gpg\nEnabled: no\n' \
  > "$sources_dir/tailscale.sources"
: > "$TEST_CALLS"
"$scratch/fixture/scripts/desktop-apps.sh" update > "$scratch/out" 2>&1 ||
  { cat "$scratch/out" >&2; fail "refreshing switched-off sources failed"; }
assert_contains "$scratch/out" "saved a copy"
assert_absent "$sources_dir/signal-desktop.sources" "Enabled"
assert_contains "$sources_dir/signal-desktop.sources" "Suites: xenial"
assert_absent "$sources_dir/tailscale.sources" "questing"
assert_contains "$sources_dir/tailscale.sources" "Suites: noble"
saved_copies=("$sources_dir"/*.save)
[[ ${#saved_copies[@]} -eq 2 ]] || fail "expected two saved copies, found ${#saved_copies[@]}"
grep -qF "Enabled: no" "$sources_dir"/tailscale.sources.*.save || fail "saved copy lost the old contents"
assert_contains "$TEST_CALLS" "sudo apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends signal-desktop"
assert_contains "$TEST_CALLS" "sudo apt-get -o DPkg::Lock::Timeout=600 install -y --no-install-recommends tailscale"

# A second run has nothing left to refresh and saves nothing more.
: > "$TEST_CALLS"
"$scratch/fixture/scripts/desktop-apps.sh" update > "$scratch/out" 2>&1 ||
  fail "repeat update after refreshing failed"
assert_absent "$scratch/out" "saved a copy"
saved_copies=("$sources_dir"/*.save)
[[ ${#saved_copies[@]} -eq 2 ]] || fail "a repeat run saved another copy"

# A switched-off file that is not this vendor's repository is not ours to replace.
printf 'Types: deb\nURIs: https://example.invalid/other\nSuites: stable\nEnabled: no\n' \
  > "$sources_dir/signal-desktop.sources"
: > "$TEST_CALLS"
if "$scratch/fixture/scripts/desktop-apps.sh" update > "$scratch/out" 2>&1; then
  fail "an unrelated switched-off file was replaced"
fi
assert_contains "$scratch/out" "existing apt source differs"
assert_contains "$sources_dir/signal-desktop.sources" "example.invalid"
# A source that is switched on but different is also kept.
printf 'Types: deb\nURIs: https://updates.signal.org/desktop/apt\nSuites: xenial\nSigned-By: /mine.gpg\n' \
  > "$sources_dir/signal-desktop.sources"
if "$scratch/fixture/scripts/desktop-apps.sh" update > "$scratch/out" 2>&1; then
  fail "an active, different source was replaced"
fi
assert_contains "$scratch/out" "existing apt source differs"
assert_contains "$sources_dir/signal-desktop.sources" "/mine.gpg"
rm "$sources_dir/signal-desktop.sources"

# An older one-line Tailscale file that is still active is left alone: a
# second file for the same repository would make apt warn about duplicates.
rm "$sources_dir/tailscale.sources"
printf 'deb [signed-by=%s/usr/share/keyrings/tailscale-archive-keyring.gpg] https://pkgs.tailscale.com/stable/ubuntu noble main\n' \
  "$apt_system" > "$sources_dir/tailscale.list"
"$scratch/fixture/scripts/desktop-apps.sh" update > "$scratch/out" 2>&1 || true
assert_contains "$scratch/out" "already set up in tailscale.list"
[[ ! -e $sources_dir/tailscale.sources ]] || fail "a duplicate Tailscale source was written"
rm -rf "$apt_system"
unset TEST_SIMULATE_CHROME
export HOME="$scratch/home" TEST_SYSTEM_ROOT="$scratch/system" TEST_INSTALLED='' TEST_ARCH=amd64
export DESKTOP_APPS_SYSTEM_ROOT="$scratch/system"

# The Make target must stop at the guard on both platform paths. These fixture
# commands record calls only; no package manager or app installer can run.
target_dir="$scratch/desktop-target"
mkdir -p "$target_dir/scripts"
cp "$repo/Makefile" "$target_dir/Makefile"
cat > "$target_dir/scripts/check-worktree.sh" <<'EOF'
#!/bin/sh
printf 'guard %s\n' "${TEST_OS:-Linux}" >> "$TEST_MAKE_CALLS"
echo "fixture guard refused" >&2
exit 31
EOF
cat > "$target_dir/scripts/desktop-apps.sh" <<'EOF'
#!/bin/sh
printf 'desktop-apps %s\n' "$*" >> "$TEST_MAKE_CALLS"
exit 0
EOF
chmod +x "$target_dir/scripts/"*.sh
export TEST_MAKE_CALLS="$scratch/desktop-target-calls"
for os in Darwin Linux; do
  : > "$TEST_MAKE_CALLS"
  : > "$TEST_CALLS"
  if TEST_OS="$os" PATH="$scratch/bin:/usr/bin:/bin" \
    make -C "$target_dir" desktop-apps > "$scratch/out" 2>&1; then
    fail "make desktop-apps continued after the guard failed on $os"
  fi
  printf 'guard %s\n' "$os" > "$scratch/expected-guard"
  diff -u "$scratch/expected-guard" "$TEST_MAKE_CALLS" ||
    fail "make desktop-apps ran a platform command after the guard failed on $os"
  [[ ! -s "$TEST_CALLS" ]] || fail "make desktop-apps ran an installer on $os"
done

# The Makefile update completes its core tools before reporting app failure.
update_dir="$scratch/update"
mkdir -p "$update_dir/bin" "$update_dir/scripts"
cp "$repo/Makefile" "$update_dir/Makefile"
cat > "$update_dir/bin/git" <<'EOF'
#!/bin/sh
printf 'git %s\n' "$*" >> "$TEST_UPDATE_CALLS"
EOF
cat > "$update_dir/bin/brew" <<'EOF'
#!/bin/sh
printf 'brew %s\n' "$*" >> "$TEST_UPDATE_CALLS"
EOF
cat > "$update_dir/bin/uname" <<'EOF'
#!/bin/sh
printf 'Linux\n'
EOF
for command in sudo apt apt-get snap curl; do
  cat > "$update_dir/bin/$command" <<'EOF'
#!/bin/sh
printf 'BLOCKED %s %s\n' "$(basename "$0")" "$*" >> "$TEST_UPDATE_CALLS"
exit 97
EOF
done
for script in check-worktree agent-cli deployment-tools install secrets desktop-apps; do
  case "$script" in install|secrets) directory="$update_dir" ;; *) directory="$update_dir/scripts" ;; esac
  cat > "$directory/$script.sh" <<'EOF'
#!/bin/sh
printf '%s' "$(basename "$0" .sh)" >> "$TEST_UPDATE_CALLS"
if [ "$#" -gt 0 ]; then printf ' %s' "$*" >> "$TEST_UPDATE_CALLS"; fi
printf '\n' >> "$TEST_UPDATE_CALLS"
[ "$(basename "$0")" != desktop-apps.sh ] || [ "${TEST_FAIL_UPDATE_APPS:-0}" = 0 ]
EOF
done
chmod +x "$update_dir/bin/"* "$update_dir/"*.sh "$update_dir/scripts/"*.sh
for command in git brew sudo apt apt-get snap curl uname; do
  resolved="$(PATH="$update_dir/bin:/usr/bin:/bin" command -v "$command")"
  case "$resolved" in "$update_dir/bin/"*) ;; *) fail "$command is not stubbed for Makefile fixture" ;; esac
done
export TEST_UPDATE_CALLS="$scratch/update-calls"
if TEST_FAIL_UPDATE_APPS=1 PATH="$update_dir/bin:/usr/bin:/bin" \
  make -C "$update_dir" update > "$scratch/out" 2>&1; then
  fail "make update ignored desktop app failure"
fi
cat > "$scratch/expected-update" <<'EOF'
check-worktree
git pull --ff-only
brew bundle --file=Brewfile
agent-cli update
deployment-tools
install
secrets list
desktop-apps update
EOF
diff -u "$scratch/expected-update" "$TEST_UPDATE_CALLS" ||
  fail "make update stopped before completing the core setup"

echo "Desktop app tests passed."
