#!/usr/bin/env bash

set -euo pipefail

org_path="${ORG_PATH:-$HOME/Documents/org}"
export ORG_PATH="$org_path"
cd "$org_path"

# Capture is an interactive editing session: it always gets a throwaway nvim
# instance, never the resident server (shared state stacked captures and
# refiled abandoned notes).
exec env NVIM_ORG_POPUP=1 NVIM_NO_DASHBOARD=1 nvim \
    '+lua require("orgmode").action("capture.open_template_by_shortcut", "t")'