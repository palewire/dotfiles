#!/usr/bin/env bash
# Check the desktop key setup with stand-ins; it never touches real settings or /etc.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$repo/tests/.linux-keys-test-$$"
trap 'rm -rf "$scratch"' EXIT
mkdir -p "$scratch/bin" "$scratch/home" "$scratch/system/etc/keyd" "$scratch/fixture/scripts" "$scratch/fixture/linux" "$scratch/dconf"
cp "$repo/scripts/linux-keys.sh" "$scratch/fixture/scripts/"
script="$scratch/fixture/scripts/linux-keys.sh"

export HOME="$scratch/home" TEST_CALLS="$scratch/calls" TEST_DCONF="$scratch/dconf"
export LINUX_KEYS_SYSTEM_ROOT="$scratch/system" XDG_CURRENT_DESKTOP=ubuntu:GNOME
export PATH="$scratch/bin:/usr/bin:/bin"

cat > "$scratch/bin/uname" <<'STUB'
#!/bin/sh
printf '%s\n' "${TEST_OS:-Linux}"
STUB
# dconf: dump prints a saved file for the path; load keeps what it is given.
cat > "$scratch/bin/dconf" <<'STUB'
#!/bin/sh
case "$1" in
  dump)
    case "$2" in
      */media-keys/) cat "$TEST_DCONF/media-keys.dump" ;;
      */input-sources/) cat "$TEST_DCONF/input-sources.dump" ;;
    esac ;;
  load) printf 'dconf load %s\n' "$2" >> "$TEST_CALLS"; cat > "$TEST_DCONF/loaded" ;;
esac
STUB
cat > "$scratch/bin/sudo" <<'STUB'
#!/bin/sh
printf 'sudo %s\n' "$*" >> "$TEST_CALLS"
[ "$1" != install ] || "$@"
exit 0
STUB
# macOS's install has no -D, so copy files with a stand-in that works everywhere.
cat > "$scratch/bin/install" <<'STUB'
#!/bin/sh
while [ "$#" -gt 0 ]; do
  case "$1" in
    -D) shift ;;
    -m) shift 2 ;;
    *) break ;;
  esac
done
mkdir -p "$(dirname "$2")"
cp "$1" "$2"
STUB
cat > "$scratch/bin/dpkg" <<'STUB'
#!/bin/sh
[ "${TEST_KEYD_INSTALLED:-1}" = 1 ]
STUB
chmod +x "$scratch/bin/"*

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_contains() { grep -qF "$2" "$1" || fail "expected $2"; }
assert_absent() { ! grep -qF "$2" "$1" || fail "unexpected $2"; }

cat > "$TEST_DCONF/media-keys.dump" <<DUMP
[/]
play=['F9']
custom-keybindings=['/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/ask/']

[custom-keybindings/ask]
binding='<Super>k'
command='$HOME/Code/ask-kip/ask-kip.sh'
name='Ask Kip'
DUMP
cat > "$TEST_DCONF/input-sources.dump" <<'DUMP'
[/]
xkb-options=['compose:ralt']
DUMP
printf '[ids]\n*\n\n[main]\nrightmeta = f13\n' > "$scratch/system/etc/keyd/default.conf"

# capture saves this desktop's settings, with the home folder as a placeholder.
"$script" capture > "$scratch/out"
saved="$scratch/fixture/linux/gnome-keys.dconf"
assert_contains "$saved" "[org/gnome/settings-daemon/plugins/media-keys]"
assert_contains "$saved" "[org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/ask]"
assert_contains "$saved" "[org/gnome/desktop/input-sources]"
assert_contains "$saved" "command='__HOME__/Code/ask-kip/ask-kip.sh'"
assert_absent "$saved" "$HOME"
assert_contains "$scratch/fixture/linux/keyd.conf" "rightmeta = f13"

# Nothing to change when the desktop already matches.
: > "$TEST_CALLS"
"$script" > "$scratch/out"
assert_contains "$scratch/out" "GNOME keys are up to date."
assert_contains "$scratch/out" "keyd config is up to date."
[[ ! -s $TEST_CALLS ]] || fail "an up-to-date desktop ran commands: $(cat "$TEST_CALLS")"

# A changed GNOME setting is saved first, then replaced; __HOME__ becomes this home folder.
printf "[/]\nplay=['F1']\n" > "$TEST_DCONF/media-keys.dump"
: > "$TEST_CALLS"
"$script" > "$scratch/out"
assert_contains "$TEST_CALLS" "dconf load /"
assert_contains "$TEST_DCONF/loaded" "command='$HOME/Code/ask-kip/ask-kip.sh'"
assert_absent "$TEST_DCONF/loaded" "__HOME__"
backups=("$HOME"/.local/share/dotfiles-linux-keys/before-*.dconf)
[[ ${#backups[@]} -eq 1 ]] || fail "expected one saved copy of the old settings"
assert_contains "${backups[0]}" "play=['F1']"

# A dry run changes nothing.
: > "$TEST_CALLS"; rm -f "$TEST_DCONF/loaded"
"$script" --dry-run > "$scratch/out"
assert_contains "$scratch/out" "would save the current GNOME key settings"
[[ ! -s $TEST_CALLS && ! -e "$TEST_DCONF/loaded" ]] || fail "a dry run changed something"

# A different keyd config is saved, replaced, and the service restarted.
printf '[ids]\n*\n\n[main]\nrightmeta = f14\n' > "$scratch/system/etc/keyd/default.conf"
: > "$TEST_CALLS"
"$script" > "$scratch/out"
cmp -s "$scratch/fixture/linux/keyd.conf" "$scratch/system/etc/keyd/default.conf" || fail "keyd config was not installed"
assert_contains "$TEST_CALLS" "sudo systemctl restart keyd"
saved_keyd=("$scratch/system/etc/keyd/"default.conf.*.bak)
[[ ${#saved_keyd[@]} -eq 1 ]] || fail "expected one saved copy of the old keyd config"
assert_contains "${saved_keyd[0]}" "rightmeta = f14"

# keyd is installed first when the package is missing.
: > "$TEST_CALLS"
TEST_KEYD_INSTALLED=0 "$script" > "$scratch/out"
assert_contains "$TEST_CALLS" "sudo apt-get -o DPkg::Lock::Timeout=600 install -y keyd"

# Mac and non-GNOME systems are left alone.
: > "$TEST_CALLS"
TEST_OS=Darwin "$script" > "$scratch/out"
assert_contains "$scratch/out" "skipping on this system"
XDG_CURRENT_DESKTOP=KDE "$script" > "$scratch/out"
assert_contains "$scratch/out" "No GNOME desktop found"
[[ ! -s $TEST_CALLS ]] || fail "an unsupported system ran commands"

echo "Desktop key tests passed."
