# AGENTS.md

Guidance for coding agents working in this dotfiles repository.

## Dotfiles scope (axiom)

These dotfiles are the common software and configuration I want on any
machine — personal laptops, home lab, tablets. Keep them generic:

- No work-related tooling, endpoints, or references to my employer, work
  repos, or machine-specific usernames. Work-only helpers live outside the
  repo: `~/.zshrc.local` (gitignored), `~/.local/bin`, or `~/.pi/agent`
  machine-local config.
- No hardcoded absolute paths with usernames; derive from `$HOME` or read
  environment variables that are set per machine.
- Don't advertise where these dotfiles are used (e.g. "work laptop"); the
  repo should read as a neutral personal setup.

## Daily stack

| Layer | Tool | Notes |
| ------- | ------ | ------- |
| Multiplexer | **Rex** | Primary terminal workflow; `rex/` |
| Coding agent | **Pi** | Primary agent; config in `pi/`, skills, `SYSTEM.md` |
| IDE agent | **Cursor Agent** | When user works in Cursor |
| Optional CLI | **Codex** | used directly (no dotfile module); secondary to Pi |

Rex + Pi workflow is documented in **README.md** and **workflow/README.md**. `bin/org-task` is narrow Org/session glue with Pi, Codex and Claude adapters; Org owns intent/status, native harnesses own transcripts, and Rex owns terminals. Do not add a competing transcript store, general-purpose orchestration service, or compression middleware.

## Local LLM (Splash)

**Setup:** Splash on Apple Silicon, serving the installed Hugging Face GGUF model at `http://127.0.0.1:8001/v1`. Start/stop with `splash-start` / `splash-stop`; model files and drafts are cached by Hugging Face.

## Repository Overview

This repo is a personal macOS dotfiles setup, not a compiled application.
Most changes are configuration edits, shell functions, Rex scripts, or Neovim plugin specs.

Primary areas:

- `zshrc` + `zshrc.d/` - shell environment split into modules (prompt, splash, herdr, helpers)
- `install.sh` - bootstrap script and symlink setup
- `nvim/` - LazyVim-based Neovim config in Lua
- `pi/` - Pi agent extensions, skills, themes, SYSTEM.md
- `bin/note` - durable bullets → `~/Documents/org/notes.md`
- `bin/nvim-serve` - resident headless nvim server; rex org popups attach via `--remote-ui` to skip the nvim boot (restart it after nvim config/plugin changes)
- `rex/` - primary multiplexer configuration; `herdr/` remains optional legacy/reference config
- `workflow/`, `bin/org-task` - portable Org task/session core; focused tests in `tests/test_org_task.py`
- `atuin/`, `fastfetch/`, `yazi/`, `qutebrowser/` - tool-specific config

## Build, Lint, and Test Commands

There is no repo-wide build pipeline or CI command. Focused tests live under `tests/`; validation otherwise is file-type specific.

### Core Validation

Run from repo root:

```bash
./install.sh                        # preview packages for the current platform
bash -n install.sh                  # validate install script syntax
zsh -n zshrc                        # validate zsh config syntax
bash -n bin/note                    # shell script syntax
python3 -m unittest discover -s tests -p 'test_*.py'
python3 -m py_compile qutebrowser/config.py
nvim -c "checkhealth"              # manual Neovim health check
```

Notes:

- `./install.sh apply` and `./install.sh --bootstrap` change the local machine; do not run it unless the task explicitly needs installation behavior tested.
- `nvim -c "checkhealth"` is a manual verification step after Neovim or plugin changes.

### Single-File / Targeted Checks

Use the smallest relevant command for the file you changed:

```bash
bash -n install.sh
zsh -n zshrc
python3 -m py_compile qutebrowser/config.py
```

For changes to the Org task workflow, run the focused Python suite above. Other changes should use the smallest relevant file or subsystem check.

### Formatter / Linter Tools In Use

These are present in the repo or editor config, but not enforced by a single root command:

- Lua: `stylua` (`nvim/stylua.toml` sets 2 spaces, width 120)
- Shell: `shellcheck`, `shfmt` are installed through Mason for Neovim workflows
- Python: `ruff`/`pyright` hints appear in `qutebrowser/config.py`
- Neovim formatting is primarily editor-driven through Conform and LSPs

Use them only when relevant to the file you touched and when available in the environment.

## Code Style Guidelines

### General

- Prefer small, local edits that preserve the existing file structure
- Match the style already used in the file before introducing a new pattern
- Keep comments sparse; add them only when the intent is not obvious
- Preserve user-specific behavior and cross-machine setup assumptions
- Never hardcode secrets, tokens, hardcoded paths with user or work-only settings into tracked files

### Shell (`zshrc`, `zshrc.d/*.zsh`, `install.sh`, `herdr/scripts/*.sh`)

- Use 4-space indentation in shell functions and conditionals
- Quote variable expansions: `"$var"`
- Prefer `[[ ... ]]` in Bash/Zsh conditionals when practical
- Use lowercase snake_case for function names
- Use uppercase names for true constants or exported config values
- Keep helper functions near the logic that uses them
- Prefer early returns / exits for invalid state
- Use `set -e` or `set -euo pipefail` for standalone scripts
- Print actionable messages for user-facing install or helper scripts

### Lua (`nvim/`)

- Use 2-space indentation
- Keep lines within the existing `stylua` width of 120 where practical
- Plugin files should return a Lua table spec
- Prefer one plugin or one cohesive feature per file under `nvim/lua/plugins/`
- Use descriptive `desc` values for keymaps and user commands
- Prefer local variables over globals
- Use `require(...)` inline when only used once; localize when reused
- Favor `vim.notify(...)` for user-visible failures inside commands/config
- Use `pcall(...)` around optional integrations that may not exist

### Python (`qutebrowser/`)

- Follow existing 4-space indentation
- Keep assignments direct and declarative; this config is mostly top-level settings
- Preserve qutebrowser globals like `config` and `c`
- Respect inline file directives such as `# ruff: noqa` and `# pyright: ...`
- Prefer small grouped sections with short explanatory comments

### TypeScript (`pi/extensions/*.ts`)

- Use ESM syntax and explicit type imports when available
- Keep functions small and side effects obvious
- Annotate exported plugin objects/functions with concrete types
- Prefer async helpers for shell interactions and wrap external calls in `try/catch`
- Fail softly for environment-dependent integrations like Herdr

### TOML / YAML / JSON Config

- Keep keys grouped by feature
- Preserve existing ordering unless reordering materially improves clarity
- Match the file's current quoting and spacing style
- Avoid unnecessary reformatting of large config blocks

## Imports, Dependencies, and Naming

- Do not add new dependencies unless the task clearly requires them
- Prefer built-in tool capabilities and existing plugins over new packages
- Keep file names descriptive and feature-oriented, especially in `nvim/lua/plugins/`
- Neovim plugin modules generally use lowercase filenames like `colorscheme.lua`, `neotest.lua`, `project.lua`
- Shell functions should be verb-oriented and readable at call sites

## Cross-machine dependencies

- When a change needs a package useful on another machine, update the installation path in the same change. Put shared OS packages in `packages.json` with the right platform/profile mappings; `install.sh` reads that manifest through `bin/dotfiles-packages`. Do not duplicate entries in the legacy package lists. Keep optional and OS-specific tools out of `base`.
- For prerequisites outside the package manifest (such as a runtime manager or plugin bootstrap), wire them into `install.sh` only where appropriate, or document the explicit install step and why it is separate. Test the affected package plans without installing on the host.

## Error Handling

- Shell: validate prerequisites before destructive operations; exit early on failure
- Lua: notify clearly when commands cannot proceed; avoid crashing startup on optional tools
- TypeScript: wrap process interactions in `try/catch`
- Python config: keep it declarative; avoid complex control flow unless necessary

## Editing Guidance

- Keep Catppuccin-based theming consistent unless the task explicitly changes theme direction
- Use `.zshrc.local`-style local overrides for machine-specific values, not tracked files
- For Neovim changes, prefer existing LazyVim conventions over custom bootstrap logic

- For shell changes, avoid slowing startup with eager initialization when lazy loading is already used

## Practical Workflow For Agents

1. Identify the subsystem you are touching
2. Read neighboring config before editing
3. Make the smallest coherent change
4. Run the narrowest validation command that matches the change
5. Mention any manual verification the user should do in the target app

## Important Notes

- This repo may contain local-environment assumptions; preserve them unless the task is explicitly portability-focused
- `install.sh` defaults to a preview; `apply` and `--bootstrap` can change the host machine.
- Repo guidance currently lives in `AGENTS.md`; `CLAUDE.md` just points back here
