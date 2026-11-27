# Recovery is explicit via rex-resume or the Rex resume shortcuts.
precmd_functions=(${precmd_functions:#_rex_resume_precmd})
precmd_functions=(${precmd_functions:#_rex_resume_cleanup})
unfunction _rex_resume_precmd _rex_resume_cleanup 2>/dev/null || true
