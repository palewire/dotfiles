# Changelog

All notable changes to this repo are documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

### Changed

### Fixed

### Removed

### Security

## [1.0.0] - 2026-12-02

First numbered release.

### Added

- Shell, git, vim and Claude Code config files that mirror their path under
  `~` ([#2]).
- `install.sh`, which links every tracked file into `~` and renames anything
  already there to `NAME.bak`. It never deletes ([#4]).
- Support for both macOS and Ubuntu ([#4]).
- `AGENTS.md` with instructions for coding agents ([#4]).
- `make bootstrap` to set up a brand-new machine, and `make update` to refresh
  an existing one ([#8]).
- Shared skills that Codex and other agents pick up automatically ([#8]).

### Security

- Scan for leaked secrets with gitleaks on every push, and scan the whole
  history with `make scan-history` ([#4], [#8]).
- Keep all private values in one untracked file, `~/.zshrc.local`, and manage
  them with `secrets.sh` ([#6]).

[Unreleased]: https://github.com/palewire/dotfiles/compare/1.0.0...HEAD
[1.0.0]: https://github.com/palewire/dotfiles/releases/tag/1.0.0
[#2]: https://github.com/palewire/dotfiles/pull/2
[#4]: https://github.com/palewire/dotfiles/pull/4
[#6]: https://github.com/palewire/dotfiles/pull/6
[#8]: https://github.com/palewire/dotfiles/pull/8
