#!/usr/bin/env bash
# Set TEST_REAL_PNPM to a pnpm executable to check its global bin selection
# without installing packages. All pnpm state stays in the test home.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$repo/tests/.deployment test-$$"
trap 'rm -rf "$scratch"' EXIT
mkdir -p "$scratch/repo/scripts" "$scratch/bin" "$scratch/home"
cp "$repo/scripts/deployment-tools.sh" "$repo/scripts/check-worktree.sh" "$scratch/repo/scripts/"
export HOME="$scratch/home" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
git -C "$scratch/repo" init -q
export PATH="$scratch/bin:/usr/bin:/bin:/usr/sbin:/sbin"
export TEST_CALLS="$scratch/calls" TEST_OS=Darwin TEST_PREFIX="$scratch"

cat > "$scratch/bin/brew" <<'EOF'
#!/bin/sh
[ "$*" = "--prefix pnpm" ] || exit 1
echo "$TEST_PREFIX"
EOF
cat > "$scratch/bin/uname" <<'EOF'
#!/bin/sh
echo "$TEST_OS"
EOF
cat > "$scratch/bin/fnm" <<'EOF'
#!/bin/sh
printf 'fnm %s\n' "$*" >> "$TEST_CALLS"
[ "$FNM_COREPACK_ENABLED" = false ] || exit 1
case "$1" in
  install) [ "${FAIL_INSTALL:-}" != yes ] ;;
  exec)
    [ "$2" = "--using=lts-latest" ] || exit 1
    shift 2
    "$@" ;;
  *) exit 1 ;;
esac
EOF
cat > "$scratch/bin/pnpm" <<'EOF'
#!/bin/sh
printf 'pnpm %s\n' "$*" >> "$TEST_CALLS"
printf 'home %s\n' "$PNPM_HOME" >> "$TEST_CALLS"
case ":$PATH:" in *":$PNPM_HOME:"*) ;; *) exit 1 ;; esac
[ -d "$PNPM_HOME" ] || exit 1
if [ -n "${TEST_REAL_PNPM:-}" ]; then
  mkdir -p "$HOME/tmp"
  actual="$(cd "$HOME" && env -i HOME="$HOME" PNPM_HOME="$PNPM_HOME" PATH="$PATH" \
    TMPDIR="$HOME/tmp" XDG_CONFIG_HOME="$HOME/config" XDG_DATA_HOME="$HOME/data" \
    XDG_CACHE_HOME="$HOME/cache" XDG_STATE_HOME="$HOME/state" \
    NPM_CONFIG_USERCONFIG="$HOME/npmrc" NPM_CONFIG_GLOBALCONFIG="$HOME/global-npmrc" \
    "$TEST_REAL_PNPM" "$1" "$2" bin --global)" || exit 1
  [ "$actual" = "$PNPM_HOME" ] || exit 1
fi
[ "${FAIL_PNPM:-}" != yes ]
EOF
chmod +x "$scratch/bin/"* "$scratch/repo/scripts/"*.sh
fail() { echo "FAIL: $*" >&2; exit 1; }

"$scratch/repo/scripts/deployment-tools.sh" --dry-run > "$scratch/out"
[[ ! -e "$TEST_CALLS" && ! -d "$HOME/Library" ]] || fail "dry run changed home or ran tools"
for TEST_OS in Darwin Linux; do
  export TEST_OS
  : > "$TEST_CALLS"
  "$scratch/repo/scripts/deployment-tools.sh" > "$scratch/out" || fail "$TEST_OS install"
  if [[ "$TEST_OS" == Darwin ]]; then expected="$HOME/Library/pnpm"; else expected="$HOME/.local/share/pnpm"; fi
  grep -qFx "home $expected" "$TEST_CALLS" || fail "$TEST_OS pnpm home"
  grep -qFx "fnm install --lts" "$TEST_CALLS" || fail "Node install missing"
  grep -qFx "pnpm --config.engine-strict=true --config.global-bin-dir=$expected add --global --allow-build=workerd cf@latest vercel@latest" "$TEST_CALLS" || fail "package selection or global bin directory"
  grep -qF "Only Cloudflare's workerd build was approved" "$scratch/out" || fail "approval note missing"
done

: > "$TEST_CALLS"
if FAIL_INSTALL=yes "$scratch/repo/scripts/deployment-tools.sh" > "$scratch/out" 2>&1; then fail "Node failure ignored"; fi
! grep -q '^pnpm ' "$TEST_CALLS" || fail "pnpm ran after Node failure"
grep -q 'check the network' "$scratch/out" || fail "Node failure lacks guidance"
if FAIL_PNPM=yes "$scratch/repo/scripts/deployment-tools.sh" > "$scratch/out" 2>&1; then fail "pnpm failure ignored"; fi
grep -q 'check Node requirements and the network' "$scratch/out" || fail "pnpm failure lacks guidance"
if TEST_OS=Other "$scratch/repo/scripts/deployment-tools.sh" > "$scratch/out" 2>&1; then fail "unsupported OS accepted"; fi
grep -q 'Only macOS and Ubuntu' "$scratch/out" || fail "unsupported OS lacks guidance"
rm "$scratch/bin/pnpm"
if "$scratch/repo/scripts/deployment-tools.sh" > "$scratch/out" 2>&1; then fail "missing pnpm ignored"; fi
grep -q "pnpm is missing" "$scratch/out" || fail "missing pnpm lacks guidance"
echo "Deployment tool installation tests passed."
