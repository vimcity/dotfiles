# atuin-ai: `?` opens the AI command generator (self-hosted server, any
# OpenAI-compatible endpoint — see ~/.atuin/ai.toml). Needs `atuin-ai` on
# PATH; sourced after vi-ghostty so the bare bindkey lands in the vi keymap.

if command -v atuin-ai >/dev/null 2>&1; then
    if (( $+functions[_cached_tool_init] )); then
        _cached_tool_init atuin-ai atuin-ai init zsh
    else
        eval "$(atuin-ai init zsh)"
    fi

    # `atuin-ai init` binds a bare '?' (insert mode). In vi normal mode,
    # open the TUI on an empty line but keep the history-search motion
    # when the line has text.
    if (( $+widgets[self-atuin-ai-question-mark] )); then
        _atuin_ai_vicmd_question_mark() {
            if [[ -z "$BUFFER" || "$BUFFER" == "?" ]]; then
                zle self-atuin-ai-question-mark
            else
                zle vi-history-search-backward
            fi
        }
        zle -N _atuin_ai_vicmd_question_mark
        bindkey -M vicmd '?' _atuin_ai_vicmd_question_mark
    fi
fi