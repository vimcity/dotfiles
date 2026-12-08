#!/usr/bin/env zsh
# Builds the reference/index page for the currently active theme.
#
# Usage: zsh tests/test_prompt_themes.sh --index [outfile]
#
# Every swatch on the page comes from the same PROMPT string the shell would
# actually print, converted below from zsh prompt escapes to HTML spans.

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

# Feed a fixed git state into the prompt without forking.
preview_fake_git() {
    local st="$1" stashed="$2"
    _PROMPT_GIT_COMBINED="${st}"$'\x00'"${stashed}"
    _PROMPT_GIT_STATUS="$st"
    _PROMPT_GIT_STASH="$stashed"
}

# key|variable|label|meaning|when it appears|git state it reads
INDEX_MARKERS=(
    'branch|THEME_GIT_GLYPH|branch|Which branch you are on|"detached" when HEAD is not on a branch|porcelain -b, first line'
    'added|THEME_ADDED_GLYPH|staged|Tracked files staged for the next commit|Whenever something is in the index|index column is not a space'
    'modified|THEME_MODIFIED_GLYPH|modified|Tracked files changed but NOT staged|Whenever the worktree differs from the index|worktree column is not a space'
    'stash|THEME_STASH_GLYPH|stashed|A stash entry created in the last 7 days|Whenever a recent stash exists|git stash list -1'
    'ahead|THEME_AHEAD_GLYPH|ahead|Commits on your branch that are not pushed|When the upstream is behind|ahead N in the branch line'
    'behind|THEME_BEHIND_GLYPH|behind|Commits on the remote that you do not have|When the upstream is ahead|behind N in the branch line'
    'error|THEME_ERROR_GLYPH|bad exit|The previous command exited non-zero|Whenever the last exit code is not 0|$? of the previous command'
)

# Candidate glyphs per marker. Every codepoint here is verified present in
# JetBrainsMono NF by tests/check_glyphs.py — nothing on this page is guessed.
INDEX_CANDIDATES=(
    'branch|f418:fa-git branch (current),f417:dev-git logo,e703:oct git-branch,e728:oct git-compare,f126:fa-code-fork'
    'added|25cf:circle (current),2713:check,f0c6:floppy / saved,25c9:fisheye,25aa:small square'
    'modified|0021:exclamation (current),f040:pencil,f044:pencil-alt,f043:pencil-tip,25b2:triangle up,f06a:info circle'
    'stash|2261:identical-to (current),f187:archive / briefcase,f192:archive box,f0c5:copy / duplicate,f022:columns'
    'f062placeholder'
)

# Ahead/behind/error candidates are appended separately to keep the lines short.
INDEX_CANDIDATES+=(
    'ahead|2191:arrow up (current),f062:fa-arrow-up,25b2:triangle up,2196:arrow up-left'
    'behind|2193:arrow down (current),f063:fa-arrow-down,25bc:triangle down,2197:arrow up-right'
    'error|2717:ballot-x (current),f057:times-circle,f00d:times,f05e:ban,2715:multiplication-x'
)

# UTF-8 bytes -> comma separated codepoints, matching the candidate "cp" format.
index_glyph_cps() {
    local g="$1"
    [[ -z "$g" ]] && return 0
    print -rn -- "$g" | python3 -c '
import sys
s = sys.stdin.buffer.read().decode("utf-8")
print(",".join("%04x" % ord(c) for c in s))'
}

index_json_escape() {
    local s="$1"
    s="${s//\\/\\\\}"
    s="${s//\"/\\\"}"
    print -rn -- "$s"
}

# Emits the MARKERS and CANDIDATES JS arrays.
index_emit_candidates_js() {
    local entry key rest cp name json=''
    print -rn -- '{'
    local first=1
    for entry in "${INDEX_CANDIDATES[@]}"; do
        [[ "$entry" == f062placeholder ]] && continue
        key="${entry%%|*}"; rest="${entry#*|}"
        (( first )) || print -rn -- ','
        first=0
        print -rn -- "\"${key}\":["
        local firstc=1
        # Options are comma separated; each option is "cp:name". Splitting on
        # both characters at once would tear the codepoint away from its label.
        local -a opts pair
        opts=("${(@s/,/)rest}")
        for pair in "${opts[@]}"; do
            cp="${pair%%:*}"; name="${pair#*:}"
            # Literal backslash-u escape for the JS string, no printf involved.
            local ch='\u'"$cp"
            (( firstc )) || print -rn -- ','
            firstc=0
            print -rn -- "{\"cp\":\"${cp}\",\"ch\":\"${ch}\",\"name\":\"$(index_json_escape "$name")\"}"
        done
        print -rn -- ']'
    done
    print -rn -- '}'
}

index_emit_markers_js() {
    local entry key var label meaning when state glyph cp name json
    print -rn -- '['
    local first=1
    for entry in "${INDEX_MARKERS[@]}"; do
        key="${entry%%|*}"; local rest="${entry#*|}"
        var="${rest%%|*}"; rest="${rest#*|}"
        label="${rest%%|*}"; rest="${rest#*|}"
        meaning="${rest%%|*}"; rest="${rest#*|}"
        when="${rest%%|*}"; state="${rest#*|}"
        glyph="${(P)var}"
        cp="$(index_glyph_cps "$glyph")"
        [[ -z "$cp" ]] && cp="none"
        name="$(print -rn -- "$glyph")"
        (( first )) || print -rn -- ','
        first=0
        print -rn -- "{\"key\":\"${key}\",\"var\":\"${var}\",\"label\":\"$(index_json_escape "$label")\",\"hint\":\"$(index_json_escape "$meaning")\",\"current\":\"$(index_json_escape "$cp")\",\"currentName\":\"$(index_json_escape "$name")\"}"
    done
    print -rn -- ']'
}

index_anatomy_html() {
    local row
    while IFS='|' read -r label name desc; do
        [[ -z "$label" ]] && continue
        print -r -- "      <div class=\"anat-row\"><span class=\"chip\">${label}</span><span class=\"what\"><b>${name}</b> — ${desc}</span></div>"
    done <<'ROWS'
dir|directory name|Only the last path component, never a path. Hidden dirs and paths outside $HOME behave the same. Suppressed inside a linked worktree when the directory is just the branch name with slashes turned into dashes, since the git segment already shows it.
git|git branch|Your branch, in bold. Shows "detached" when HEAD is not on a branch.
markers|dirty markers|One character each: staged, modified, stashed, ahead, behind. Nothing appears when there is nothing to report.
caret|prompt character|Where you type. The exit code of the last command appears at the right edge.
ROWS
}

index_markers_html() {
    local entry key var label meaning when state glyph cp
    for entry in "${INDEX_MARKERS[@]}"; do
        key="${entry%%|*}"; local rest="${entry#*|}"
        var="${rest%%|*}"; rest="${rest#*|}"
        label="${rest%%|*}"; rest="${rest#*|}"
        meaning="${rest%%|*}"; rest="${rest#*|}"
        when="${rest%%|*}"; state="${rest#*|}"
        glyph="${(P)var}"
        cp="$(index_glyph_cps "$glyph")"
        cp="${cp//,/ }"
        [[ -z "$glyph" ]] && glyph="—"
        print -r -- "      <tr><td><span class=\"g\">${glyph}</span></td>"
        print -r -- "<td><span class=\"name\">${meaning}</span><br><span class=\"desc\">${label}</span></td>"
        print -r -- "<td class=\"desc\">${when}</td>"
        print -r -- "<td><code>${state}</code><br><span class=\"desc\" style=\"font-size:11px\">${cp}</span></td></tr>"
    done
}

index_sets_html() {
    # Declare everything up front. A `local` inside a loop body does not reset
    # the variable on the next pass — the array kept growing, and zsh echoed
    # the redeclaration to stdout.
    local set v g cur
    local -a cells
    local -a glyph_vars=(
        THEME_GIT_GLYPH THEME_ADDED_GLYPH THEME_MODIFIED_GLYPH
        THEME_STASH_GLYPH THEME_AHEAD_GLYPH THEME_BEHIND_GLYPH THEME_ERROR_GLYPH
    )
    for set in nerd icons ascii; do
        case "$set" in
            nerd) prompt_glyphs_nerd ;;
            icons) prompt_glyphs_icons ;;
            ascii) prompt_glyphs_ascii ;;
        esac

        cells=()
        for v in "${glyph_vars[@]}"; do
            g="${(P)v}"
            [[ -z "$g" ]] && g="—"
            cells+=("<td><span class=\"g\">${g}</span></td>")
        done

        cur=""
        [[ "$set" == "$PROMPT_GLYPH_SET" ]] && \
            cur=" <span class=\"chip\" style=\"background:#8ad3ea;color:#232634\">active</span>"
        print -r -- "      <tr><td><code>prompt-glyphs ${set}</code>${cur}</td>${cells[@]}</tr>"
    done
    prompt-glyphs "$PROMPT_GLYPH_SET" >/dev/null
}

index_swatches_html() {
    local -a order=(dir_fg git_fg git_icon git_added git_modified git_stash git_ahead git_behind error_fg prompt_char)
    local k c
    for k in "${order[@]}"; do
        c="${THEME_COLORS[$k]}"
        print -r -- "      <div class=\"sw\"><i style=\"background:${c}\"></i><b>${k}</b><em>${c}</em></div>"
    done
}

generate_index_html() {
    local out="$1"
    prompt_load_theme "${PROMPT_THEME:-outrun-dusk}"

    # Row 1: the real repo as it stands. Row 2: a forced dirty state.
    local clean_html clean_right dirty_html dirty_right
    _PROMPT_GIT_COMBINED='' _PROMPT_GIT_STATUS='' _PROMPT_GIT_STASH=''
    _prompt_git_combined 2>/dev/null || true
    PROMPT_LAST_DURATION=''
    prompt_build_left; prompt_build_right 0; prompt_assemble
    clean_html="$(prompt_to_html "$PROMPT")"
    clean_right="$(prompt_to_html "$RPROMPT")"

    preview_fake_git $'## feat/prompt-theme\nA  src/prompt.zsh\n M zshrc\n?? notes.md' \
                    "$(printf '%s\x1f%s' $((EPOCHSECONDS - 7200)) 'wip theme work')"
    PROMPT_LAST_DURATION='1.4s'
    prompt_build_left; prompt_build_right 1; prompt_assemble
    dirty_html="$(prompt_to_html "$PROMPT")"
    dirty_right="$(prompt_to_html "$RPROMPT")"

    local head="$DOTFILES/tests/prompt-index-head.html"

    # Substitute the dynamic parts into the template. Each replacement value goes
    # through a local variable first: a nested $(...) or a quoted string inside
    # ${var//pat/repl} confuses zsh's parser.
    local body
    body="$(<"$head")"

    local prompt_rows anatomy markers sets swatches picker markers_js candidates_js
    prompt_rows="$(printf '%s\n%s' \
        "        <div class=\"row\">${clean_html}<span class=\"cmd\"> ls</span><span class=\"rprompt\">${clean_right}</span></div>" \
        "        <div class=\"row\">${dirty_html}<span class=\"cmd\"> git commit -m wip</span><span class=\"rprompt\">${dirty_right}</span></div>")"
    anatomy="$(index_anatomy_html)"
    markers="$(index_markers_html)"
    sets="$(index_sets_html)"
    swatches="$(index_swatches_html)"
    picker='<div id="pickerBody"></div>'
    markers_js="$(index_emit_markers_js)"
    candidates_js="$(index_emit_candidates_js)"

    body="${body//__PROMPT_HTML__/$prompt_rows}"
    body="${body//__ANATOMY_HTML__/$anatomy}"
    body="${body//__MARKERS_HTML__/$markers}"
    body="${body//__SETS_HTML__/$sets}"
    body="${body//__SWATCHES_HTML__/$swatches}"
    body="${body//__PICKER_HTML__/$picker}"
    body="${body//__MARKERS_JSON__/$markers_js}"
    body="${body//__CANDIDATES_JSON__/$candidates_js}"
    body="${body//__THEME_NAME__/${THEME_COLORS[name]}}"

    print -r -- "$body" > "$out"
}