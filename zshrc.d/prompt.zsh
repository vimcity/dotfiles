# Custom prompt segments (colors from prompt-themes.zsh)
#
# Optimizations:
#   - No PROMPT_SUBST: prompt segments computed in precmd, stored in globals
#   - Single subshell for both git calls (status + stash): 2→1 fork
#   - No subshell forks on every prompt render

zmodload zsh/datetime

export VIRTUAL_ENV_DISABLE_PROMPT=1

typeset -gF PROMPT_CMD_START=0
typeset -g PROMPT_LAST_DURATION=''

# Accumulated prompt segments (set by precmd, read by PROMPT/RPROMPT)
typeset -g _PROMPT_LEFT=''     # left prompt, first line
typeset -g _PROMPT_GIT_ROW=''  # left prompt, second line (THEME_GIT_ROW only)
typeset -g _PROMPT_RIGHT=''    # right prompt
typeset -g _PROMPT_DIR_DISPLAY=''  # dir display result (avoids subshell)
typeset -g _PROMPT_GIT_COMBINED=''  # combined git status+stash output
typeset -g _PROMPT_GIT_STATUS=''    # status --porcelain -b, split off
typeset -g _PROMPT_GIT_STASH=''     # newest stash line, split off
typeset -g _PROMPT_GIT_BRANCH=''    # current branch, for dir/worktree dedupe
typeset -g PROMPT_HAS_SHOWN=0

# ── Segment helpers (append to _PROMPT_LEFT directly, no subshells) ──

# powerline themes paint a background block; flat themes only set foreground
prompt_segment() {
    local bg="$1" fg="$2" text="$3"
    if [[ "$THEME_STYLE" == "flat" || -z "$bg" ]]; then
        # Trailing separator only — a leading one here doubled every gap.
        _PROMPT_LEFT+="%F{$fg}${text}%f "
    else
        _PROMPT_LEFT+="%K{$bg}%F{$fg} ${text} %f%k"
    fi
}

prompt_context_segment() {
    if [[ -n "$SSH_CONNECTION" ]]; then
        prompt_segment "${THEME_COLORS[ssh_bg]:-#313244}" "${THEME_COLORS[ssh_fg]:-#fab387}" "ssh:%m"
    elif [[ "$EUID" -eq 0 ]]; then
        prompt_segment "${THEME_COLORS[root_bg]:-#bf616a}" "${THEME_COLORS[root_fg]:-#f5f5f5}" "root"
    fi
}

# Show only the directory name — never a path. Hidden directories and
# paths outside $HOME are treated the same as any other: last component only.
prompt_dir_display() {
    local path="$PWD"

    if [[ "$path" == "$HOME" ]]; then
        _PROMPT_DIR_DISPLAY="~"
        return
    fi

    # :t takes the tail, but for "/" it returns an empty string.
    local tail="${path:t}"
    _PROMPT_DIR_DISPLAY="${tail:-/}"

    # A literal '%' would be read as a prompt escape, so double it.
    _PROMPT_DIR_DISPLAY="${_PROMPT_DIR_DISPLAY//\%/%%}"
}

prompt_format_duration() {
    local elapsed_ms="$1"

    if (( elapsed_ms >= 60000 )); then
        printf '%dm%02ds' $(( elapsed_ms / 60000 )) $(( (elapsed_ms % 60000) / 1000 ))
    else
        printf '%d.%01ds' $(( elapsed_ms / 1000 )) $(( (elapsed_ms % 1000) / 100 ))
    fi
}

prompt_venv_segment() {
    if [[ -n "$VIRTUAL_ENV" && "$PWD" == "${VIRTUAL_ENV:h}"* ]]; then
        prompt_segment "${THEME_COLORS[venv_bg]}" "${THEME_COLORS[venv_fg]}" "%B${VIRTUAL_ENV:t}%b"
    fi
}

# A linked worktree has a .git FILE where a normal repo has a .git directory.
# Walking up costs no forks, unlike another git invocation in the render path.
prompt_in_linked_worktree() {
    local d="$PWD"
    while true; do
        [[ -f "$d/.git" ]] && return 0
        [[ "$d" == "/" ]] && return 1
        d="${d:h}"
    done
}

prompt_dir_segment() {
    prompt_dir_display

    # Worktree directories are conventionally named after their branch, which
    # the git segment already prints. When the two match, the directory says
    # nothing the branch does not.
    if [[ -n "$_PROMPT_GIT_BRANCH" ]] && prompt_in_linked_worktree; then
        [[ "$_PROMPT_DIR_DISPLAY" == "${_PROMPT_GIT_BRANCH//\//-}" ]] && return 0
    fi

    prompt_segment "${THEME_COLORS[dir_bg]}" "${THEME_COLORS[dir_fg]}" "%B${_PROMPT_DIR_DISPLAY}%b"
}

# ── Single subshell: git calls in one fork ──
# Output format: STATUS_LINES<\x00>STASH_LINE
#
# The stash check costs ~28ms per render; worktree-heavy workflows rarely
# need it. Set PROMPT_GIT_STASH_CHECK=1 to restore the stash glyph.

_prompt_git_combined() {
    local combined_output
    if [[ -n "$PROMPT_GIT_STASH_CHECK" ]]; then
        combined_output="$({
            __git_prompt_git status --porcelain -b 2>/dev/null
            print -r $'\x00'
            __git_prompt_git stash list -1 --date=unix --format='%ct%x1f%gs' 2>/dev/null
        })" || return 1
    else
        combined_output="$(__git_prompt_git status --porcelain -b 2>/dev/null)" || return 1
        combined_output+=$'\x00'
    fi
    _PROMPT_GIT_COMBINED="${combined_output}"
    # Split once, here, so prompt_git_segment never needs a subshell.
    _PROMPT_GIT_STATUS="${_PROMPT_GIT_COMBINED%%$'\x00'*}"
    _PROMPT_GIT_STASH="${_PROMPT_GIT_COMBINED##*$'\x00'}"

    local -a branch_src
    branch_src=("${(@f)_PROMPT_GIT_STATUS}")
    if (( ${#branch_src[@]} )); then
        local bl="${branch_src[1]#\#\# }"
        local b="${bl%%...*}"
        b="${b%% *}"
        [[ "$b" == "HEAD" || -z "$b" ]] && b="detached"
        _PROMPT_GIT_BRANCH="$b"
    else
        _PROMPT_GIT_BRANCH=''
    fi
}

# ── Parse combined output ──

# _PROMPT_GIT_STATUS / _PROMPT_GIT_STASH are split off in _prompt_git_combined.
# Deliberately no accessor helpers here: $(helper) forks a subshell, and this
# path runs on every single prompt render.

prompt_git_segment() {
    local -a lines branch_line branch segment
    local has_staged=0 has_unstaged=0 line xy week_seconds=604800

    # No git data = not in a repo, skip silently
    [[ -n "$_PROMPT_GIT_COMBINED" ]] || return 0

    lines=("${(@f)_PROMPT_GIT_STATUS}")
    [[ ${#lines[@]} -eq 0 ]] && return

    branch="${_PROMPT_GIT_BRANCH//\%/%%}"
    [[ -z "$branch" ]] && branch="detached"
    branch_line="${lines[1]#\#\# }"

    segment=""
    [[ -n "$THEME_GIT_GLYPH" ]] && \
        segment+="%F{${THEME_COLORS[git_icon]}}${THEME_GIT_GLYPH} %f"
    segment+="%F{${THEME_COLORS[git_fg]}}%B${branch}%b%f"

    # Ahead/behind/dirty/stash markers are format-independent.
    if [[ "$branch_line" =~ 'ahead ([0-9]+)' ]]; then
        segment+=" %F{${THEME_COLORS[git_ahead]}}${THEME_AHEAD_GLYPH}${match[1]}%f"
    fi

    if [[ "$branch_line" =~ 'behind ([0-9]+)' ]]; then
        segment+=" %F{${THEME_COLORS[git_behind]}}${THEME_BEHIND_GLYPH}${match[1]}%f"
    fi

    for line in "${lines[@]:1}"; do
        [[ -z "$line" ]] && continue
        xy="${line[1,2]}"
        if [[ "$xy" == '??' ]]; then
            has_unstaged=1; continue
        fi
        [[ "${xy[1]}" != ' ' ]] && has_staged=1
        [[ "${xy[2]}" != ' ' ]] && has_unstaged=1
    done

    (( has_staged )) && segment+=" %F{${THEME_COLORS[git_added]}}${THEME_ADDED_GLYPH}%f"
    (( has_unstaged )) && segment+=" %F{${THEME_COLORS[git_modified]}}${THEME_MODIFIED_GLYPH}%f"

    # Parse stash from combined output
    local stash_output="$_PROMPT_GIT_STASH" stash_epoch stash_subject
    if [[ -n "$stash_output" ]]; then
        stash_epoch="${stash_output%%$'\x1f'*}"
        stash_subject="${stash_output#*$'\x1f'}"
        if [[ -n "$stash_epoch" && -n "$stash_subject" ]] &&
           (( EPOCHSECONDS - stash_epoch <= week_seconds )); then
            stash_subject="${stash_subject#*: }"
            stash_subject="${stash_subject//\%/%%}"
            segment+=" %F{${THEME_COLORS[git_stash]}}${THEME_STASH_GLYPH} ${stash_subject}%f"
        fi
    fi

    prompt_segment "${THEME_COLORS[git_bg]}" "${THEME_COLORS[git_fg]}" "$segment"
}

# ── Build prompt segments into globals (no subshells) ──

prompt_build_left() {
    _PROMPT_LEFT=''
    _PROMPT_GIT_ROW=''
    prompt_context_segment
    prompt_dir_segment
    prompt_venv_segment

    if (( THEME_GIT_ROW )); then
        # Git gets its own row: build into a temp buffer, then move it over.
        local main_row="$_PROMPT_LEFT"
        _PROMPT_LEFT=''
        prompt_git_segment
        _PROMPT_GIT_ROW="$_PROMPT_LEFT"
        _PROMPT_LEFT="$main_row"
    else
        prompt_git_segment
    fi
}

# Appends one right-prompt piece to _PROMPT_RIGHT (no subshell).
prompt_right_piece() {
    local text="$1" fg="${2:-${THEME_COLORS[right_fg]}}"
    if [[ "$THEME_STYLE" == "flat" || -z "${THEME_COLORS[right_bg]}" ]]; then
        _PROMPT_RIGHT+="%F{$fg}${text}%f "
    else
        _PROMPT_RIGHT+=" %K{${THEME_COLORS[right_bg]}}%F{$fg} ${text} %f%k"
    fi
}

prompt_build_right() {
    local last_status="$1"
    _PROMPT_RIGHT=''

    if [[ -n "$PROMPT_LAST_DURATION" ]]; then
        prompt_right_piece "${PROMPT_LAST_DURATION}"
    fi

    # jobstates is a zsh special associative array of live jobs — counting it
    # costs nothing, where $(jobs -p | wc -l) cost a fork plus two processes.
    local count=${#jobstates[@]}
    if (( count > 0 )); then
        prompt_right_piece "${count}"
    fi

    if [[ "$last_status" -ne 0 ]]; then
        prompt_right_piece "${THEME_ERROR_GLYPH} ${last_status}" "${THEME_COLORS[error_fg]}"
    fi
}

# ── Precmd: compute everything once per render ──

prompt_precmd() {
    local last_status="$?"

    if (( PROMPT_CMD_START > 0 )); then
        local elapsed_ms=$(( ( EPOCHREALTIME - PROMPT_CMD_START) * 1000 ))
        if (( elapsed_ms >= 1200 )); then
            PROMPT_LAST_DURATION="$(prompt_format_duration "$elapsed_ms")"
        else
            PROMPT_LAST_DURATION=''
        fi
        PROMPT_CMD_START=0
    else
        PROMPT_LAST_DURATION=''
    fi

    # Add a spacer before subsequent prompts, not before the initial prompt.
    if (( PROMPT_HAS_SHOWN )); then
        print
    else
        PROMPT_HAS_SHOWN=1
    fi

    # Single subshell for both git calls, then build all segments (no more $())
    _PROMPT_GIT_COMBINED='' _PROMPT_GIT_STATUS='' _PROMPT_GIT_STASH=''
    _PROMPT_GIT_BRANCH=''
    _prompt_git_combined 2>/dev/null || _PROMPT_GIT_COMBINED=''
    prompt_build_left
    prompt_build_right "$last_status"

    prompt_assemble
}

# Assemble PROMPT/RPROMPT from the already-computed segment globals.
# Split out so tests and previews can render a prompt without running precmd.
prompt_assemble() {
    local prompt_char_color="${THEME_COLORS[prompt_char]}"
    local rows="${_PROMPT_LEFT}"
    [[ -n "$_PROMPT_GIT_ROW" ]] && rows+=$'\n'"${_PROMPT_GIT_ROW}"
    PROMPT="${rows}"$'\n'"%F{${prompt_char_color}}${THEME_PROMPT_CHAR}%f "
    RPROMPT="${_PROMPT_RIGHT}"
}

prompt_preexec() {
    PROMPT_CMD_START=$EPOCHREALTIME
}

autoload -Uz add-zsh-hook
add-zsh-hook precmd prompt_precmd
add-zsh-hook preexec prompt_preexec
