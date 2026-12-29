#!/usr/bin/env bash

set -euo pipefail

org_path="${ORG_PATH:-$HOME/Documents/org}"
export ORG_PATH="$org_path"
cd "$org_path"

nvim_serve="${NVIM_SERVE_BIN:-$(command -v nvim-serve || echo "$HOME/dotfiles/bin/nvim-serve")}"

# Replace the wrapper so Rex detects Neovim and forwards split-navigation keys.
exec "$nvim_serve" ui-exec 'require("orgmode").agenda:open_by_key("a")' \
    env NVIM_ORG_POPUP=1 NVIM_NO_DASHBOARD=1 nvim \
    '+lua require("orgmode").agenda:open_by_key("a")'
