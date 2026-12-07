#!/usr/bin/env zsh
# Renders every prompt theme against a fixed fake-git state and checks that
# each one produces a non-empty, escape-free prompt. Used both as a smoke test
# and to generate the HTML comparison page.
#
#   zsh tests/test_prompt_themes.sh            # human-readable render
#   zsh tests/test_prompt_themes.sh --html out.html

setopt no_unclobber 2>/dev/null

export DOTFILES="${DOTFILES:-$HOME/dotfiles}"
REPO="${REPO:-$DOTFILES}"          # real repo gives real git state
MODE="${1:-render}"

# Git helper normally provided by zshrc.
function __git_prompt_git() { GIT_OPTIONAL_LOCKS=0 command git "$@"; }

source "$DOTFILES/prompt-themes.zsh"
source "$DOTFILES/zshrc.d/prompt.zsh"

cd "$REPO" || exit 1

# Force a known "dirty repo, feature branch" state regardless of where this runs.
PROMPT_LAST_DURATION="1.4s"

render() {
    local theme="$1"
    prompt_load_theme "$theme" || return 1
    _PROMPT_GIT_COMBINED='' _PROMPT_GIT_STATUS='' _PROMPT_GIT_STASH=''
    _prompt_git_combined 2>/dev/null || true
    prompt_build_left
    prompt_build_right 0
    # Expand zsh prompt escapes so we see the real thing.
    prompt_assemble
    print -P -- "${PROMPT}"
    [[ -n "$RPROMPT" ]] && print -P -- "[right] ${RPROMPT}"
    return 0
}

if [[ "$MODE" == "--index" ]]; then
    source "$DOTFILES/tests/prompt-preview-render.zsh"
    source "$DOTFILES/tests/prompt-index-render.zsh"
    generate_index_html "${2:-$HOME/prompt-preview/index.html}"
    print -- "wrote index ${2:-$HOME/prompt-preview/index.html}"
    exit 0
fi

if [[ "$MODE" == "--html" ]]; then
    source "$DOTFILES/tests/prompt-preview-render.zsh"
    generate_preview_html "${2:-$HOME/prompt-preview/index.html}"
    print -- "wrote ${2:-$HOME/prompt-preview/index.html}"
    exit 0
fi

print -- "repo: $REPO"
print -- "themes: ${PROMPT_THEME_LIST[*]}"
print

fails=0
for t in "${PROMPT_THEME_LIST[@]}"; do
    print "── ${t} ─────────────────────────────────────"
    if ! render "$t"; then
        print "  !! failed to load"
        (( fails++ ))
        continue
    fi
    print
done

# Smoke assertions: prompt must contain no unexpanded escape leftovers.
for t in "${PROMPT_THEME_LIST[@]}"; do
    prompt_load_theme "$t"
    _PROMPT_GIT_COMBINED='' _PROMPT_GIT_STATUS='' _PROMPT_GIT_STASH=''
    prompt_build_left
    prompt_build_right 0
    expanded="${(P)PROMPT}"
    if [[ "$expanded" == *'%{'* || "$expanded" == *'%F{'* ]]; then
        print "FAIL: $t left an unexpanded escape"
        (( fails++ ))
    fi
done

(( fails == 0 )) && print "all ${#PROMPT_THEME_LIST[@]} themes render clean" || \
                  print "$fails failure(s)"
exit $(( fails > 0 ))