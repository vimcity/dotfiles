# ===========================================
# Prompt Theme System
# ===========================================
# Every theme fills the same THEME_COLORS map plus three layout flags, so
# zshrc.d/prompt.zsh needs no changes to switch between them.
#
#   THEME_STYLE     powerline | flat     (background blocks vs. bare text)
#   THEME_GIT_ROW   1 = git on its own line below the dir, 0 = inline
#   THEME_GIT_GLYPH icon prefix for the branch, empty to suppress
#
# Switch at runtime with:  prompt-theme <name>
# List available with:     prompt-themes

export PROMPT_THEME="outrun-dusk"

declare -A THEME_COLORS
declare -g THEME_STYLE="powerline"
declare -g THEME_GIT_ROW=1
declare -g THEME_GIT_GLYPH=''
declare -g THEME_PROMPT_CHAR='$'
declare -g THEME_ADDED_GLYPH=''
declare -g THEME_MODIFIED_GLYPH=''
declare -g THEME_STASH_GLYPH=''
declare -g THEME_ERROR_GLYPH=''
declare -g THEME_AHEAD_GLYPH=''
declare -g THEME_BEHIND_GLYPH=''
# Remembered so `prompt-theme` does not silently reset a chosen glyph set.
declare -g PROMPT_GLYPH_SET="nerd"

# Glyph sets. Nerd Font is the default (you run JetBrainsMono NF); cassette
# swaps to plain ASCII so the prompt survives a bare terminal over SSH.
# Three coherent glyph sets. Every codepoint below is verified present in
# JetBrainsMono NF (see tests/check_glyphs.py); two glyphs the prompt used to
# hardcode were NOT in the font and rendered as tofu: U+2718 (heavy ballot X,
# the exit-code marker) and U+21A1 (upwards arrow, the "ahead" marker).

# Default: one Nerd Font branch icon, plain punctuation for the rest.
prompt_glyphs_nerd() {
    THEME_GIT_GLYPH=$'\uf418'        # branch
    THEME_ADDED_GLYPH=$'\u25cf'      # staged      (●)
    THEME_MODIFIED_GLYPH=$'\u0021'   # modified    (!)
    THEME_STASH_GLYPH=$'\u2261'      # stashed     (≡)
    THEME_AHEAD_GLYPH=$'\u2191'      # ahead       (↑)  was U+21A1, missing
    THEME_BEHIND_GLYPH=$'\u2193'     # behind      (↓)
    THEME_ERROR_GLYPH=$'\u2717'      # bad exit    (✗)  was U+2718, missing
}

# All Nerd Font icons, no punctuation at all.
prompt_glyphs_icons() {
    THEME_GIT_GLYPH=$'\uf418'        # branch
    THEME_ADDED_GLYPH=$'\uf0c6'      # staged      (floppy)
    THEME_MODIFIED_GLYPH=$'\uf040'   # modified    (pencil)
    THEME_STASH_GLYPH=$'\uf187'      # stashed     (archive)
    THEME_AHEAD_GLYPH=$'\uf062'      # ahead       (arrow up)
    THEME_BEHIND_GLYPH=$'\uf063'     # behind      (arrow down)
    THEME_ERROR_GLYPH=$'\uf057'      # bad exit    (times circle)
}
prompt_glyphs_ascii() {
    THEME_GIT_GLYPH=''
    THEME_ADDED_GLYPH='+'
    THEME_MODIFIED_GLYPH='*'
    THEME_STASH_GLYPH='='
    THEME_AHEAD_GLYPH='+'
    THEME_BEHIND_GLYPH='-'
    THEME_ERROR_GLYPH='x'
}

# ─── Catppuccin Frappé (default, unchanged behaviour) ───

define_catppuccin_theme() {
    THEME_STYLE="powerline"
    THEME_GIT_ROW=1
    THEME_PROMPT_CHAR='$'
    THEME_GIT_GLYPH=''
    prompt_glyphs_nerd
    THEME_COLORS=(
        [name]="catppuccin"
        [description]="Current Frappé powerline — pink dir block, violet git block"

        [dir_bg]="#91a4fa"
        [dir_fg]="#303446"
        [git_bg]="#292c3c"
        [git_fg]="#bd93f9"
        [git_icon]="#a6d189"
        [venv_bg]="#414559"
        [venv_fg]="#a6d189"

        [git_added]="#a6d189"
        [git_modified]="#e5c890"
        [git_deleted]="#e78284"
        [git_renamed]="#8caaee"
        [git_unmerged]="#e78284"
        [git_untracked]="#ef9f76"
        [git_ahead]="#81c8be"
        [git_behind]="#99d1db"
        [git_stash]="#85c1dc"

        [right_bg]="#414559"
        [right_fg]="#e5c890"
        [error_fg]="#e78284"
        [prompt_char]="#ef9f76"
    )
}

define_cassette_theme() {
    THEME_STYLE="flat"
    THEME_GIT_ROW=0
    THEME_PROMPT_CHAR='$'
    prompt_glyphs_ascii
    THEME_GIT_GLYPH=''
    THEME_COLORS=(
        [name]="cassette"
        [description]="Monochrome amber, no glyphs at all — survives any terminal or SSH hop"

        [dir_bg]=""
        [dir_fg]="#e5c890"
        [git_bg]=""
        [git_fg]="#ff8c42"
        [git_icon]="#737994"
        [venv_bg]=""
        [venv_fg]="#a6d189"

        [git_added]="#a6d189"
        [git_modified]="#ffd369"
        [git_deleted]="#ff6b8a"
        [git_renamed]="#8caaee"
        [git_unmerged]="#ff6b8a"
        [git_untracked]="#ff8c42"
        [git_ahead]="#ffd369"
        [git_behind]="#e5c890"
        [git_stash]="#a5adce"

        [right_bg]=""
        [right_fg]="#e5c890"
        [error_fg]="#ff6b8a"
        [prompt_char]="#ffd369"
    )
}

# ─── Muted Outrun ───
# "Eye-popping but not neon": each theme carries one anchor hue pulled to roughly
# 0.6 HSL saturation, with the rest desaturated toward Catppuccin text (#c6d0f5).
# Every foreground below measures 4.9:1 or better against the Frappé base #303446,
# so nothing needs squinting. Block backgrounds darken the hue while keeping ~0.40
# saturation (L 0.28 in HLS) — blending toward mantle instead would gray warm hues
# into brown. CT text still measures 4.5:1+ on every block.

define_outrun_dusk_theme() {
    THEME_STYLE="flat"
    THEME_GIT_ROW=0
    THEME_PROMPT_CHAR='➜'
    prompt_glyphs_nerd
    THEME_COLORS=(
        [name]="outrun-dusk"
        [description]="Blue path, dusty magenta git, coral caret. One anchor hue, rest pastel."

        [dir_bg]=""
        [dir_fg]="#91a4fa"
        [git_bg]=""
        [git_fg]="#e286c2"
        [git_icon]="#b396fa"
        [venv_bg]=""
        [venv_fg]="#a6d189"

        [git_added]="#a6d189"
        [git_modified]="#e2c2a8"
        [git_deleted]="#e0999c"
        [git_renamed]="#a5adce"
        [git_unmerged]="#e0999c"
        [git_untracked]="#dab2bf"
        [git_ahead]="#9cd2ee"
        [git_behind]="#dab8e4"
        [git_stash]="#92e8bd"

        [right_bg]=""
        [right_fg]="#a5adce"
        [error_fg]="#e0999c"
        [prompt_char]="#dab2bf"
    )
}

define_outrun_sunset_theme() {
    THEME_STYLE="powerline"
    THEME_GIT_ROW=1
    THEME_PROMPT_CHAR='➜'
    prompt_glyphs_nerd
    THEME_COLORS=(
        [name]="outrun-sunset"
        [description]="Deep coral and violet blocks with rosewater text. Outrun at low volume."

        [dir_bg]="#64352b"
        [dir_fg]="#f2d9db"
        [git_bg]="#432b64"
        [git_fg]="#b9a7f8"
        [git_icon]="#e286c2"
        [venv_bg]="#414559"
        [venv_fg]="#a6d189"

        [git_added]="#a6d189"
        [git_modified]="#e2c2a8"
        [git_deleted]="#e0999c"
        [git_renamed]="#a2aefa"
        [git_unmerged]="#e0999c"
        [git_untracked]="#dab2bf"
        [git_ahead]="#9cd2ee"
        [git_behind]="#dab8e4"
        [git_stash]="#b9a7f8"

        [right_bg]="#432b64"
        [right_fg]="#dab8e4"
        [error_fg]="#e0999c"
        [prompt_char]="#e2a5a8"
    )
}

define_outrun_highway_theme() {
    THEME_STYLE="flat"
    THEME_GIT_ROW=0
    THEME_PROMPT_CHAR='➜'
    prompt_glyphs_nerd
    THEME_COLORS=(
        [name]="outrun-highway"
        [description]="Seafoam anchor with dusty amber git. Coast road at dusk, calmest of the set."

        [dir_bg]=""
        [dir_fg]="#7ad0d2"
        [git_bg]=""
        [git_fg]="#e2c2a8"
        [git_icon]="#91d0dd"
        [venv_bg]=""
        [venv_fg]="#a6d189"

        [git_added]="#a6d189"
        [git_modified]="#e2c2a8"
        [git_deleted]="#e0999c"
        [git_renamed]="#a2aefa"
        [git_unmerged]="#e0999c"
        [git_untracked]="#dab2bf"
        [git_ahead]="#7ad0d2"
        [git_behind]="#91d0dd"
        [git_stash]="#a2aefa"

        [right_bg]=""
        [right_fg]="#a5adce"
        [error_fg]="#e0999c"
        [prompt_char]="#91d0dd"
    )
}

define_outrun_noir_theme() {
    THEME_STYLE="powerline"
    THEME_GIT_ROW=1
    THEME_PROMPT_CHAR='➜'
    prompt_glyphs_nerd
    THEME_COLORS=(
        [name]="outrun-noir"
        [description]="Muted violet anchor over deep periwinkle and cyan blocks. Most contrast here."

        [dir_bg]="#2b3164"
        [dir_fg]="#b6c1f7"
        [git_bg]="#2b6064"
        [git_fg]="#9cd2ee"
        [git_icon]="#b396fa"
        [venv_bg]="#414559"
        [venv_fg]="#a6d189"

        [git_added]="#a6d189"
        [git_modified]="#e2c2a8"
        [git_deleted]="#e0999c"
        [git_renamed]="#a2aefa"
        [git_unmerged]="#e0999c"
        [git_untracked]="#dab2bf"
        [git_ahead]="#9cd2ee"
        [git_behind]="#dab8e4"
        [git_stash]="#b396fa"

        [right_bg]="#2b3164"
        [right_fg]="#b6c1f7"
        [error_fg]="#e0999c"
        [prompt_char]="#d3afde"
    )
}

define_outrun_rose_theme() {
    THEME_STYLE="flat"
    THEME_GIT_ROW=0
    THEME_PROMPT_CHAR='➜'
    prompt_glyphs_nerd
    THEME_COLORS=(
        [name]="outrun-rose"
        [description]="Dusty amber anchor, rosewood path, coral git. Warm end of the spectrum."

        [dir_bg]=""
        [dir_fg]="#e2c2a8"
        [git_bg]=""
        [git_fg]="#dab8e4"
        [git_icon]="#e286c2"
        [venv_bg]=""
        [venv_fg]="#a6d189"

        [git_added]="#a6d189"
        [git_modified]="#e2c2a8"
        [git_deleted]="#e0999c"
        [git_renamed]="#a2aefa"
        [git_unmerged]="#e0999c"
        [git_untracked]="#dab2bf"
        [git_ahead]="#9cd2ee"
        [git_behind]="#dab8e4"
        [git_stash]="#e286c2"

        [right_bg]=""
        [right_fg]="#a5adce"
        [error_fg]="#e0999c"
        [prompt_char]="#e2addc"
    )
}

# ─── Registry ───

typeset -ga PROMPT_THEME_LIST=(
    outrun-dusk outrun-sunset outrun-highway outrun-noir outrun-rose
    catppuccin cassette
)


prompt_load_theme() {
    case "$1" in
        catppuccin)       define_catppuccin_theme ;;
        cassette)         define_cassette_theme ;;
        outrun-dusk)      define_outrun_dusk_theme ;;
        outrun-sunset)    define_outrun_sunset_theme ;;
        outrun-highway)   define_outrun_highway_theme ;;
        outrun-noir)      define_outrun_noir_theme ;;
        outrun-rose)      define_outrun_rose_theme ;;
        *) return 1 ;;
    esac
    export PROMPT_THEME="$1"
    # Themes ship a default glyph set; restore the one the user last chose.
    prompt-glyphs "$PROMPT_GLYPH_SET" >/dev/null
}

# Rebuild the prompt in place after a switch, so no re-source is needed.
prompt-theme() {
    local want="${1:-$PROMPT_THEME}"
    if ! prompt_load_theme "$want"; then
        print -ru2 -- "prompt-theme: unknown theme '$want'"
        print -ru2 -- "available: ${PROMPT_THEME_LIST[*]}"
        return 1
    fi
    print -- "prompt theme → ${PROMPT_THEME} (${THEME_COLORS[description]})"
    (( $+functions[prompt_precmd] )) && prompt_precmd
}

# Switch the marker glyph set for the current theme.
prompt-glyphs() {
    local want="${1:-nerd}"
    case "$want" in
        nerd)  prompt_glyphs_nerd ;;
        icons) prompt_glyphs_icons ;;
        ascii) prompt_glyphs_ascii ;;
        *)
            print -ru2 -- "prompt-glyphs: unknown set '$want' (nerd | icons | ascii)"
            return 1
            ;;
    esac
    PROMPT_GLYPH_SET="$want"
    print -- "glyph set → ${want}"
    (( $+functions[prompt_precmd] )) && prompt_precmd
}

prompt-themes() {
    local t cur="$PROMPT_THEME"
    for t in "${PROMPT_THEME_LIST[@]}"; do
        prompt_load_theme "$t" >/dev/null 2>&1 || continue
        if [[ "$t" == "$cur" ]]; then
            print -- "  * ${t}"
        else
            print -- "    ${t}"
        fi
        print -- "      ${THEME_COLORS[description]}"
    done
    prompt_load_theme "$cur" >/dev/null 2>&1
}

get_theme_color() {
    echo "${THEME_COLORS[$1]}"
}

# Default on startup.
prompt_load_theme "${PROMPT_THEME:-catppuccin}"
# Tab completion: prompt-theme <TAB>
if (( $+functions[compdef] )); then
    prompt-theme-completion() {
        local -a names
        names=("${PROMPT_THEME_LIST[@]}")
        compadd -- $names
    }
    compdef prompt-theme-completion prompt-theme
fi
