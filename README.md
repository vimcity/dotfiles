# Dotfiles

Personal macOS development environment configuration.

## Daily workflow

- **Rex** manages terminal sessions, tabs, and panes; see the `rex` skill for usage.
- **Pi** is the primary coding agent.
- **Neovim** is configured with LazyVim, Orgmode, and optional AI integrations.
- **Herdr** remains available as an optional legacy configuration.

Org owns task status, native agent harnesses own conversations, and Rex owns terminals. See [`workflow/README.md`](workflow/README.md) for task delegation and recovery.

## Code review

- **Local Git:** `lz` for status and staging, `lzlog` for a wider commit log and diff.
- **Last agent prompt:** In Rex, focus the Pi pane and press `Ctrl-Space`, then `Shift-R` to open its last completed patch in a split. Existing Pi sessions need `/reload` once, before sending the next prompt. Annotate in tuicr, then `:clip` and paste the notes back into Pi.
- **PR triage:** `tuicr inbox` finds PRs by title and repo; `Enter` opens a review. When you need LSP or code navigation, `:copy-url` in tuicr and `:Atlas review <url>` in Neovim open the same PR with AtlasDiff's inline layout. `<leader>gp` picks a PR in the current repo.

The Pi checkpoint hook compares worktree contents before Pi starts and after the run settles, including nonignored untracked files. It does not change your staging area or create commits. It measures the whole run (including queued follow-ups), not who made each edit; ignored untracked files, index-only edits, and edits inside submodules are outside its scope. The patch is local and temporary, not part of the conversation: it is replaced on the next prompt and removed when the Pi session closes or reloads.

## Install

```sh
cd ~/dotfiles
bin/dotfiles-packages plan base
```

Package intent lives in `packages.json`; `bin/dotfiles-packages` previews platform-specific package commands by default. Use its explicit `apply` action only after reviewing the plan. It does not run system upgrades or install every app present on another machine.

`./install.sh` is the older configuration-linking/bootstrap script for macOS and Debian/Ubuntu. It is not supported on Arch/Andromarchy and may replace configuration paths. Read `docs/portability.md` before applying profiles or linking dotfiles on another system.

## Configuration map

- `zshrc`, `zshrc.d/` — shell, prompt, aliases, and local tool integrations
- `nvim/` — Neovim configuration
- `pi/` — Pi settings, extensions, skills, and themes
- `rex/` — Rex configuration
- `workflow/`, `bin/org-task` — shared Org task workflow
- `ghostty/`, `atuin/`, `qutebrowser/`, `yazi/`, `fastfetch/` — application configuration

## Org notifications (macOS)

`bin/org-notify` checks scheduled Org tasks and sends a macOS notification when they are due. Install its launchd agent to check once a minute:

```sh
org-notify test
org-notify install
org-notify uninstall
```

See `bin/org-notify` for options, including `ORG_PATH`.
