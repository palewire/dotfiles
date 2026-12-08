#!/bin/sh
set -eu

repo_root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
scratch="$repo_root/tests/.env-handling-check-$$"
mkdir "$scratch"
trap 'rm -rf "$scratch"' EXIT HUP INT TERM

# Make sample files only; never read a real project or home environment file.
mkdir -p "$scratch/trusted/nested" "$scratch/agent-worktree"
printf 'SYNTHETIC_SETTING=from-explicit-file\n' > "$scratch/trusted/.env"
printf 'SYNTHETIC_SETTING=from-inherited-file\n' > "$scratch/inherited.env"
printf 'SYNTHETIC_SETTING=example-only\n' > "$scratch/trusted/.env.example"
python=$(command -v python3)

# Check ignored files and ensure zsh no longer sets an env file on directory changes.
cd "$repo_root"
if ! git check-ignore -q "${scratch#"$repo_root"/}/trusted/.env"; then
  echo ".env must be ignored" >&2
  exit 1
fi
if git check-ignore -q "${scratch#"$repo_root"/}/trusted/.env.example"; then
  echo ".env.example must remain available for safe examples" >&2
  exit 1
fi

if grep -Eq 'UV_ENV_FILE|_uv_env_file|add-zsh-hook chpwd' "$repo_root/.zshrc"; then
  echo ".zshrc must not set UV_ENV_FILE when changing directories" >&2
  exit 1
fi

# A chosen absolute file wins over an inherited file even in a nested directory.
actual=$(
  cd "$scratch/trusted/nested"
  env -i HOME="$scratch" PATH="$PATH" UV_CACHE_DIR="$scratch/cache" \
    UV_ENV_FILE="$scratch/inherited.env" \
    uv run --offline --no-python-downloads --no-config --python "$python" \
      --directory "$scratch/trusted/nested" --no-project \
      --env-file "$scratch/trusted/.env" -- \
      "$python" -c 'import os; print(os.environ["SYNTHETIC_SETTING"])'
)
[ "$actual" = from-explicit-file ]

# A value already in the process takes precedence over the chosen file.
actual=$(
  cd "$scratch/trusted/nested"
  env -i HOME="$scratch" PATH="$PATH" UV_CACHE_DIR="$scratch/cache" \
    SYNTHETIC_SETTING=from-process \
    uv run --offline --no-python-downloads --no-config --python "$python" \
      --directory "$scratch/trusted/nested" --no-project \
      --env-file "$scratch/trusted/.env" -- \
      "$python" -c 'import os; print(os.environ["SYNTHETIC_SETTING"])'
)
[ "$actual" = from-process ]

# A fresh worktree has no env file and a cleared inherited setting loads nothing.
actual=$(
  cd "$scratch/agent-worktree"
  [ ! -f .env ]
  env -i HOME="$scratch" PATH="$PATH" UV_CACHE_DIR="$scratch/cache" \
    UV_ENV_FILE="$scratch/inherited.env" env -u UV_ENV_FILE \
    uv run --offline --no-python-downloads --no-config --python "$python" \
      --directory "$scratch/agent-worktree" --no-project -- \
      "$python" -c 'import os; print(os.environ.get("SYNTHETIC_SETTING", "absent"))'
)
[ "$actual" = absent ]

# Requesting a missing file must fail rather than quietly using another file.
if env -i HOME="$scratch" PATH="$PATH" UV_CACHE_DIR="$scratch/cache" \
  uv run --offline --no-python-downloads --no-config --python "$python" \
    --directory "$scratch/agent-worktree" --no-project \
    --env-file "$scratch/agent-worktree/.env" -- "$python" -c pass >/dev/null 2>&1; then
  echo "uv must reject a missing requested env file" >&2
  exit 1
fi

# Simulate tracked test files in a separate repository and dry-run the installer.
mkdir -p "$scratch/install-repo/tests" "$scratch/install-repo/.claude" "$scratch/home"
cp "$repo_root/install.sh" "$scratch/install-repo/install.sh"
mkdir -p "$scratch/install-repo/scripts"
cp "$repo_root/scripts/company-certs.sh" "$scratch/install-repo/scripts/company-certs.sh"
cp "$repo_root/.claude/settings.json" "$scratch/install-repo/.claude/settings.json"
printf 'sample\n' > "$scratch/install-repo/tests/sample.sh"
printf 'sample\n' > "$scratch/install-repo/.zshrc"
(
  cd "$scratch/install-repo"
  export HOME="$scratch/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  git init -q
  git add install.sh .claude/settings.json .zshrc tests/sample.sh
  ./install.sh --dry-run > "$scratch/install-output"
)
if grep -Fq 'tests/sample.sh' "$scratch/install-output"; then
  echo "installer must not link tracked test files" >&2
  exit 1
fi
if ! grep -Fq 'linked:         .zshrc' "$scratch/install-output"; then
  echo "installer dry run did not process tracked configuration" >&2
  exit 1
fi

echo "Environment handling checks passed."
