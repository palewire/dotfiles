#!/usr/bin/env bash
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$repo/tests/.setup-test-$$"
mkdir "$scratch"
trap 'rm -rf "$scratch"' EXIT
export HOME="$scratch/home" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
mkdir -p "$HOME" "$scratch/main" "$scratch/bin"
git -C "$repo" archive HEAD | tar -xf - -C "$scratch/main"
for f in install.sh bootstrap.sh check-worktree.sh doctor.sh secrets.sh Makefile; do
  cp "$repo/$f" "$scratch/main/$f"
done
chmod +x "$scratch/main/"*.sh
git -C "$scratch/main" init -q
git -C "$scratch/main" add -f .
git -C "$scratch/main" -c user.name=Test -c user.email=test@example.com -c commit.gpgsign=false commit -qm fixture
git -C "$scratch/main" worktree add -q -b fixture-linked "$scratch/linked"

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_contains() { grep -qF "$2" "$1" || fail "expected $2"; }
assert_absent() { ! grep -qF "$2" "$1" || fail "unexpected $2"; }

# If these commands run during a refusal or a dry run, record the side effect.
for cmd in curl sudo xcode-select dpkg; do
  # The test command expands TEST_CALLS when it runs, not when it is created.
  # shellcheck disable=SC2016
  printf '#!/bin/sh\nprintf "%%s\\n" "%s" >> "$TEST_CALLS"\nexit 1\n' "$cmd" > "$scratch/bin/$cmd"
  chmod +x "$scratch/bin/$cmd"
done
export TEST_CALLS="$scratch/calls"
export PATH="$scratch/bin:$PATH"
printf 'touch "%s"\n' "$scratch/sourced" > "$HOME/.zshrc.local"

for cmd in install bootstrap; do
  if "$scratch/linked/$cmd.sh" >"$scratch/out" 2>&1; then fail "$cmd accepted a worktree"; fi
  assert_contains "$scratch/out" "Refusing"
done
if GIT_DIR="$scratch/main/.git" "$scratch/linked/install.sh" >"$scratch/out" 2>&1; then
  fail "Git environment bypassed worktree check"
fi
if make -C "$scratch/linked" update >"$scratch/out" 2>&1; then fail "update accepted a worktree"; fi
assert_contains "$scratch/out" "Refusing"
if printf 'private-test-value\n' | "$scratch/linked/secrets.sh" set ANTHROPIC_TEST >"$scratch/out" 2>&1; then
  fail "secret rotation accepted a worktree"
fi
assert_contains "$scratch/out" "Refusing"
[[ ! -e "$TEST_CALLS" && ! -e "$scratch/sourced" && ! -e "$HOME/.zshrc" ]] || fail "refusal had side effects"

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

rm "$HOME/.zshrc.local"
"$scratch/main/install.sh" >"$scratch/out" 2>&1 || fail "normal checkout install failed"
[[ "$(readlink "$HOME/.zshrc")" == "$scratch/main/.zshrc" ]] || fail "normal checkout did not link"
[[ -f "$HOME/.gitconfig" && ! -L "$HOME/.gitconfig" ]] || fail "private git config was not created"
[[ ! -e "$HOME/doctor.sh" && ! -e "$HOME/check-worktree.sh" ]] || fail "utility scripts were linked"

# Stand-in tools allow predictable checks without reading the real user's settings.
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
before="$(find "$HOME" -type f -exec shasum {} \; | shasum)"
"$repo/doctor.sh" >"$scratch/out" 2>&1 || fail "doctor rejected valid fixture"
after="$(find "$HOME" -type f -exec shasum {} \; | shasum)"
[[ "$before" == "$after" ]] || fail "doctor changed home"
assert_contains "$scratch/out" "NOT VERIFIED"
assert_contains "$scratch/out" "certificate bundle is readable"
assert_absent "$scratch/out" "private-test-value"

export TEST_OS=Linux TEST_CERT="$HOME/missing-private-test-value"
export REQUESTS_CA_BUNDLE="$HOME/missing-private-test-value"
rm "$scratch/doctor-bin/eza"
if "$repo/doctor.sh" >"$scratch/out" 2>&1; then fail "doctor missed missing tools or certificate"; fi
assert_contains "$scratch/out" "eza is missing"
assert_contains "$scratch/out" "bundle is missing or unreadable"
assert_absent "$scratch/out" "private-test-value"
assert_contains "$scratch/out" "REQUESTS_CA_BUNDLE certificate bundle is missing"
printf '#!/bin/sh\nexit 1\n' > "$scratch/doctor-bin/eza"
chmod +x "$scratch/doctor-bin/eza"
unset GH_TOKEN
if "$repo/doctor.sh" >"$scratch/out" 2>&1; then fail "doctor missed broken executable"; fi
assert_contains "$scratch/out" "eza is present but could not run"
assert_contains "$scratch/out" "NOT CONFIGURED"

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
