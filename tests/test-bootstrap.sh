#!/usr/bin/env bash
# Exercise bootstrap ordering with local stand-ins, without installing anything.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$repo/tests/.bootstrap-test-$$"
trap 'rm -rf "$scratch"' EXIT
mkdir -p "$scratch/bin" "$scratch/home/.oh-my-zsh" "$scratch/fixture/scripts"
export HOME="$scratch/home" TEST_CALLS="$scratch/calls"
export PATH="$scratch/bin:/usr/bin:/bin"

# Point only the fixture's Homebrew discovery at our stand-in.
python3 - "$repo/bootstrap.sh" "$scratch/fixture/bootstrap.sh" "$scratch/bin/brew" <<'PY'
import sys
from pathlib import Path

source = Path(sys.argv[1]).read_text()
paths = "/opt/homebrew/bin/brew /usr/local/bin/brew /home/linuxbrew/.linuxbrew/bin/brew"
assert source.count(paths) == 2
Path(sys.argv[2]).write_text(source.replace(paths, sys.argv[3]))
PY

cat > "$scratch/bin/uname" <<'EOF'
#!/bin/sh
printf '%s\n' "$TEST_OS"
EOF
cat > "$scratch/bin/brew" <<'EOF'
#!/bin/sh
if [ "$1" = shellenv ]; then exit 0; fi
printf 'brew %s\n' "$*" >> "$TEST_CALLS"
case "$*" in
  *Brewfile.mac) [ "${TEST_FAIL_APPS:-0}" = 0 ] || exit 23 ;;
  *Brewfile) [ "${TEST_FAIL_TOOLS:-0}" = 0 ] || exit 24 ;;
esac
EOF
for command in xcode-select dpkg; do
  printf '#!/bin/sh\nexit 0\n' > "$scratch/bin/$command"
done
# sudo -v and sudo -n true are the unlock in bootstrap.sh; any other use is blocked.
cat > "$scratch/bin/sudo" <<'EOF'
#!/bin/sh
case "$*" in "-v"|"-n true") exit 0 ;; esac
printf 'blocked sudo\n' >> "$TEST_CALLS"
exit 97
EOF
for command in apt apt-get snap curl; do
  cat > "$scratch/bin/$command" <<'EOF'
#!/bin/sh
name=${0##*/}
printf 'blocked %s\n' "$name" >> "$TEST_CALLS"
exit 97
EOF
done
for script in check-worktree agent-cli deployment-tools; do
  cat > "$scratch/fixture/scripts/$script.sh" <<'EOF'
#!/bin/sh
printf '%s' "$(basename "$0" .sh)" >> "$TEST_CALLS"
if [ "$#" -gt 0 ]; then printf ' %s' "$*" >> "$TEST_CALLS"; fi
printf '\n' >> "$TEST_CALLS"
EOF
done
cat > "$scratch/fixture/scripts/desktop-apps.sh" <<'EOF'
#!/bin/sh
printf 'desktop-apps' >> "$TEST_CALLS"
if [ "$#" -gt 0 ]; then printf ' %s' "$*" >> "$TEST_CALLS"; fi
printf '\n' >> "$TEST_CALLS"
[ "${TEST_FAIL_UBUNTU_APPS:-0}" = 0 ]
EOF
cat > "$scratch/fixture/scripts/linux-keys.sh" <<'EOF'
#!/bin/sh
printf 'linux-keys' >> "$TEST_CALLS"
if [ "$#" -gt 0 ]; then printf ' %s' "$*" >> "$TEST_CALLS"; fi
printf '\n' >> "$TEST_CALLS"
[ "${TEST_FAIL_KEYS:-0}" = 0 ]
EOF
cat > "$scratch/fixture/install.sh" <<'EOF'
#!/bin/sh
printf '%s' "$(basename "$0" .sh)" >> "$TEST_CALLS"
if [ "$#" -gt 0 ]; then printf ' %s' "$*" >> "$TEST_CALLS"; fi
printf '\n' >> "$TEST_CALLS"
EOF
chmod +x "$scratch/bin/"* "$scratch/fixture/"*.sh "$scratch/fixture/scripts/"*.sh

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_contains() { grep -qF "$2" "$1" || fail "expected $2"; }
assert_absent() { ! grep -qF "$2" "$1" || fail "unexpected $2"; }
assert_calls() { diff -u "$scratch/expected" "$TEST_CALLS" || fail "unexpected command order"; }
for command in brew sudo apt apt-get snap curl uname dpkg; do
  resolved="$(command -v "$command")"
  case "$resolved" in "$scratch/bin/"*) ;; *) fail "$command is not isolated by a test stub" ;; esac
done

export TEST_OS=Darwin
if TEST_FAIL_APPS=1 "$scratch/fixture/bootstrap.sh" >"$scratch/out" 2>&1; then
  fail "Mac app failure was ignored"
fi
cat > "$scratch/expected" <<EOF
check-worktree
brew bundle --verbose --file=$scratch/fixture/Brewfile
agent-cli install
deployment-tools
install
brew bundle --verbose --file=$scratch/fixture/Brewfile.mac
EOF
assert_calls
assert_contains "$scratch/out" "Mac app installation failed"
assert_contains "$scratch/out" "existing apps or permission problems"
assert_contains "$scratch/out" "Still to do by hand"

: > "$TEST_CALLS"
"$scratch/fixture/bootstrap.sh" >"$scratch/out" 2>&1 || fail "successful Mac bootstrap failed"
assert_calls
assert_absent "$scratch/out" "Mac app installation failed"

: > "$TEST_CALLS"
if TEST_FAIL_TOOLS=1 "$scratch/fixture/bootstrap.sh" >"$scratch/out" 2>&1; then
  fail "Brewfile failure was ignored"
fi
assert_absent "$TEST_CALLS" "agent-cli"
assert_absent "$TEST_CALLS" "Brewfile.mac"

: > "$TEST_CALLS"
TEST_FAIL_APPS=1 "$scratch/fixture/bootstrap.sh" --dry-run >"$scratch/out" 2>&1 || fail "Mac dry run failed"
cat > "$scratch/expected" <<'EOF'
agent-cli install --dry-run
deployment-tools --dry-run
install --dry-run
EOF
assert_calls
assert_contains "$scratch/out" "would run: brew bundle --verbose --file=$scratch/fixture/Brewfile.mac"
python3 - "$scratch/out" <<'PY'
import sys
from pathlib import Path

output = Path(sys.argv[1]).read_text()
steps = ["Tools from the Brewfile", "Coding-agent CLIs", "Cloudflare and Vercel",
         "Link the dotfiles", "Mac apps from the Brewfile", "Still to do by hand"]
positions = [output.index(step) for step in steps]
assert positions == sorted(positions)
PY

export TEST_OS=Linux
: > "$TEST_CALLS"
TEST_FAIL_APPS=1 "$scratch/fixture/bootstrap.sh" >"$scratch/out" 2>&1 || fail "Ubuntu bootstrap failed"
cat > "$scratch/expected" <<EOF
check-worktree
brew bundle --verbose --file=$scratch/fixture/Brewfile
agent-cli install
deployment-tools
install
desktop-apps install
linux-keys install
EOF
assert_calls
assert_absent "$scratch/out" "Mac apps from the Brewfile"
assert_contains "$scratch/out" "Install Ghostty separately"

: > "$TEST_CALLS"
"$scratch/fixture/bootstrap.sh" --dry-run >"$scratch/out" 2>&1 || fail "Ubuntu dry run failed"
cat > "$scratch/expected" <<'EOF'
agent-cli install --dry-run
deployment-tools --dry-run
install --dry-run
desktop-apps install --dry-run
linux-keys install --dry-run
EOF
assert_calls
assert_absent "$TEST_CALLS" "brew "
assert_absent "$scratch/out" "Brewfile.mac"

: > "$TEST_CALLS"
cat > "$scratch/expected" <<EOF
check-worktree
brew bundle --verbose --file=$scratch/fixture/Brewfile
agent-cli install
deployment-tools
install
desktop-apps install
linux-keys install
EOF
if TEST_FAIL_UBUNTU_APPS=1 "$scratch/fixture/bootstrap.sh" >"$scratch/out" 2>&1; then
  fail "Ubuntu app failure was ignored"
fi
assert_calls
assert_contains "$scratch/out" "Some Ubuntu desktop apps could not be installed"
assert_contains "$scratch/out" "Still to do by hand"

# A failed key setup is reported after everything else finished.
: > "$TEST_CALLS"
if TEST_FAIL_KEYS=1 "$scratch/fixture/bootstrap.sh" >"$scratch/out" 2>&1; then
  fail "desktop key failure was ignored"
fi
assert_contains "$scratch/out" "Some desktop key settings could not be applied"
assert_contains "$scratch/out" "Still to do by hand"

echo "Bootstrap tests passed."
