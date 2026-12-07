# Command-line tools. Works with Homebrew on a Mac and on Ubuntu: `make brew`.

# Faster replacements named in .claude/CLAUDE.md
brew "ripgrep"
brew "fd"
brew "eza"
brew "sd"
brew "bat"
brew "dust"
brew "procs"
brew "difftastic"
brew "hyperfine"
brew "jq"
brew "yq"
brew "qsv"
brew "duckdb"
brew "ast-grep"
brew "shellcheck"
brew "gitleaks"

# Everyday tools the shell setup expects
brew "gh"
brew "fnm"
brew "mise"
brew "fzf"
brew "uv"
brew "pnpm"
brew "gnupg"
# Ubuntu may already have Syncthing from apt; a second copy would clash with it.
brew "syncthing" unless OS.linux? && system("dpkg -s syncthing >/dev/null 2>&1")

# Shell extras that .zshrc loads when they are installed (the two zsh plugins come from oh-my-zsh, see bootstrap.sh)
brew "zoxide"
brew "atuin"
brew "git-delta"

# Language servers that the Claude Code pyright-lsp and typescript-lsp plugins call
brew "pyright"
brew "typescript-language-server"

# Other everyday tools
brew "awscli"
brew "flyctl"
brew "htop"
brew "tree"
brew "wget"
