#!/usr/bin/env bash
# Exercise setup in a disposable repository and home, never the user's live
# configuration. All private-looking values below are deliberately fake.
set -euo pipefail

# Build a normal checkout and a linked worktree inside the test directory.
# Start with tracked files from HEAD, then copy current scripts so uncommitted
# changes are tested. Restrict Git's configuration and clean up even on failure.
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$repo/tests/.setup-test-$$"
real_git="$(command -v git)"
mkdir "$scratch"
trap 'rm -rf "$scratch"' EXIT
export HOME="$scratch/home" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
unset XDG_CONFIG_HOME
mkdir -p "$HOME" "$scratch/main" "$scratch/bin"
git -C "$repo" archive HEAD | tar -xf - -C "$scratch/main"
for f in install.sh bootstrap.sh doctor.sh secrets.sh Makefile; do
  cp "$repo/$f" "$scratch/main/$f"
done
rm -f "$scratch/main/agent-cli.sh" "$scratch/main/deployment-tools.sh" "$scratch/main/check-worktree.sh" "$scratch/main/desktop-apps.sh"
mkdir -p "$scratch/main/scripts"
cp "$repo/scripts/"*.sh "$repo/scripts/codex-config.toml" "$scratch/main/scripts/"
cp -R "$repo/linux" "$scratch/main/linux"
printf '#!/bin/sh\nexit 0\n' > "$scratch/main/scripts/new-helper.sh"
mkdir -p "$scratch/main/.github/workflows"
printf 'name: test\n' > "$scratch/main/.github/workflows/new-check.yml"
mkdir -p "$scratch/main/.config/ghostty"
cp "$repo/.config/ghostty/config" "$repo/.config/ghostty/start" "$scratch/main/.config/ghostty/"
cp "$repo/.zshrc" "$scratch/main/.zshrc"
cp "$repo/.byobu/profile.tmux" "$scratch/main/.byobu/profile.tmux"
cp "$repo/.byobu/.tmux.conf" "$scratch/main/.byobu/.tmux.conf"
chmod +x "$scratch/main/"*.sh "$scratch/main/scripts/"*.sh
git -C "$scratch/main" init -q
git -C "$scratch/main" add -f .
git -C "$scratch/main" -c user.name=Test -c user.email=test@example.com -c commit.gpgsign=false commit -qm fixture
git -C "$scratch/main" worktree add -q -b fixture-linked "$scratch/linked"

# Stop the test with a message on stderr. Input: the failure description.
fail() { echo "FAIL: $*" >&2; exit 1; }
# Check captured output for literal text. Inputs: file and expected text.
# Both helpers fail the test on a mismatch and otherwise print nothing.
assert_contains() { grep -qF "$2" "$1" || fail "expected $2"; }
assert_absent() { ! grep -qF "$2" "$1" || fail "unexpected $2"; }

# Replace commands that might change packages or contact a service with
# recorders. A fake private config also records whether it was sourced.
for cmd in curl sudo apt apt-get snap brew xcode-select dpkg; do
  # The test command expands TEST_CALLS when it runs, not when it is created.
  # shellcheck disable=SC2016
  printf '#!/bin/sh\nprintf "%%s\\n" "%s" >> "$TEST_CALLS"\nexit 1\n' "$cmd" > "$scratch/bin/$cmd"
  chmod +x "$scratch/bin/$cmd"
done
cat > "$scratch/bin/git" <<'EOF'
#!/bin/sh
case " $* " in
  *" pull "*|*" fetch "*|*" push "*|*" clone "*|*" submodule update "*)
    printf 'blocked git %s\n' "$*" >> "$TEST_CALLS"
    exit 97
    ;;
esac
exec "$TEST_REAL_GIT" "$@"
EOF
chmod +x "$scratch/bin/git"
export TEST_CALLS="$scratch/calls"
export TEST_REAL_GIT="$real_git"
export PATH="$scratch/bin:$PATH"
for command in curl sudo apt apt-get snap brew git; do
  resolved="$(command -v "$command")"
  case "$resolved" in
    "$scratch/bin/"*) ;;
    *) echo "FAIL: unsafe $command command resolution" >&2; exit 1 ;;
  esac
done
printf 'touch "%s"\n' "$scratch/sourced" > "$HOME/.zshrc.local"

# Linked worktrees must refuse every operation that could relink the live home,
# including a Git environment override and secret rotation that calls install.
# Check that the refusal happens before package commands or home changes.
for cmd in install bootstrap; do
  if "$scratch/linked/$cmd.sh" >"$scratch/out" 2>&1; then fail "$cmd accepted a worktree"; fi
  assert_contains "$scratch/out" "Refusing"
done
if "$scratch/linked/scripts/deployment-tools.sh" >"$scratch/out" 2>&1; then fail "deployment-tools accepted a worktree"; fi
assert_contains "$scratch/out" "Refusing"
if "$scratch/linked/scripts/desktop-apps.sh" >"$scratch/out" 2>&1; then fail "desktop-apps accepted a worktree"; fi
assert_contains "$scratch/out" "Refusing"
if "$scratch/linked/scripts/check-worktree.sh" >"$scratch/out" 2>&1; then fail "worktree check accepted a worktree"; fi
assert_contains "$scratch/out" "Refusing"
if GIT_DIR="$scratch/main/.git" "$scratch/linked/install.sh" >"$scratch/out" 2>&1; then
  fail "Git environment bypassed worktree check"
fi
if make -C "$scratch/linked" update >"$scratch/out" 2>&1; then fail "update accepted a worktree"; fi
assert_contains "$scratch/out" "Refusing"
if make -C "$scratch/linked" desktop-apps >"$scratch/out" 2>&1; then fail "desktop-apps target accepted a worktree"; fi
assert_contains "$scratch/out" "Refusing"
if printf 'private-test-value\n' | "$scratch/linked/secrets.sh" set ANTHROPIC_TEST >"$scratch/out" 2>&1; then
  fail "secret rotation accepted a worktree"
fi
assert_contains "$scratch/out" "Refusing"
if printf 'private-test-value\n' | "$scratch/linked/secrets.sh" set TR_GATEWAY_TOKEN >"$scratch/out" 2>&1; then
  fail "gateway token rotation accepted a worktree"
fi
assert_contains "$scratch/out" "Refusing"
[[ ! -e "$TEST_CALLS" && ! -e "$scratch/sourced" && ! -e "$HOME/.zshrc" ]] || fail "refusal had side effects"

# Dry runs remain available in a linked worktree but must not source private
# config, change the home, download anything, or run sudo.
"$scratch/linked/install.sh" --dry-run >"$scratch/out" 2>&1
assert_contains "$scratch/out" "dry run"
[[ ! -e "$scratch/sourced" && ! -e "$HOME/.zshrc" ]] || fail "install dry run changed home"
if "$scratch/linked/install.sh" --dry-run --pull-settings >"$scratch/out" 2>&1; then fail "unsafe options accepted"; fi
"$scratch/linked/bootstrap.sh" --dry-run >"$scratch/out" 2>&1
assert_contains "$scratch/out" "dry run"
[[ ! -e "$scratch/sourced" && ! -e "$HOME/.zshrc" ]] || fail "bootstrap dry run changed home"
if [[ -f "$TEST_CALLS" ]]; then
  ! grep -qE '^(curl|sudo)$' "$TEST_CALLS" || fail "dry run used network or sudo"
fi

# A normal checkout can install into the isolated home. Its Git config must
# remain a private file, and setup utilities must not be linked as dotfiles.
rm "$HOME/.zshrc.local"
# Pretend to be macOS on either test platform. An existing native file must
# stop installation before any links or backups are changed.
printf '#!/bin/sh\nprintf "Darwin\\n"\n' > "$scratch/bin/uname"
chmod +x "$scratch/bin/uname"
native="$HOME/Library/Application Support/com.mitchellh.ghostty"
mkdir -p "$native"
for name in config config.ghostty; do
  printf 'original\n' > "$native/$name"
  if "$scratch/main/install.sh" >"$scratch/out" 2>&1; then fail "native Ghostty config was ignored"; fi
  assert_contains "$scratch/out" "macOS reads it after"
  [[ "$(cat "$native/$name")" == original && ! -e "$HOME/.zshrc" ]] || fail "native conflict changed home"
  rm "$native/$name"
done
mkdir -p "$HOME/.config/ghostty"
if XDG_CONFIG_HOME="$HOME/other-config" "$scratch/main/install.sh" >"$scratch/out" 2>&1; then fail "custom XDG path was ignored"; fi
assert_contains "$scratch/out" "XDG_CONFIG_HOME"
printf 'original\n' > "$HOME/.config/ghostty/config.ghostty"
if "$scratch/main/install.sh" >"$scratch/out" 2>&1; then fail "second XDG config was ignored"; fi
rm "$HOME/.config/ghostty/config.ghostty"
printf 'original\n' > "$HOME/.config/ghostty/config"
printf 'older backup\n' > "$HOME/.config/ghostty/config.bak"
if "$scratch/main/install.sh" >"$scratch/out" 2>&1; then fail "Ghostty backup would be overwritten"; fi
[[ "$(cat "$HOME/.config/ghostty/config.bak")" == "older backup" ]] || fail "backup changed"
rm "$HOME/.config/ghostty/config.bak"
mkdir -p "$HOME/.byobu"
printf 'original byobu\n' > "$HOME/.byobu/.tmux.conf"
printf 'older byobu backup\n' > "$HOME/.byobu/.tmux.conf.bak"
if "$scratch/main/install.sh" >"$scratch/out" 2>&1; then fail "Byobu backup would be overwritten"; fi
[[ "$(cat "$HOME/.byobu/.tmux.conf.bak")" == "older byobu backup" ]] || fail "Byobu backup changed"
rm "$HOME/.byobu/.tmux.conf.bak"
"$scratch/main/install.sh" >"$scratch/out" 2>&1 || fail "normal checkout install failed"
[[ "$(readlink "$HOME/.zshrc")" == "$scratch/main/.zshrc" ]] || fail "normal checkout did not link"
[[ "$(readlink "$HOME/.config/ghostty/config")" == "$scratch/main/.config/ghostty/config" ]] || fail "Ghostty config was not linked"
[[ "$(cat "$HOME/.config/ghostty/config.bak")" == original ]] || fail "Ghostty original was not preserved"
[[ "$(readlink "$HOME/.config/ghostty/start")" == "$scratch/main/.config/ghostty/start" ]] || fail "Ghostty startup was not linked"
[[ "$(readlink "$HOME/.byobu/.tmux.conf")" == "$scratch/main/.byobu/.tmux.conf" ]] || fail "Byobu shell config was not linked"
[[ "$(cat "$HOME/.byobu/.tmux.conf.bak")" == "original byobu" ]] || fail "Byobu original was not preserved"
"$scratch/main/install.sh" >"$scratch/out" 2>&1 || fail "repeat install failed"
[[ "$(cat "$HOME/.config/ghostty/config.bak")" == original ]] || fail "repeat install changed backup"
[[ -f "$HOME/.gitconfig" && ! -L "$HOME/.gitconfig" ]] || fail "private git config was not created"
[[ ! -e "$HOME/doctor.sh" && ! -e "$HOME/scripts" && ! -L "$HOME/scripts" ]] || fail "utility scripts were linked"
[[ ! -e "$HOME/scripts/new-helper.sh" && ! -L "$HOME/scripts/new-helper.sh" ]] || fail "new helper was linked"
[[ ! -e "$HOME/linux" && ! -L "$HOME/linux" ]] || fail "desktop key settings were linked into the home folder"
[[ ! -e "$HOME/.github/workflows/new-check.yml" && ! -L "$HOME/.github/workflows/new-check.yml" ]] || fail "workflow was linked"

# Run the CI install step with an inherited XDG path outside its new home.
# Replace only its home creation with a directory inside this test's scratch.
mkdir "$scratch/ci-home"
if ! awk '
  $0 == "      - name: Install into a throwaway home folder" { found = 1; next }
  found && /^      - name:/ { exit }
  found && /^        run: \|/ { next }
  found && /^          / {
    sub(/^          /, "")
    if ($0 == "export HOME=\"$(mktemp -d)\"") $0 = "export HOME=\"$CI_TEST_HOME\""
    print
  }
  END { if (!found) exit 1 }
' "$repo/.github/workflows/check.yml" | (
  cd "$scratch/main"
  HOME="$scratch/inherited-home" XDG_CONFIG_HOME="$scratch/inherited-xdg" \
    CI_TEST_HOME="$scratch/ci-home" bash -eo pipefail
) >"$scratch/out" 2>&1; then
  cat "$scratch/out" >&2
  fail "CI install step failed with an inherited XDG_CONFIG_HOME"
fi

# Inspect jq's arguments without recording them. The sample values contain a
# marker, equals signs and trailing newlines; no real private file is read.
real_jq="$(command -v jq)"
{
  printf '#!/usr/bin/env bash\n'
  printf 'calls=%q\nleak=%q\nreal_jq=%q\n' "$scratch/jq-calls" "$scratch/jq-leak" "$real_jq"
  cat <<'EOF'
printf 'called\n' >> "$calls"
for arg in "$@"; do
  case "$arg" in
    *synthetic-private-marker*|*second-synthetic-marker*) printf 'found\n' > "$leak" ;;
  esac
done
exec "$real_jq" "$@"
EOF
} > "$scratch/bin/jq"
chmod +x "$scratch/bin/jq"
cat > "$HOME/.zshrc.local" <<'EOF'
ANTHROPIC_MULTI=$'synthetic-private-marker=one\nline=two\n\n'
ANTHROPIC_EMPTY=''
export ANTHROPIC_EXPORTED='second-synthetic-marker=exported'
EOF
export ANTHROPIC_INHERITED=ignored
"$scratch/main/install.sh" >"$scratch/out" 2>&1 || fail "install with private fixture failed"
python3 - "$HOME/.claude/settings.json" "$scratch/main/.claude/settings.json" "$HOME" <<'PY'
import json
import sys

with open(sys.argv[1]) as file:
    actual = json.load(file)
with open(sys.argv[2]) as file:
    expected = json.loads(file.read().replace("__HOME__", sys.argv[3]))
expected["env"] = {
    "ANTHROPIC_MULTI": "synthetic-private-marker=one\nline=two\n\n",
    "ANTHROPIC_EMPTY": "",
    "ANTHROPIC_EXPORTED": "second-synthetic-marker=exported",
}
assert actual == expected
PY
[[ -s "$scratch/jq-calls" && ! -e "$scratch/jq-leak" ]] || fail "private fixture appeared in jq arguments"
assert_absent "$scratch/out" "synthetic-private-marker"
assert_absent "$scratch/out" "second-synthetic-marker"

# Codex config: not created without a gateway address, built from it when present,
# and never replaced once it exists.
[[ ! -e "$HOME/.codex/config.toml" ]] || fail "Codex config was created without a gateway address"
assert_contains "$scratch/out" "no CODEX_BASE_URL"
printf "CODEX_BASE_URL='https://synthetic-gateway.invalid/v1'\n" >> "$HOME/.zshrc.local"
"$scratch/main/install.sh" >"$scratch/out" 2>&1 || fail "install with Codex gateway failed"
grep -qF 'base_url = "https://synthetic-gateway.invalid/v1"' "$HOME/.codex/config.toml" || fail "Codex gateway address missing"
grep -q '__GATEWAY_URL__' "$HOME/.codex/config.toml" && fail "Codex placeholder was left in"
[[ "$(stat -c %a "$HOME/.codex/config.toml" 2>/dev/null || stat -f %Lp "$HOME/.codex/config.toml")" == 600 ]] || fail "Codex config is not private"
assert_absent "$scratch/out" "synthetic-gateway"
printf '# edited by Codex\n' >> "$HOME/.codex/config.toml"
"$scratch/main/install.sh" >"$scratch/out" 2>&1 || fail "install with existing Codex config failed"
grep -qF '# edited by Codex' "$HOME/.codex/config.toml" || fail "existing Codex config was replaced"
rm "$HOME/.codex/config.toml"

# If the local file has no matching values, retain the live env object.
printf 'UNRELATED_SETTING=present\n' > "$HOME/.zshrc.local"
python3 - "$HOME/.claude/settings.json" <<'PY'
import json
import sys

with open(sys.argv[1]) as file:
    settings = json.load(file)
settings["env"] = {"OTHER": "synthetic-private-marker=fallback\nnext", "nested": [1, True]}
with open(sys.argv[1], "w") as file:
    json.dump(settings, file)
PY
"$scratch/main/install.sh" >"$scratch/out" 2>&1 || fail "install with existing env failed"
assert_contains "$scratch/out" "keeping the env block"
python3 - "$HOME/.claude/settings.json" "$scratch/main/.claude/settings.json" "$HOME" <<'PY'
import json
import sys

with open(sys.argv[1]) as file:
    actual = json.load(file)
with open(sys.argv[2]) as file:
    expected = json.loads(file.read().replace("__HOME__", sys.argv[3]))
expected["env"] = {"OTHER": "synthetic-private-marker=fallback\nnext", "nested": [1, True]}
assert actual == expected
PY
[[ ! -e "$scratch/jq-leak" ]] || fail "existing env appeared in jq arguments"
assert_absent "$scratch/out" "synthetic-private-marker"
unset ANTHROPIC_INHERITED

# Replace tools and Git settings with predictable stand-ins. They emit a fake
# private value so the tests can detect accidental disclosure, and uname lets
# the same tests exercise both macOS and Linux reporting.
mkdir "$scratch/doctor-bin" "$scratch/doctor-home"
for cmd in git jq zsh eza brew gh gpg fnm mise uv aws; do
  printf '#!/bin/sh\nprintf "private-test-value\\n"\nexit 0\n' > "$scratch/doctor-bin/$cmd"
  chmod +x "$scratch/doctor-bin/$cmd"
done
cat > "$scratch/doctor-bin/git" <<'EOF'
#!/bin/sh
if [ "$1" = "--version" ]; then exit 0; fi
if [ "${TEST_GIT_CONFIG:-}" = broken ]; then exit 128; fi
case "$*" in
  *user.signingkey*) [ "${TEST_GIT_CONFIG:-}" = empty ] && exit 1; printf 'private-test-value\n'; exit 0 ;;
  *gpg.format*) [ "${TEST_GIT_CONFIG:-}" = x509 ] && { printf 'x509\n'; exit 0; }; exit 1 ;;
  *http.sslCAInfo*) printf '%s\n' "$TEST_CERT"; exit 0 ;;
esac
exit 1
EOF
cat > "$scratch/doctor-bin/uname" <<'EOF'
#!/bin/sh
printf '%s\n' "$TEST_OS"
EOF
chmod +x "$scratch/doctor-bin/git" "$scratch/doctor-bin/uname"
export HOME="$scratch/doctor-home" PATH="$scratch/doctor-bin:/usr/bin:/bin"
unset REQUESTS_CA_BUNDLE NODE_EXTRA_CA_CERTS CURL_CA_BUNDLE GH_CONFIG_DIR GITHUB_TOKEN AWS_ACCESS_KEY_ID AWS_PROFILE
export TEST_OS=Darwin TEST_CERT="$HOME/private-test-value.pem" GH_TOKEN=private-test-value
printf 'private-test-value\n' > "$TEST_CERT"
# Compare the test home's file contents before and after the check, and confirm
# that configured items are reported without printing the fake private value.
before="$(find "$HOME" -type f -exec shasum {} \; | shasum)"
"$repo/doctor.sh" >"$scratch/out" 2>&1 || fail "doctor rejected valid fixture"
after="$(find "$HOME" -type f -exec shasum {} \; | shasum)"
[[ "$before" == "$after" ]] || fail "doctor changed home"
assert_contains "$scratch/out" "NOT VERIFIED"
assert_contains "$scratch/out" "certificate bundle is readable"
assert_absent "$scratch/out" "private-test-value"

# Missing tools and certificate paths should fail without exposing those paths.
export TEST_OS=Linux TEST_CERT="$HOME/missing-private-test-value"
export REQUESTS_CA_BUNDLE="$HOME/missing-private-test-value"
rm "$scratch/doctor-bin/eza"
if "$repo/doctor.sh" >"$scratch/out" 2>&1; then fail "doctor missed missing tools or certificate"; fi
assert_contains "$scratch/out" "eza is missing"
assert_contains "$scratch/out" "bundle is missing or unreadable"
assert_absent "$scratch/out" "private-test-value"
assert_contains "$scratch/out" "REQUESTS_CA_BUNDLE certificate bundle is missing"
# A tool that exists but cannot run should be distinguished from a missing one.
printf '#!/bin/sh\nexit 1\n' > "$scratch/doctor-bin/eza"
chmod +x "$scratch/doctor-bin/eza"
unset GH_TOKEN
if "$repo/doctor.sh" >"$scratch/out" 2>&1; then fail "doctor missed broken executable"; fi
assert_contains "$scratch/out" "eza is present but could not run"
assert_contains "$scratch/out" "NOT CONFIGURED"

# Check unreadable Git settings, an absent signing key, and X.509 signing
# without its helper. These stand-ins never read the user's Git configuration.
export TEST_GIT_CONFIG=broken
if "$repo/doctor.sh" >"$scratch/out" 2>&1; then fail "doctor missed unreadable Git settings"; fi
assert_contains "$scratch/out" "Git settings could not be read"
assert_absent "$scratch/out" "private-test-value"
export TEST_GIT_CONFIG=empty
"$repo/doctor.sh" >"$scratch/out" 2>&1 || true
assert_contains "$scratch/out" "Git signing key was not found"
export TEST_GIT_CONFIG=x509
"$repo/doctor.sh" >"$scratch/out" 2>&1 || true
assert_contains "$scratch/out" "X.509 signing is configured but smimesign is missing"

echo "Setup safety tests passed."
