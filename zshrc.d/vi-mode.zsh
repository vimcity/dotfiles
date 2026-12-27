# Vi mode and terminal cursor shape

typeset -g _VI_CURSOR_MODE=''

vi_cursor_apply() {
    local mode="$1"
    [[ "$mode" == "$_VI_CURSOR_MODE" ]] && return
    _VI_CURSOR_MODE="$mode"

    print -rn -- $'\033]12;#c6d0f5\007'

    if [[ "$mode" == insert ]]; then
        print -rn -- $'\033[6 q'
    else
        print -rn -- $'\033[2 q'
    fi
}

vi_cursor_keymap() {
    if [[ "$KEYMAP" == vicmd ]]; then
        vi_cursor_apply normal
    else
        vi_cursor_apply insert
    fi
}

bindkey -v
KEYTIMEOUT=1

zle-line-init() {
    vi_cursor_apply insert
}
zle-line-finish() {
    vi_cursor_apply normal
}
zle -N zle-line-init
zle -N zle-line-finish

vi-cmd-mode-cursor() {
    zle vi-cmd-mode
    vi_cursor_apply normal
}
zle -N vi-cmd-mode-cursor
bindkey -M viins '^[' vi-cmd-mode-cursor

zle-keymap-select() {
    vi_cursor_keymap
}
zle -N zle-keymap-select

cursor_precmd() {
    vi_cursor_keymap
}
add-zsh-hook precmd cursor_precmd

# Keep the standard vi find/till motions, plus ergonomic lowercase Alt aliases.
# Alt-f/Alt-t find toward the previous character without requiring Shift.
bindkey -M vicmd '^[f' vi-find-prev-char
bindkey -M vicmd '^[t' vi-find-prev-char-skip

# Support terminals that send DEL for Backspace.
bindkey -M viins '^?' vi-backward-delete-char
bindkey -M viins '^[^?' vi-backward-kill-word

bindkey -M viins '^R' atuin-search
bindkey -M vicmd 'A' undefined-key

# Backspace deletes newlines in vi insert mode — lets you edit multiline pastes
vi-backspace-newline() {
    local pos=$CURSOR
    if (( pos > 0 )) && [[ "${LBUFFER[pos]}" == $'\n' ]]; then
        LBUFFER="${LBUFFER:0:$((pos-1))}${LBUFFER:$pos}"
        CURSOR=$((pos - 1))
    else
        zle vi-backward-delete-char
    fi
}
zle -N vi-backspace-newline
bindkey -M viins '^?' vi-backspace-newline
bindkey -M viins '^[^H' vi-backspace-newline
