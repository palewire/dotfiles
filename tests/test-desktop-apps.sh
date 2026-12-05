#!/usr/bin/env bash
# Exercise Ubuntu app selection with command stand-ins; never install packages.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$repo/tests/.desktop-apps-test-$$"
trap 'rm -rf "$scratch"' EXIT
mkdir -p "$scratch/bin" "$scratch/home" "$scratch/fixture" "$scratch/system"
cp "$repo/desktop-apps.sh" "$scratch/fixture/desktop-apps.sh"
cat > "$scratch/fixture/check-worktree.sh" <<'EOF'
#!/bin/sh
exit 0
EOF
chmod +x "$scratch/fixture/check-worktree.sh"
cat > "$scratch/ubuntu-release" <<'EOF'
ID=ubuntu
VERSION_ID="24.04"
VERSION_CODENAME=noble
EOF
cat > "$scratch/bin/uname" <<'EOF'
#!/bin/sh
printf 'Linux\n'
EOF
cat > "$scratch/bin/dpkg" <<'EOF'
#!/bin/sh
printf '%s\n' "$TEST_ARCH"
EOF
cat > "$scratch/bin/dpkg-query" <<'EOF'
#!/bin/sh
for arg in "$@"; do package=$arg; done
case ",${TEST_INSTALLED:-}," in
  *,"$package",*) printf 'install ok installed\n' ;;
  *) exit 1 ;;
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
  mkdir -p "$@"
else
  source=$1
  destination=$2
  mkdir -p "$(dirname "$destination")"
  cp "$source" "$destination"
  chmod 755 "$destination"
fi
EOF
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
exit 0
EOF
cat > "$scratch/bin/curl" <<'EOF'
#!/bin/sh
url=""
output=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    -o) output=$2; shift 2 ;;
    http*) url=$1; shift ;;
    *) shift ;;
  esac
done
printf 'curl %s\n' "$url" >> "$TEST_CALLS"
[ -n "$output" ] || exit 2
case "$url" in
  *claude-desktop/key.asc) printf 'CLAUDE KEY\n' > "$output" ;;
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
  *api.github.com/repos/obsidianmd/obsidian-releases/releases/latest)
    cat > "$output" <<'OBSIDIAN_JSON'
{"tag_name":"v1.0.0","assets":[{"name":"Obsidian-1.0.0.AppImage","browser_download_url":"https://github.com/obsidianmd/obsidian-releases/releases/download/v1.0.0/Obsidian-1.0.0.AppImage"},{"name":"Obsidian-1.0.0-arm64.AppImage","browser_download_url":"https://github.com/obsidianmd/obsidian-releases/releases/download/v1.0.0/Obsidian-1.0.0-arm64.AppImage"}]}
OBSIDIAN_JSON
    ;;
  *obsidian-releases/releases/download/*AppImage)
    printf 'synthetic Obsidian AppImage\n' > "$output"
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
    printf 'synthetic binary key\n' > "$output"
    ;;
esac
EOF
chmod +x "$scratch/bin/"*
export HOME="$scratch/home"
export PATH="$scratch/bin:/usr/bin:/bin"
export TEST_CALLS="$scratch/calls"
export TEST_SYSTEM_ROOT="$scratch/system"
export DESKTOP_APPS_SYSTEM_ROOT="$scratch/system"
export DESKTOP_APPS_OS_RELEASE="$scratch/ubuntu-release"
export DISPLAY=:99 WAYLAND_DISPLAY=
export TEST_ARCH=amd64 TEST_INSTALLED='' TEST_SNAP_INSTALLED='' TEST_SNAPD_AVAILABLE=1

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_contains() { grep -qF "$2" "$1" || fail "expected $2"; }
assert_absent() { ! grep -qF "$2" "$1" || fail "unexpected $2"; }

# Dry runs identify architecture-specific packages and never reach wrappers.
"$scratch/fixture/desktop-apps.sh" install --dry-run > "$scratch/out" 2>&1 ||
  fail "amd64 dry run failed"
assert_contains "$scratch/out" "GitHub-Copilot-linux-amd64.deb"
assert_contains "$scratch/out" "Obsidian x64 AppImage"
assert_contains "$scratch/out" "snap install slack"
[[ ! -e "$TEST_CALLS" ]] || fail "dry run called package or network tools"

export TEST_ARCH=arm64
"$scratch/fixture/desktop-apps.sh" install --dry-run > "$scratch/out" 2>&1 ||
  fail "arm64 dry run failed"
assert_contains "$scratch/out" "GitHub-Copilot-linux-arm64.deb"
assert_contains "$scratch/out" "Obsidian arm64 AppImage"
assert_contains "$scratch/out" "Claude Desktop"
assert_contains "$scratch/out" "Signal's documented Ubuntu apt repository supports amd64 only"
assert_absent "$scratch/out" "snap install"

# Headless setup explicitly leaves desktop apps alone and performs no installs.
unset DISPLAY WAYLAND_DISPLAY
: > "$TEST_CALLS"
"$scratch/fixture/desktop-apps.sh" install > "$scratch/out" 2>&1 ||
  fail "headless app setup failed"
assert_contains "$scratch/out" "No graphical session detected"
assert_contains "$scratch/out" "Tailscale"
[[ ! -s "$TEST_CALLS" ]] || fail "headless setup attempted app changes"
export DISPLAY=:99 WAYLAND_DISPLAY=

# Install with fake package tools. Verify all selected package sources and
# that the desktop setup never activates a Tailscale connection.
export TEST_ARCH=amd64
: > "$TEST_CALLS"
"$scratch/fixture/desktop-apps.sh" install > "$scratch/out" 2>&1 ||
  { cat "$scratch/out" >&2; fail "fixture app installation failed"; }
for expected in \
  "sudo snap install slack" \
  "sudo snap install telegram-desktop" \
  "sudo snap install firefox" \
  "sudo apt-get install -y --no-install-recommends claude-desktop" \
  "sudo apt-get install -y --no-install-recommends signal-desktop" \
  "sudo apt-get install -y --no-install-recommends tailscale" \
  "GitHub-Copilot-linux-amd64.deb" \
  "Obsidian-1.0.0.AppImage"; do
  assert_contains "$TEST_CALLS" "$expected"
done
assert_absent "$TEST_CALLS" "tailscale up"
[[ -L "$HOME/.local/bin/obsidian" ]] || fail "Obsidian command link was not created"
[[ -x "$HOME/.local/share/dotfiles-desktop-apps/obsidian/Obsidian.AppImage" ]] ||
  fail "Obsidian AppImage was not installed"

# An unexpected existing apt source is preserved, and other apps continue.
claude_source="$TEST_SYSTEM_ROOT/etc/apt/sources.list.d/claude-desktop.list"
mkdir -p "$(dirname "$claude_source")"
printf 'user-managed repository\n' > "$claude_source"
: > "$TEST_CALLS"
if "$scratch/fixture/desktop-apps.sh" install > "$scratch/out" 2>&1; then
  fail "a conflicting apt source was treated as safe"
fi
assert_contains "$scratch/out" "existing apt source differs"
assert_contains "$TEST_CALLS" "sudo apt-get install -y --no-install-recommends signal-desktop"
assert_absent "$TEST_CALLS" "claude-desktop-archive-keyring"
[[ "$(cat "$claude_source")" == "user-managed repository" ]] ||
  fail "the conflicting apt source was changed"
rm "$claude_source"

# One app failure must not stop other installs; retrying the same command can
# then finish successfully.
: > "$TEST_CALLS"
if TEST_FAIL_COMMAND=telegram-desktop "$scratch/fixture/desktop-apps.sh" install > "$scratch/out" 2>&1; then
  fail "Snap installation failure was ignored"
fi
assert_contains "$scratch/out" "FAILED: telegram-desktop"
assert_contains "$TEST_CALLS" "sudo snap install firefox"
export TEST_SNAP_INSTALLED=slack,firefox
"$scratch/fixture/desktop-apps.sh" install > "$scratch/out" 2>&1 ||
  fail "retry after an app failure did not succeed"
assert_contains "$TEST_CALLS" "sudo snap install telegram-desktop"
assert_contains "$scratch/out" "Desktop app setup finished."

# Missing snapd is reported, but independently managed apt and direct-download
# apps are still attempted. When snapd becomes available, make update refreshes
# installed snaps instead of trying to install them again.
export TEST_SNAPD_AVAILABLE=0 TEST_SNAP_INSTALLED=
if "$scratch/fixture/desktop-apps.sh" update > "$scratch/out" 2>&1; then
  fail "missing snapd was reported as success"
fi
assert_contains "$scratch/out" "snapd is unavailable"
assert_contains "$TEST_CALLS" "sudo apt-get install -y --no-install-recommends claude-desktop"
export TEST_SNAPD_AVAILABLE=1 TEST_SNAP_INSTALLED=slack,telegram-desktop,firefox
: > "$TEST_CALLS"
"$scratch/fixture/desktop-apps.sh" update > "$scratch/out" 2>&1 ||
  fail "update with available snapd failed"
for app in slack telegram-desktop firefox; do
  assert_contains "$TEST_CALLS" "sudo snap refresh $app"
done
assert_contains "$TEST_CALLS" "sudo apt-get update"
assert_contains "$TEST_CALLS" "sudo apt-get install -y --no-install-recommends $scratch/fixture/.desktop-apps-work"

# The Makefile update completes its core tools before reporting app failure.
update_dir="$scratch/update"
mkdir -p "$update_dir/bin"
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
for script in check-worktree agent-cli deployment-tools install secrets desktop-apps; do
  cat > "$update_dir/$script.sh" <<'EOF'
#!/bin/sh
printf '%s' "$(basename "$0" .sh)" >> "$TEST_UPDATE_CALLS"
if [ "$#" -gt 0 ]; then printf ' %s' "$*" >> "$TEST_UPDATE_CALLS"; fi
printf '\n' >> "$TEST_UPDATE_CALLS"
[ "$(basename "$0")" != desktop-apps.sh ] || [ "${TEST_FAIL_UPDATE_APPS:-0}" = 0 ]
EOF
done
chmod +x "$update_dir/bin/"* "$update_dir/"*.sh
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
