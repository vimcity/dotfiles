export ATUIN_SEARCH_MODE=fuzzy
export ATUIN_FILTER_MODE=global
# `tool init` forks a subprocess per shell (~30ms each). Cache the output and
# regenerate only when the tool binary is newer than the cache (i.e. upgraded).
_cached_tool_init() {
  local tool="$1"; shift
  local bin cache
  bin="$(command -v "$tool")" || return 0
  cache="$HOME/.cache/zsh/init-$tool.zsh"
  if [[ ! -s "$cache" || "$bin" -nt "$cache" ]]; then
    mkdir -p "$HOME/.cache/zsh"
    if "$@" > "$cache.tmp" 2>/dev/null; then
      mv -f "$cache.tmp" "$cache"
    else
      rm -f "$cache.tmp"
      return 1
    fi
  fi
  source "$cache"
}
_cached_tool_init atuin atuin init zsh --disable-up-arrow
alias ahl="atuin history list"
alias cat=bat
alias zz="z"
alias g="zi"
alias d="z"
alias zo="cd \$(zoxide query -i)"
alias ls="eza --icons=always -s=time -la"
alias yz=yazi
alias lz=lazygit
alias lzz=lazygit
alias lzlog='lazygit log --screen-mode half'
alias lzd=lazydocker
alias ghb='gh browse'
alias vimz="nvim ~/.zshrc"
alias vimal="nvim $HOME/dotfiles/zshrc.d/helpers.zsh"
alias cur='cursor-agent'
alias vim=nvim
export VISUAL="${VISUAL:-$EDITOR}"
# alias view='nvim -R'
alias nvclear="rm -rf ~/.cache/nvim ~/.local/share/nvim && echo '✓ Neovim caches cleared'"
# alias nvrebuild="nvclear && nvim -c 'Lazy! sync' -c 'TSUpdate' -c 'qa' && echo '✓ Neovim rebuilt'"
# alias nvclean="nvim --clean"  # Start with factory defaults (no plugins)
alias sdf="source ~/.zshrc"
# alias asdf="source ~/.zshrc | head -10"
export TLDR_AUTO_UPDATE_DISABLED=0
if [ -f "$HOME/.lazygit-local.yml" ]; then
  export LG_CONFIG_FILE="$HOME/dotfiles/lazygit-config.yml,$HOME/.lazygit-local.yml"
else
  export LG_CONFIG_FILE="$HOME/dotfiles/lazygit-config.yml"
fi
alias pipr="pip install -r requirements.txt"
# TODO: analyze all the zsh stuff to prompt me to remove alises that would better serve to be typed in the terminal and then accesed via atuin's search that way I dont lose sight on what is it that Im really running, and you can use your best judgement on what stuff I should know and what not 
alias python=python3
_cached_tool_init zoxide zoxide init zsh
if command -v wt >/dev/null 2>&1; then
    _cached_tool_init wt wt config shell init zsh
fi
export FZF_DEFAULT_OPTS='--height 50% --layout=reverse --border --inline-info --color=fg:#c6d0f5,bg:#303446,fg+:#f2f2f2,bg+:#414559,hl:#8caaee,hl+:#ca9ee6,info:#a5adce,prompt:#ca9ee6,query:#c6d0f5,pointer:#f2d5cf,marker:#a6d189,spinner:#f4b8e4,header:#8caaee,border:#51576d,separator:#51576d,gutter:#303446,scrollbar:#51576d,preview-fg:#c6d0f5,preview-bg:#303446,disabled:#6c7086'
export FZF_PREVIEW_WINDOW='right:50%'
detect_file_type() {
  local file="$1"
  if [[ -z "$file" ]]; then
    echo "binary"
    return
  fi
  local mime_type
  mime_type="$(file --mime "$file" 2>/dev/null)"
  mime_type="${mime_type#*: }"
  local mime_primary="${mime_type%%/*}"
  if [[ "$mime_primary" == "text" ]] || [[ "$mime_type" == *"charset=utf-8"* ]] || [[ "$mime_type" == *"charset=us-ascii"* ]]; then
    echo "text"
  else
    echo "binary"
  fi
}
smart_preview() {
  local file="$1"
  if [[ -z "$file" ]]; then
    echo "No file provided"
    return 1
  fi
  if [[ ! -e "$file" ]]; then
    echo "File does not exist: $file"
    return 1
  fi
  local file_type=$(detect_file_type "$file")
  case "$file_type" in
    "text")
      bat --color=always --style=header,grid --line-range :300 "$file" 2>/dev/null || cat "$file" 2>/dev/null || echo "Cannot preview file: $file"
      ;;
    "binary")
      echo "Binary file detected:"
      file "$file"
      echo ""
      echo "Size: $(du -h "$file" 2>/dev/null | cut -f1)"
      echo ""
      echo "First 512 bytes as hex:"
      hexdump -C "$file" | head -n 10
      ;;
    *)
      echo "Unknown file type for: $file"
      file "$file"
      ;;
  esac
}
open_file() {
  local file="$1"
  if [[ -z "$file" ]]; then
    echo "No file provided"
    return 1
  fi
  if [[ ! -e "$file" ]]; then
    echo "File does not exist: $file"
    return 1
  fi
  local file_type=$(detect_file_type "$file")
  case "$file_type" in
    "text")
      ${EDITOR:-nvim} "$file"
      ;;
    "binary")
      case "$(uname -s)" in
        Darwin*)
          open "$file" 2>/dev/null || xdg-open "$file" 2>/dev/null || echo "Could not open binary file: $file"
          ;;
        *)
          xdg-open "$file" 2>/dev/null || open "$file" 2>/dev/null || echo "Could not open binary file: $file"
          ;;
      esac
      ;;
    *)
      case "$(uname -s)" in
        Darwin*)
          open "$file" 2>/dev/null || xdg-open "$file" 2>/dev/null || echo "Could not open file: $file"
          ;;
        *)
          xdg-open "$file" 2>/dev/null || open "$file" 2>/dev/null || echo "Could not open file: $file"
          ;;
      esac
      ;;
  esac
}
_fzf_file_picker() {
  local open_action="$1"
  local file
  file=$(fd --type f --hidden --exclude .git --ignore-file "$HOME/.fdignore" "${2:-.}" \
    | fzf --preview-window="$FZF_PREVIEW_WINDOW" \
      --preview 'bat --color=always --style=header,grid --line-range :300 {} 2>/dev/null || file {}' \
      --bind 'ctrl-u:preview-page-up,ctrl-d:preview-page-down' \
      --bind 'alt-k:preview-up,alt-j:preview-down') || return 0
  [[ -n "$file" ]] || return 0
  case "$open_action" in
    editor)
      ${EDITOR:-nvim} "$file"
      ;;
    opener)
      open_file "$file"
      ;;
  esac
}

ff() {
  _fzf_file_picker opener "$@"
}
fdir() {
  fd --type d --hidden --exclude .git --ignore-file "$HOME/.fdignore" "${1:-.}" \
    | fzf --preview-window="$FZF_PREVIEW_WINDOW" \
      --preview "eza --tree --level=2 --icons=always --color=always {}"
}
fo() {
  _fzf_file_picker opener "$@"
}
# Alt+F → fzf file picker (same as `fo`)
zle -N fo-widget
bindkey -M viins '\e[F' fo-widget
bindkey -M emacs '\e[F' fo-widget
alias rg='rg --smart-case --ignore-file ~/dotfiles/rgignore'
export MANPAGER="sh -c 'col -bx | bat -l man -p'"
export BAT_PAGER="less -RF"
export TAILSPIN_EXTRAS="${TAILSPIN_EXTRAS:-jvm-stack-trace}"
export BAT_THEME="Catppuccin Frappe"

alias ll='eza -la --git --icons'
alias la='eza -a --icons'
alias lt='eza --tree --level=2 --icons'
alias df='df -h'
alias du='du -h'
alias free='free -h'
alias psg='ps aux | grep'
alias c='clear'
alias find='fd'
alias home='cd ~'
alias desk='cd ~/Desktop'
alias docs='cd ~/Documents'
alias down='cd ~/Downloads'
export USE_BUILTIN_RIPGREP=0
cheat() {
  curl "https://cheat.sh/$1"
}
if [[ -f "$HOME/.zshrc.local" ]]; then
  source "$HOME/.zshrc.local"
fi
if [[ -f "$HOME/.zshrc.local.env" ]]; then
  source "$HOME/.zshrc.local.env"
fi
alias ffs='fastfetch'
alias ljj='lazyjj'
alias gwl='git worktree list'
alias gwr='git worktree remove'
alias gwp='git worktree prune'
gwab() { git worktree add -b "$1" "../$1"; }  # new branch
gwa() { git worktree add "../$1" "$1"; }      # existing branch
export PATH="$HOME/Projects/jenk-cli:$PATH"
export PATH="$PATH:$HOME/.local/scripts"
alias mvnds="mvn eclipse:clean eclipse:eclipse -DdownloadSources=true"
alias jdtls-clean='rm -rf ~/.cache/nvim/jdtls'
alias qt='qutebrowser >/dev/null 2>&1 &'
alias qtr='~/.local/qute-scripts/qute-remote'           # remote control qutebrowser
alias shellmaster="$HOME/dotfiles/shell-master/shell-master"
export PATH="$BUN_INSTALL/bin:$PATH"
alias aws-check="env | fzf +i --query 'AWS_'"
export PI_TELEMETRY=0
# PI_OFFLINE unset: pi treats ANY value (even "0") as offline, which broke `pi update --all`.
export PI_SKIP_VERSION_CHECK=1
alias org='nvim $HOME/Documents/org/todos.org'
export ORG_PATH="$HOME/Documents/org"
alias vimlocal='${EDITOR:-nvim} $HOME/.zshrc.local'
alias vimenv='${EDITOR:-nvim} $HOME/.zshenv'
export PATH="$HOME/.local/bin:$PATH"
alias lstat="$HOME/.local/bin/lstat"
alias tovite="terminal-browser open http://localhost:5173/"
to() { /opt/homebrew/bin/terminal-browser open $1}

# Atuin AI self-hosted
alias atai='launchctl list sh.atuin.ai-server >/dev/null 2>&1 && echo "atuin-ai-server: running on 127.0.0.1:18081" || echo "atuin-ai-server: not loaded (launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/sh.atuin.ai-server.plist)"'
alias atuin-config='${EDITOR:-nvim} $HOME/.config/atuin/config.toml'

