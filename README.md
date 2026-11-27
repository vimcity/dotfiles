# Dotfiles

Personal macOS development environment configuration.

## Daily workflow

- **Rex** manages terminal sessions, tabs, and panes; see [`rex/README.md`](rex/README.md).
- **Pi** is the primary coding agent.
- **Neovim** is configured with LazyVim, Orgmode, and optional AI integrations.
- **Herdr** remains available as an optional legacy configuration.

Org owns task status, native agent harnesses own conversations, and Rex owns terminals. See [`workflow/README.md`](workflow/README.md) for task delegation and recovery.

## Install

```sh
cd ~/dotfiles
./install.sh
```

The installer links supported configurations and installs Oh My Zsh plugins. It changes the local machine; review `install.sh` before running it.

## Configuration map

- `zshrc`, `zshrc.d/` — shell, prompt, aliases, and local tool integrations
- `nvim/` — Neovim configuration
- `pi/` — Pi settings, extensions, skills, and themes
- `rex/` — Rex configuration and documentation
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
