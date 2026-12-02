.PHONY: help install dry-run pull-settings brew lint secrets rotate

help: ## Show this list
	@rg -N '^[a-z-]+:.*##' $(MAKEFILE_LIST) 2>/dev/null || grep -E '^[a-z-]+:.*##' $(MAKEFILE_LIST)

install: ## Link the files into your home folder and build the Claude settings
	./install.sh

dry-run: ## Show what install would do without changing anything
	./install.sh --dry-run

pull-settings: ## Copy ~/.claude/settings.json back into the repo, minus the private env block
	./install.sh --pull-settings

brew: ## Install the command-line tools in the Brewfile
	brew bundle --file=Brewfile

lint: ## Scan for secrets, check shell scripts and check .zshrc syntax
	uvx pre-commit run --all-files
	zsh -n .zshrc

secrets: ## List private values with their last-changed date (never prints the values)
	./secrets.sh list

rotate: ## Swap in a new private value: make rotate NAME=TR_GATEWAY_TOKEN
	./secrets.sh set $(NAME)
