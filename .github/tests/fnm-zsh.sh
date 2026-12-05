#!/usr/bin/env bash
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
fixture="$repo/.fnm-shell-test-$$"
trap 'rm -rf "$fixture"' EXIT
mkdir -p "$fixture/home/.oh-my-zsh" "$fixture/home/.cache/completions" \
  "$fixture/home/.fly/bin" "$fixture/brew/bin" "$fixture/brew/sbin" "$fixture/fnm/bin" "$fixture/system/bin"

export TEST_BREW_BIN="$fixture/brew/bin" TEST_FNM_BIN="$fixture/fnm/bin"
export TEST_SYSTEM_BIN="$fixture/system/bin" TEST_HOME="$fixture/home"
export TEST_ZSHRC="${1:-$repo/.zshrc}"

cat > "$fixture/home/.oh-my-zsh/oh-my-zsh.sh" <<'EOF'
ZSH_CACHE_DIR="$HOME/.cache"
compdef() { :; }
EOF
cat > "$fixture/home/.zprofile" <<'EOF'
export PATH="$HOME/.fly/bin:$TEST_SYSTEM_BIN:/usr/bin:/bin:/usr/sbin:/sbin"
EOF
cat > "$fixture/brew/bin/brew" <<'EOF'
#!/bin/sh
printf 'export PATH="%s:%s/../sbin:$PATH"\n' "$TEST_BREW_BIN" "$TEST_BREW_BIN"
EOF
cat > "$fixture/brew/bin/fnm" <<'EOF'
#!/bin/sh
printf 'export PATH="%s:$PATH"\n' "$TEST_FNM_BIN"
EOF
for source in brew fnm system; do
  printf '#!/bin/sh\nprintf "%%s\\n" "%s"\n' "$source" > "$fixture/$source/bin/node"
done
printf '#!/bin/sh\nprintf "brew\\n"\n' > "$fixture/brew/bin/flyctl"
printf '#!/bin/sh\nprintf "standalone\\n"\n' > "$fixture/home/.fly/bin/flyctl"
chmod +x "$fixture/brew/bin/brew" "$fixture/brew/bin/fnm" \
  "$fixture/brew/bin/node" "$fixture/fnm/bin/node" "$fixture/system/bin/node" \
  "$fixture/brew/bin/flyctl" "$fixture/home/.fly/bin/flyctl"

write_zshrc() {
  export TEST_BREW_CANDIDATE="$1"
  python3 - <<'PY'
import os
from pathlib import Path

source = Path(os.environ["TEST_ZSHRC"])
text = source.read_text()
paths = [
    "/opt/homebrew/bin/brew",
    "/usr/local/bin/brew",
    "/home/linuxbrew/.linuxbrew/bin/brew",
]
for path in paths:
    replacement = (
        os.environ["TEST_BREW_BIN"] + "/brew"
        if path == os.environ["TEST_BREW_CANDIDATE"]
        else os.environ["TEST_HOME"] + "/missing-brew"
    )
    text = text.replace(path, replacement)
(Path(os.environ["TEST_HOME"]) / ".zshrc").write_text(text)
PY
}

check_node() {
  local expected="$1" actual
  actual="$(env -i HOME="$TEST_HOME" ZDOTDIR="$TEST_HOME" \
    TEST_SYSTEM_BIN="$TEST_SYSTEM_BIN" TEST_BREW_BIN="$TEST_BREW_BIN" \
    TEST_FNM_BIN="$TEST_FNM_BIN" CLAUDECODE=1 TERM=dumb \
    /bin/zsh -lic 'node' </dev/null)"
  if [[ "$actual" != "$expected" ]]; then
    printf 'Expected %s Node, got %s\n' "$expected" "$actual" >&2
    exit 1
  fi
}

for candidate in /opt/homebrew/bin/brew /usr/local/bin/brew /home/linuxbrew/.linuxbrew/bin/brew; do
  write_zshrc "$candidate"
  check_node fnm
  actual="$(env -i HOME="$TEST_HOME" ZDOTDIR="$TEST_HOME" \
    TEST_SYSTEM_BIN="$TEST_SYSTEM_BIN" TEST_BREW_BIN="$TEST_BREW_BIN" \
    TEST_FNM_BIN="$TEST_FNM_BIN" CLAUDECODE=1 TERM=dumb \
    /bin/zsh -lic 'flyctl' </dev/null)"
  [[ "$actual" == brew ]] || { echo "Homebrew flyctl was shadowed" >&2; exit 1; }
done
rm "$fixture/brew/bin/fnm"
check_node brew
write_zshrc none
check_node system
echo "Node selection in zsh: passed"
