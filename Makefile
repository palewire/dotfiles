.PHONY: help bootstrap install update dry-run pull-settings brew desktop-apps keys capture-keys deployment-tools certs gateway-check doctor test test-terminal-real lint scan-history secrets rotate

help: ## Show this list
	@rg -N '^[a-z-]+:.*##' $(MAKEFILE_LIST) 2>/dev/null || grep -E '^[a-z-]+:.*##' $(MAKEFILE_LIST)

bootstrap: ## Set up a brand-new Mac or Ubuntu machine from scratch
	./bootstrap.sh

update: ## Pull the latest repo, update the tools, relink, and show which secrets are due
	./scripts/check-worktree.sh
	git pull --ff-only
	brew bundle --file=Brewfile
	./scripts/agent-cli.sh update
	./scripts/deployment-tools.sh
	./install.sh
	./secrets.sh list
	[ "$$(uname -s)" != Linux ] || ./scripts/desktop-apps.sh update
	[ "$$(uname -s)" != Linux ] || ./scripts/linux-keys.sh
	[ "$$(uname -s)" != Darwin ] || ./scripts/mac-keys.sh
	[ "$$(uname -s)" != Darwin ] || brew bundle --file=Brewfile.mac

install: ## Link the files into your home folder and build the Claude settings
	./install.sh

dry-run: ## Show what install would do without changing anything
	./install.sh --dry-run

pull-settings: ## Copy ~/.claude/settings.json back into the repo, minus the private env block
	./install.sh --pull-settings

brew: ## Install the command-line tools in the Brewfile
	brew bundle --file=Brewfile
	[ "$$(uname -s)" != Darwin ] || brew bundle --file=Brewfile.mac

desktop-apps: ## Install or update desktop apps from official sources
	./scripts/check-worktree.sh
	[ "$$(uname -s)" != Darwin ] || brew bundle --file=Brewfile.mac
	[ "$$(uname -s)" != Linux ] || ./scripts/desktop-apps.sh update

keys: ## Apply the desktop keys: GNOME and keyd on Ubuntu, Karabiner and Compose on a Mac
	./scripts/linux-keys.sh
	./scripts/mac-keys.sh

capture-keys: ## Save this desktop's current keys into the repo (then review the git diff)
	./scripts/linux-keys.sh capture
	./scripts/mac-keys.sh capture

deployment-tools: ## Install or update Cloudflare and Vercel CLIs
	./scripts/deployment-tools.sh

certs: ## Rebuild the company certificate bundle (Mac only)
	./scripts/company-certs.sh

gateway-check: ## Check that the company AI gateway is reachable and say why not
	./scripts/gateway-check.sh

doctor: ## Check setup without changing it or showing private values
	@./doctor.sh

test: ## Run setup safety tests
	sh ./tests/test-git-settings.sh
	./tests/test-setup.sh
	./tests/test-bootstrap.sh
	./tests/test-agent-cli.sh
	./tests/test-deployment-tools.sh
	./tests/test-desktop-apps.sh
	./tests/test-linux-keys.sh
	bash ./tests/test-terminal.sh

test-terminal-real: ## Exercise real Byobu with TEST_REAL_OMZ set to an oh-my-zsh checkout
	python3 ./tests/test-terminal-real.py

lint: ## Scan for secrets, check shell scripts and check .zshrc syntax
	uvx pre-commit run --all-files
	zsh -n .zshrc
	sh tests/test-env-handling.sh

scan-history: ## Scan every commit in the repo's history for leaked secrets
	gitleaks git --no-banner --redact .

secrets: ## List private values with their last-changed date (never prints the values)
	./secrets.sh list

rotate: ## Swap in a new private value: make rotate NAME=TR_GATEWAY_TOKEN
	./secrets.sh set $(NAME)
