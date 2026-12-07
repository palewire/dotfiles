#!/usr/bin/env bash
# Check installer commands without downloading or running vendor code.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$repo/tests/.agent-cli-test-$$"
trap 'rm -rf "$scratch"' EXIT
mkdir -p "$scratch/bin" "$scratch/home"
export HOME="$scratch/home" TEST_CALLS="$scratch/calls"
export PATH="$scratch/bin:/usr/bin:/bin" SHELL=/usr/bin/zsh

cat > "$scratch/bin/curl" <<'EOF'
#!/bin/sh
# A header-only request (used to read the latest Copilot CLI version) downloads nothing.
case "$*" in
  *-sI*) printf 'curl-head\n' >> "$TEST_CALLS"; printf '%s' "${TEST_COPILOT_REDIRECT:-}"; exit 0 ;;
esac
printf 'curl %s\n' "$*" >> "$TEST_CALLS"
case "$*" in
  *"${TEST_FAIL_URL:-}"*) [ -z "${TEST_FAIL_URL:-}" ] || exit 23 ;;
esac
printf 'fixture installer\n'
EOF
for interpreter in bash sh; do
  cat > "$scratch/bin/$interpreter" <<'EOF'
#!/bin/sh
printf '%s\n' "$0" >> "$TEST_CALLS"
printf 'shell=%s\n' "${SHELL:-}" >> "$TEST_CALLS"
printf 'noninteractive=%s\n' "${CODEX_NON_INTERACTIVE:-}" >> "$TEST_CALLS"
cat >/dev/null
[ -z "${TEST_FAIL_INSTALLER:-}" ] || exit 24
EOF
done
cat > "$scratch/bin/copilot" <<'EOF'
#!/bin/sh
printf 'GitHub Copilot CLI %s.\nRun copilot update to check for updates.\n' "${TEST_COPILOT_VERSION:-0.0.1}"
EOF
chmod +x "$scratch/bin/"*

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_contains() { grep -qF "$2" "$1" || fail "expected $2"; }
assert_count() {
  local count
  count="$(grep -c "$2" "$1" || true)"
  [[ "$count" == "$3" ]] || fail "expected $3 matches for $2, got $count"
}

/bin/bash "$repo/scripts/agent-cli.sh" install >"$scratch/out"
assert_contains "$scratch/calls" "https://claude.ai/install.sh"
assert_contains "$scratch/calls" "https://chatgpt.com/codex/install.sh"
assert_contains "$scratch/calls" "https://gh.io/copilot-install"
assert_count "$scratch/calls" '^curl ' 3
assert_count "$scratch/calls" '/bash$' 2
assert_count "$scratch/calls" '^/.*/sh$' 1
# Only the Codex installer is run with a plain shell, so it cannot edit ~/.zshrc.
assert_count "$scratch/calls" '^shell=/bin/sh$' 1
assert_count "$scratch/calls" '^shell=/usr/bin/zsh$' 2
# And only the Codex installer is told never to ask questions.
assert_count "$scratch/calls" '^noninteractive=1$' 1
assert_count "$scratch/calls" '^noninteractive=$' 2
[[ ! -e "$HOME/.claude" && ! -e "$HOME/.config" ]] || fail "installer test created sign-in data"

rm "$scratch/calls"
/bin/bash "$repo/scripts/agent-cli.sh" update >"$scratch/out"
assert_count "$scratch/calls" '^curl ' 3

rm "$scratch/calls"
/bin/bash "$repo/scripts/agent-cli.sh" install --dry-run >"$scratch/out"
assert_contains "$scratch/out" "would install Claude Code"
assert_contains "$scratch/out" "would install OpenAI Codex CLI"
assert_contains "$scratch/out" "would install GitHub Copilot CLI"
[[ ! -e "$scratch/calls" ]] || fail "dry run contacted an installer"

# The Copilot CLI is not downloaded again when the latest version is installed,
# and is installed when it is older or the version cannot be read.
export TEST_COPILOT_REDIRECT=https://github.com/github/copilot-cli/releases/download/v1.0.122/copilot-linux-x64.tar.gz
rm -f "$scratch/calls"
TEST_COPILOT_VERSION=1.0.122 /bin/bash "$repo/scripts/agent-cli.sh" update >"$scratch/out"
assert_contains "$scratch/out" "GitHub Copilot CLI is already up to date."
! grep -qF "gh.io/copilot-install" "$scratch/calls" || fail "a current Copilot CLI was downloaded again"
assert_contains "$scratch/calls" "https://claude.ai/install.sh"
rm -f "$scratch/calls"
TEST_COPILOT_VERSION=1.0.100 /bin/bash "$repo/scripts/agent-cli.sh" update >"$scratch/out"
assert_contains "$scratch/calls" "https://gh.io/copilot-install"
rm -f "$scratch/calls"
TEST_COPILOT_REDIRECT='' TEST_COPILOT_VERSION=1.0.122 /bin/bash "$repo/scripts/agent-cli.sh" update >"$scratch/out"
assert_contains "$scratch/calls" "https://gh.io/copilot-install"
unset TEST_COPILOT_REDIRECT

if TEST_FAIL_URL="gh.io/copilot-install" /bin/bash "$repo/scripts/agent-cli.sh" install >"$scratch/out" 2>&1; then
  fail "installer failure was ignored"
fi
if TEST_FAIL_INSTALLER=1 /bin/bash "$repo/scripts/agent-cli.sh" install >"$scratch/out" 2>&1; then
  fail "vendor installer failure was ignored"
fi

echo "Coding-agent CLI tests passed."
