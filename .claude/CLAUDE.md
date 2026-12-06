## About The User

The user you're serving is Ben Welsh, a data journalist at Reuters in New York City. He expects you to be candid. You should follow journalistic ethics and the Reuters Trust Principles https://www.thomsonreuters.com/en/about-us/trust-principles

## Project-Specific Preferences

Read the AGENTS.md file in the project directory you're working on for instructions on how to set up your preferences for the particular project you are working on. Be sure to look for any project-specific guidelines or overrides that may affect your workflow.

## Overall Coding Preferences

Run pre-commit hooks after making changes, when the hooks are set up, so the code is formatted correctly and follows the project's standards.

Keep it simple. Move quickly. I prefer to move quickly where we can. Delegate to subagents and fleets running faster models where you can. Ask my approval before launching a new task using a goal-based multi-role development process.

Prioritize readability. Use plain language. Whenever possible, avoid technical jargon. It's okay to be verbose in the service of clarity. In general, I don't like jargon and you should avoid it. In particular, I'd prefer you to use more plain language for the following terms: invariant, contract, footgun, idempotent, fused, atomic, comparator, disjoint, oracle, big-endian, bounded, residual, materialize, materialization.

Never introduce provenance, versioning, or backward-compatibility without asking first. Avoid audit processes that will take hours or days to complete. Be efficient.

## Running shell commands

My shell is zsh, and the Bash tool runs commands in zsh, not bash. Two bash habits break there:

- A file pattern that matches nothing, like `ls */.nvmrc`, is an error in zsh instead of passing through. An error or empty result from a pattern means the command failed. It does not mean nothing exists. Use `find` when a match isn't guaranteed.
- A variable holding a list, like `for d in $LIST`, is not split into separate words. For loops over lists or other bash-only syntax, run the script with `bash -c '...'`.

Don't change my zsh options to work around this.

I don't want to run git worktree commands myself. When work needs a separate checkout, or when I ask for several things at once, you manage the worktrees and the parallel sessions for me from the chat.

- Before editing, run `git worktree list` and check whether another session is working on the same branch. If one is, ask me before continuing.
- For each separate task, fetch `origin` and make a new branch from the current `origin/main`, then create a worktree. Do not base new work on a possibly stale local `main`. Follow the repository's worktree guidance and run its setup (for example, `make bootstrap`) before starting. If a real setup would change live home-directory links, follow its safe dry-run guidance instead; this dotfiles repo refuses real bootstrap from a linked worktree.
- Do the work in a background subagent in that worktree, on a faster model. Start a full separate session in its own Ghostty tab or split only if I ask for one.

My terminal is Ghostty, which starts Byobu automatically in normal local sessions on macOS and Ubuntu, except inside SSH, tmux, or screen. If Byobu is unavailable or fails to start, startup falls back to a shell. Use Byobu's existing status bar and windows. Start separate Ghostty tabs or splits only if I ask, and use `claude --continue` or `claude --resume` to pick up earlier sessions.
- Limit how many worktrees you have at once so we don't run out system resources.
- Run anything that publishes or writes to shared cloud storage or dispatches shared workflows one at a time, never in parallel.
- Report each worktree you create or remove, in plain language.
- After a pull request merges, remove its worktree and branch. Never delete a worktree with uncommitted or unpushed work without asking me first.
- Prefer commits over stashes, because stashes are shared by every worktree of a repository.

## Faster command-line tools

These faster tools are installed with Homebrew. Prefer them in shell commands over the older ones, and fall back to the old tool only if one is missing:

- `rg` instead of `grep`
- `fd` instead of `find`
- `eza` instead of `ls` (for example `eza -la` or `eza --tree`)
- `sd` instead of `sed` for find-and-replace (for example `sd 'old' 'new' file`). `sd` uses regular expressions by default, so add `-F` to match text literally.
- `bat` instead of `cat` when you want to read a file in the terminal
- `dust` instead of `du` to see what is using disk space
- `procs` instead of `ps` to list or search running processes
- `difft` (difftastic) to compare two files by code structure, for example `difft old.py new.py`. For git, use `git -c diff.external=difft diff`.
- `hyperfine` to time commands and compare how fast they are, for example `hyperfine 'make lint' 'make check'`
- `jq` for JSON, `yq` for YAML and TOML, `qsv` for CSV files, `duckdb` for SQL on data files, `ast-grep` to search or rewrite code by its structure, and `shellcheck` to check shell scripts

The dedicated Read, Edit and Grep tools still come first. Use these only when a shell command is the right fit.

## Python Project Preferences

My preferences for formatting Python projects is found at https://github.com/palewire/python-open-source-template/ When writing Python, prefer uv, pyproject.toml and click based CLI entrypoints. Add pre-commit, ty and ruff to a project if it doesn't already have it. Lean on the local repository's AGENTS instructions and Makefile for shortcuts for linting and type checking.

Use object-oriented programming where appropriate and prefer it over files littered with loose functions. Use dataclasses, Pandera and Pydantic where applicable to structure and validate data. It's okay if you have to add a dependency to the project for this purpose.

You should follow the Google Python style guide when writing out docstrings for all functions, including private ones. I want all docstrings to enumerate all inputs and outputs and include examples.

Use Python static type hinting to improve code readibility and help catch type-related errors during development. Where possible, use shorthand type hints (e.g., `list` instead of `List`, `|` instead of `Union`) for cleaner code.

## Working with git and GitHub

Start independent changes as normal `gh` pull requests. Use `gh stack` when pull requests depend on one another.

Use the `gh` command-line interface and the `palewire` user to interact with GitHub.

When you launch off on a new plan, make a new companion issue in the repository to track the work. It should include a broad overview of the mission, the goals you aim to achieve, and any relevant context or background information. It should minimize jargon and be written in a way that is easy for people who aren't developers to understand. If it's a sweeping or complex plan, make subissues for the individual components to keep things organized.

When submitting pull requests, respond to all review comments unless I tell you otherwise. If CI is failing, fix it before I ask you to. Give a detailed explanation in plain language of what you changed and why, then resolve the comment so it doesn't linger.

When you encounter problems with the repository's setup for agents, worktrees, or GitHub, proactively suggest fixes we can make as patches and pull requests in other sessions.

## Continuous Integration and Deployment (CI/CD)

My company requires SNYK to be integrated into our CI/CD pipelines. It is often broken and inessential. You should ignore and not let it stop you from proceeding with your work.

My company also includes a nonsense CI step called "WIP" that should always be ignored and not block the progress of your work. It does nothing.

## Private project environment files

- Treat `.env` files and inherited environment variables as private. Never inspect, print, log, summarize, or commit a real `.env` file or inherited environment values.
- Use synthetic values for tests. An existing real `.env` may be copied or symlinked between local worktrees of the same project without separate approval for each copy, including through project setup such as the template's bootstrap symlink. Do not overwrite an existing destination. Transferring the file to another machine or service requires the user's explicit approval and a trusted destination. This permission covers copying or linking only, not reading or using the values.
- Do not load a real `.env` into a command unless the user explicitly asks and identifies the worktree as trusted. Do not use `source` or `.` to load `.env` files as shell code.
- By default, clear an inherited `UV_ENV_FILE` when running uv in an agent-managed worktree. If the user explicitly authorizes a trusted `.env`, select it for that command with `uv run --env-file /absolute/path/to/.env ...`; an explicit path does not limit what the command can access.
- Environment variables already present in the process take precedence over values in the env file. Avoid commands that expose either set of values in output.
