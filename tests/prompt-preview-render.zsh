#!/usr/bin/env zsh
# Converts a zsh PROMPT string (with %F{}/%K{}/%B/%f/%k escapes) into HTML spans.
# Sourced by tests/test_prompt_themes.sh --html.
#
# This is what makes the comparison page trustworthy: every swatch in the
# preview comes from the same PROMPT the shell would actually print.

prompt_html_escape() {
    local t="$1"
    t="${t//&/&amp;}"
    t="${t//</&lt;}"
    t="${t//>/&gt;}"
    print -rn -- "$t"
}

# prompt_to_html PROMPT_STRING -> HTML on stdout
#   %K{#rrggbb}  background      %F{#rrggbb}  foreground
#   %B / %b      bold on/off     %f / %k      close foreground / background
#   %%           literal percent
prompt_to_html() {
    local prompt="$1"
    local out='' i=1 n=${#prompt} ch
    local hex

    while (( i <= n )); do
        ch="${prompt[i]}"

        if [[ "$ch" != '%' ]]; then
            out+="${prompt[i]}"
            (( i++ ))
            continue
        fi

        case "${prompt[i+1]}" in
            K)
                hex="${prompt[i+3,i+9]}"          # %K{#rrggbb}
                out+="<span class=\"seg-bg\" style=\"background:${hex}\">"
                i=$(( i + 11 ))
                ;;
            F)
                hex="${prompt[i+3,i+9]}"          # %F{#rrggbb}
                out+="<span style=\"color:${hex}\">"
                i=$(( i + 11 ))
                ;;
            B) out+="<b>"; i=$(( i + 2 )) ;;
            b) out+="</b>"; i=$(( i + 2 )) ;;
            f) out+="</span>"; i=$(( i + 2 )) ;;
            k) out+="</span>"; i=$(( i + 2 )) ;;
            '%') out+="%"; i=$(( i + 2 )) ;;
            *)   out+="%"; (( i++ )) ;;
        esac
    done

    print -rn -- "$out"
}

# ─── HTML page generation ───

preview_meta() {
    case "$1" in
        catppuccin)       print -- "Baseline. Frappé powerline, low contrast, no opinion." ;;
        palm-boulevard)   print -- "Quietest variant — one line, no blocks, muted git." ;;
        malibu-chrome)    print -- "Dim path, bright branch, teal caret. Reads like a workstation." ;;
        cassette)         print -- "Amber monochrome, zero glyphs. Survives any terminal or SSH hop." ;;
        outrun-dusk)      print -- "Blue path, dusty magenta git, coral caret. The one you picked." ;;
        outrun-sunset)    print -- "Same palette, but as deep coral/violet blocks. Outrun with the volume down." ;;
        outrun-highway)   print -- "Seafoam anchor, dusty amber git. The calmest thing in this round." ;;
        outrun-noir)      print -- "Muted violet anchor on deep periwinkle/cyan blocks. Most contrast of the five." ;;
        outrun-rose)      print -- "Warm end — dusty amber path, rosewood git, coral caret." ;;
        vice-sunset)      print -- "Hot-pink directory block over a cyan git row." ;;
        vice-neon)        print -- "Maximum neon. Kept for reference — this is the look you rejected." ;;
        vice-wave)        print -- "Vaporwave grid, deep purple fields, low contrast." ;;
        gta-signature)    print -- "GTA VI two-tone, single line, no blocks." ;;
        robby-vice)       print -- "robbyrussell's shape — arrow, dir, git:(branch) — in Vice colors." ;;
        *) print -- "" ;;
    esac
}

preview_density() {
    case "$1" in
        vice-neon|vice-wave|outrun-sunset|outrun-noir|catppuccin) print -- "maximal" ;;
        *) print -- "minimal" ;;
    esac
}

preview_tags() {
    local tags=()
    (( THEME_GIT_ROW )) && tags+=("2-line") || tags+=("1-line")
    [[ "$THEME_STYLE" == "flat" ]] && tags+=("no blocks") || tags+=("powerline")
    [[ -n "$THEME_GIT_GLYPH" ]] && tags+=("nerd glyph") || tags+=("ascii only")
    print -r -- "${(j:, :)tags}"
}

# Feed a fixed git state into the prompt without forking.
preview_fake_git() {
    local st="$1" stashed="$2"
    _PROMPT_GIT_COMBINED="${st}"$'\x00'"${stashed}"
    _PROMPT_GIT_STATUS="$st"
    _PROMPT_GIT_STASH="$stashed"
}

generate_preview_html() {
    local out="$1"
    local t rows_html=''

    for t in "${PROMPT_THEME_LIST[@]}"; do
        prompt_load_theme "$t"

        # Two representative states: clean repo, and dirty repo + error.
        local html_clean='' html_dirty='' html_clean_right='' html_dirty_right=''

        # Row 1: whatever the real repo looks like right now.
        _PROMPT_GIT_COMBINED='' _PROMPT_GIT_STATUS='' _PROMPT_GIT_STASH=''
        _prompt_git_combined 2>/dev/null || true
        PROMPT_LAST_DURATION=''
        prompt_build_left
        prompt_build_right 0
        prompt_assemble
        html_clean="$(prompt_to_html "$PROMPT")"
        html_clean_right="$(prompt_to_html "$RPROMPT")"

        # Dirty state: staged file, modified file, untracked file, ahead 2.
        # Dirty repo: ahead 2, staged, modified, untracked, plus a recent stash.
        preview_fake_git $'## main...origin/main [ahead 2]\nA  tracked.ts\n M modified.ts\n?? new.ts' \
                        "$(printf '%s\x1f%s' $((EPOCHSECONDS - 3600)) 'wip before rebase')"
        PROMPT_LAST_DURATION='1.4s'
        prompt_build_left
        prompt_build_right 1
        prompt_assemble
        html_dirty="$(prompt_to_html "$PROMPT")"
        html_dirty_right="$(prompt_to_html "$RPROMPT")"

        rows_html+="
    <div class=\"card\" data-density=\"$(preview_density "$t")\">
      <div class=\"chead\">
        <div class=\"num\"></div>
        <div class=\"ctitle\">
          <h2>${THEME_COLORS[name]}</h2>
          <div class=\"tagline\">$(preview_meta "$t")</div>
          <div class=\"meta\">
            <span class=\"pill $(preview_density "$t")\">$(preview_density "$t")</span>
            <span class=\"pill\">$(preview_tags)</span>
            <span class=\"pill\">${THEME_STYLE}</span>
          </div>
        </div>
      </div>
      <div class=\"term\">
        <div class=\"row\"><span class=\"lprompt\">${html_clean}</span><span class=\"cmd\"> ls</span><span class=\"rprompt\">${html_clean_right}</span></div>
        <div class=\"row\"><span class=\"lprompt\">${html_dirty}</span><span class=\"cmd\"> git commit -m wip</span><span class=\"rprompt\">${html_dirty_right}</span></div>
      </div>
      <div class=\"bar\"><span class=\"cost\">prompt-theme ${THEME_COLORS[name]}</span></div>
    </div>"
    done

    {
        cat "$DOTFILES/tests/prompt-preview-head.html"
        print -rn -- "$rows_html"
        print -- "</div>"
        cat "$DOTFILES/tests/prompt-preview-tail.html"
    } > "$out"
}