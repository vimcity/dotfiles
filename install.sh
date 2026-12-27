#!/bin/bash
# Dotfiles installation script
# Automatic package setup, with opt-in legacy bootstrap.

set -e

DOTFILES_DIR="$(cd "$(dirname "$0")" && pwd)"
case "${1:-}" in
    --bootstrap)
        shift
        if [[ $# -ne 0 ]]; then
            echo "Usage: $0 --bootstrap" >&2
            exit 2
        fi
        ;;
    *)
        if [[ "${1:-}" == "--packages" ]]; then shift; fi
        exec "$DOTFILES_DIR/bin/dotfiles-packages" "$@"
        ;;
esac

OS="$(uname -s)"
IS_MAC=0
IS_LINUX=0

if [ "$OS" = "Darwin" ]; then
    IS_MAC=1
elif [ "$OS" = "Linux" ]; then
    IS_LINUX=1
    if [ ! -f /etc/os-release ]; then
        echo "Cannot detect Linux distribution. Exiting."
        exit 1
    fi
    source /etc/os-release
    if [ "$ID" != "debian" ] && [ "$ID" != "ubuntu" ]; then
        echo "Unsupported Linux: $PRETTY_NAME. Use Debian or Ubuntu."
        exit 1
    fi
else
    echo "Unsupported OS: $OS"
    exit 1
fi

if [ "$IS_LINUX" -eq 1 ] && [ "$EUID" -ne 0 ] && [ -z "${SUDO_USER:-}" ]; then
    echo "On Linux, run this script with sudo."
    exit 1
fi

USER_NAME="${SUDO_USER:-$USER}"
HOME_DIR="$(eval echo "~$USER_NAME")"

if [ "$IS_MAC" -eq 1 ]; then
    QUTE_CONFIG_DIR="$HOME_DIR/.qutebrowser"
    QUTE_DATA_DIR="$HOME_DIR/Library/Application Support/qutebrowser"
else
    QUTE_CONFIG_DIR="$HOME_DIR/.config/qutebrowser"
    QUTE_DATA_DIR="$HOME_DIR/.local/share/qutebrowser"
fi

echo "󰒓 Installing dotfiles on $OS..."

remove_if_exists() {
    if [ -L "$1" ]; then
        echo "󰔌 Removing existing symlink $1"
        rm "$1"
    elif [ -e "$1" ]; then
        echo "󰆴 Removing existing $1"
        rm -rf "$1"
    fi
}

run_as_user() {
    if [ "$IS_MAC" -eq 1 ]; then
        "$@"
    else
        su - "$USER_NAME" -c "$*"
    fi
}

# Same, but takes a single shell string so quoting survives on Linux's su -c.
run_user_shell() {
    if [ "$IS_MAC" -eq 1 ]; then
        bash -lc "$1"
    else
        su - "$USER_NAME" -c "$1"
    fi
}

# ============================================================================
# Oh My Zsh + plugins
# ============================================================================
install_ohmyzsh() {
    local target_home="${1:-$HOME}"
    if [ ! -d "$target_home/.oh-my-zsh" ]; then
        echo "󰇚 Installing Oh My Zsh..."
        if [ "$IS_LINUX" -eq 1 ]; then
            su - "$USER_NAME" -c 'sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/install.sh)" "" --unattended'
        else
            sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended
        fi
    else
        echo "󰄵 Oh My Zsh already installed"
    fi
}

install_ohmyzsh "$HOME_DIR"

ZSH_CUSTOM="$HOME_DIR/.oh-my-zsh/custom"

install_omz_plugin() {
    local repo="$1"
    local dest="$2"
    if [ ! -d "$dest" ]; then
        echo "  󰌶 Installing $(basename "$dest")..."
        run_as_user git clone --depth=1 "https://github.com/$repo" "$dest"
    else
        echo "  󰄵 $(basename "$dest") already installed"
    fi
}

install_omz_plugin "zsh-users/zsh-autosuggestions" "$ZSH_CUSTOM/plugins/zsh-autosuggestions"
install_omz_plugin "zsh-users/zsh-completions" "$ZSH_CUSTOM/plugins/zsh-completions"
install_omz_plugin "zsh-users/zsh-syntax-highlighting" "$ZSH_CUSTOM/plugins/zsh-syntax-highlighting"
install_omz_plugin "jeffreytse/zsh-vi-mode" "$ZSH_CUSTOM/plugins/zsh-vi-mode"

# TPM is not used by the Rex workflow

# ============================================================================
# OS-specific package installation
# ============================================================================
if [ "$IS_MAC" -eq 1 ]; then
    echo "󰌶 Installing macOS tools via Homebrew..."
    for formula in lazygit lazydocker worktrunk git-delta yt-dlp fzf jq chafa ripgrep fd atuin aria2; do
        if brew list "$formula" &>/dev/null; then
            echo "󰄵 $formula already installed"
        else
            echo "󰌶 Installing $formula..."
            brew install "$formula"
        fi
    done

else
    echo "󰌶 Updating system..."
    apt-get update
    apt-get upgrade -y

    echo "󰌶 Installing base packages..."
    BASE_PACKAGES=(
        openssh-server
        curl
        wget
        git
        zsh
        neovim
        btop
        ncdu
        rsync
        build-essential
        python3
        python3-pip
        python3-venv
        nodejs
        npm
        unzip
        jq
        ca-certificates
        gnupg
        lsb-release
        software-properties-common
        apt-transport-https
        file
        xclip
    )

    if [ "$ID" = "ubuntu" ]; then
        add-apt-repository -y universe
    fi

    apt-get update
    apt-get install -y "${BASE_PACKAGES[@]}"

    echo "󰌶 Installing modern CLI tools..."
    MODERN_TOOLS=(
        atuin
        bat
        btop
        eza
        fd-find
        fzf
        git-delta
        lazygit
        lazydocker
        ripgrep
        shellcheck
        yazi
        zoxide
        aria2
    )

    missing_tools=()
    for pkg in "${MODERN_TOOLS[@]}"; do
        if apt-cache show "$pkg" >/dev/null 2>&1; then
            apt-get install -y "$pkg"
        else
            missing_tools+=("$pkg")
            echo "  $pkg not available in apt, skipping"
        fi
    done

    if [ ${#missing_tools[@]} -gt 0 ]; then
        echo ""
        echo "Missing tools: ${missing_tools[*]}"
    fi

    echo "󰌶 Setting up Linux clipboard wrappers..."
    mkdir -p "$HOME_DIR/.local/bin"
    if ! command -v pbcopy >/dev/null 2>&1; then
        cat >"$HOME_DIR/.local/bin/pbcopy" <<'EOF'
#!/bin/sh
xclip -selection clipboard
EOF
        chmod +x "$HOME_DIR/.local/bin/pbcopy"
    fi
    if ! command -v pbpaste >/dev/null 2>&1; then
        cat >"$HOME_DIR/.local/bin/pbpaste" <<'EOF'
#!/bin/sh
xclip -selection clipboard -o
EOF
        chmod +x "$HOME_DIR/.local/bin/pbpaste"
    fi
    chown -R "$USER_NAME:$USER_NAME" "$HOME_DIR/.local"
fi

# ============================================================================
# atuin-ai client (`?` AI command generator; needs a self-hosted server)
# ============================================================================
install_atuin_ai() {
    if run_user_shell 'export PATH="$HOME/.cargo/bin:$HOME/.local/bin:$PATH"; command -v atuin-ai >/dev/null 2>&1'; then
        echo "󰄵 atuin-ai already installed"
    elif run_user_shell 'export PATH="$HOME/.cargo/bin:$PATH"; command -v cargo >/dev/null 2>&1'; then
        echo "󰌶 Installing atuin-ai client (cargo build; takes a few minutes)..."
        # CARGO_PROFILE_RELEASE_STRIP=false works around macOS 27 dyld
        # rejecting stripped Rust dylibs (rust-lang/rust#157750).
        if run_user_shell 'export PATH="$HOME/.cargo/bin:$PATH"; CARGO_PROFILE_RELEASE_STRIP=false cargo install --locked --git https://github.com/atuinsh/atuin-ai atuin-ai'; then
            echo "  Note: the ? widget needs the self-hosted atuin-ai server"
            echo "  running; see https://github.com/atuinsh/atuin-ai (self-hosting)"
        else
            echo "  atuin-ai install failed; the ? widget stays disabled"
        fi
    else
        echo "  Skipping atuin-ai: cargo/rust not on PATH (install rustup, then rerun)"
    fi

    # Client config points at the local server. Machine-local: never
    # overwrite an existing file.
    local ai_dir="$HOME_DIR/.atuin"
    local ai_config="$ai_dir/ai.toml"
    if [ ! -f "$ai_config" ]; then
        mkdir -p "$ai_dir"
        cat >"$ai_config" <<'EOF'
# atuin-ai client: endpoint of your self-hosted Atuin AI server.
# Server setup: https://github.com/atuinsh/atuin-ai (self-hosting section)
endpoint = "http://127.0.0.1:18081"
EOF
        if [ "$IS_LINUX" -eq 1 ]; then
            chown "$USER_NAME:$USER_NAME" "$ai_dir" "$ai_config"
        fi
        echo "  Created $ai_config"
    else
        echo "󰄵 $ai_config already exists"
    fi
}

install_atuin_ai

# ============================================================================
# Common dotfile symlinks
# ============================================================================
echo "󰔌 Creating symlinks..."

mkdir -p "$HOME_DIR/.config"
mkdir -p "$HOME_DIR/.config/lazygit"
mkdir -p "$HOME_DIR/.config/btop/themes"
mkdir -p "$HOME_DIR/.config/rex"
mkdir -p "$HOME_DIR/.local/share/harness"
mkdir -p "$HOME_DIR/.config/tailspin"
mkdir -p "$HOME_DIR/.pi/agent"

if [ "$IS_MAC" -eq 1 ]; then
    mkdir -p "$HOME_DIR/Library/Application Support/lazygit"
    mkdir -p "$HOME_DIR/.config/opencode"
    mkdir -p "$QUTE_CONFIG_DIR"
    mkdir -p "$QUTE_DATA_DIR/userscripts"
    mkdir -p "$HOME_DIR/.pi/agent"
fi

if [ "$IS_LINUX" -eq 1 ]; then
    chown -R "$USER_NAME:$USER_NAME" "$HOME_DIR/.config" "$HOME_DIR/.local" 2>/dev/null || true
fi

link_dotfile() {
    local src="$1"
    local dest="$2"
    if [ ! -e "$src" ]; then
        echo "  Missing source: $src" >&2
        return 1
    fi
    remove_if_exists "$dest"
    run_as_user ln -sf "$src" "$dest"
}

link_dotfile "$DOTFILES_DIR/zshrc" "$HOME_DIR/.zshrc"
link_dotfile "$DOTFILES_DIR/rex/init.lua" "$HOME_DIR/.config/rex/init.lua"
link_dotfile "$DOTFILES_DIR/rex/work.lua" "$HOME_DIR/.config/rex/work.lua"
mkdir -p "$HOME_DIR/.config/rex/modules"
for module in "$DOTFILES_DIR"/rex/modules/*.lua; do
    [ -f "$module" ] || continue
    link_dotfile "$module" "$HOME_DIR/.config/rex/modules/$(basename "$module")"
done
mkdir -p "$HOME_DIR/.config/rex/themes"
for theme in "$DOTFILES_DIR"/rex/themes/*.conf; do
    [ -f "$theme" ] || continue
    link_dotfile "$theme" "$HOME_DIR/.config/rex/themes/$(basename "$theme")"
done
link_dotfile "$DOTFILES_DIR/vimrc" "$HOME_DIR/.vimrc"
link_dotfile "$DOTFILES_DIR/lazygit-config.yml" "$HOME_DIR/.config/lazygit/config.yml"
link_dotfile "$DOTFILES_DIR/fdignore" "$HOME_DIR/.fdignore"
link_dotfile "$DOTFILES_DIR/bin" "$HOME_DIR/.local/scripts"

# Repo-local git hooks (gitleaks secret scan on commit)
git -C "$DOTFILES_DIR" config core.hooksPath githooks
link_dotfile "$DOTFILES_DIR/btop/themes/catppuccin-frappe.theme" "$HOME_DIR/.config/btop/themes/catppuccin-frappe.theme"

# rex/init.lua dofiles this plugin, so a missing install breaks Rex startup.
# The upstream script fetches the newest release and edits no config; rerun it
# by hand to update.
install_rex_fingers() {
    local dir="$HOME_DIR/.config/rex/plugins/rex-fingers"
    if [ -d "$dir" ]; then
        echo "󰄵 rex-fingers already installed"
        return 0
    fi
    if ! command -v rex >/dev/null 2>&1; then
        echo "  Skipping rex-fingers: rex is not on PATH yet"
        return 0
    fi
    echo "󰌶 Installing rex-fingers..."
    if ! sh -c 'script=$(curl -fsSL https://raw.githubusercontent.com/xeind/rex-fingers/main/scripts/install.sh) && sh -c "$script"'; then
        echo "  rex-fingers install failed; rerun it manually. rex/init.lua will error until then."
    fi
}

install_rex_fingers

# slk (Slack TUI) config and custom themes. The symlink is the DIRECTORY, not
# config.toml: slk rewrites that file with os.Rename(tmp, path), which replaces
# a file symlink with a real file and orphans this copy.
link_dotfile "$DOTFILES_DIR/slk" "$HOME_DIR/.config/slk"

# Harness configuration is versioned; credentials and sessions stay local.
if [ -d "$DOTFILES_DIR/harness" ]; then
    remove_if_exists "$HOME_DIR/.config/harness"
    link_dotfile "$DOTFILES_DIR/harness" "$HOME_DIR/.config/harness"
fi

# Pi coding-agent configuration. Keep credentials, sessions, and runtime state local.
if [ -d "$DOTFILES_DIR/pi" ]; then
    mkdir -p "$HOME_DIR/.pi/agent"
    link_dotfile "$DOTFILES_DIR/pi/extensions" "$HOME_DIR/.pi/agent/extensions"
    link_dotfile "$DOTFILES_DIR/pi/themes" "$HOME_DIR/.pi/agent/themes"
    link_dotfile "$DOTFILES_DIR/pi/keybindings.json" "$HOME_DIR/.pi/agent/keybindings.json"
    # Don't overwrite existing settings — keeps machine-specific provider/model config
    if [ ! -f "$HOME_DIR/.pi/agent/settings.json" ]; then
        cp "$DOTFILES_DIR/pi/settings.json" "$HOME_DIR/.pi/agent/settings.json"
    fi
    link_dotfile "$DOTFILES_DIR/pi/SYSTEM.md" "$HOME_DIR/.pi/agent/SYSTEM.md"
    if [ -d "$DOTFILES_DIR/pi/skills" ]; then
        mkdir -p "$HOME_DIR/.agents/skills"
        for skill_dir in "$DOTFILES_DIR/pi/skills"/*; do
            [ -d "$skill_dir" ] || continue
            link_dotfile "$skill_dir" "$HOME_DIR/.agents/skills/$(basename "$skill_dir")"
        done
    fi
    if [ ! -f "$HOME_DIR/.pi/agent/settings.local.json" ] && [ -f "$DOTFILES_DIR/pi/settings.local.json.example" ]; then
        cp "$DOTFILES_DIR/pi/settings.local.json.example" "$HOME_DIR/.pi/agent/settings.local.json"
    fi
fi

if [ -d "$DOTFILES_DIR/nvim" ]; then
    remove_if_exists "$HOME_DIR/.config/nvim"
    link_dotfile "$DOTFILES_DIR/nvim" "$HOME_DIR/.config/nvim"
fi

if [ -d "$DOTFILES_DIR/atuin" ]; then
    remove_if_exists "$HOME_DIR/.config/atuin"
    link_dotfile "$DOTFILES_DIR/atuin" "$HOME_DIR/.config/atuin"
fi

if [ -d "$DOTFILES_DIR/posting" ]; then
    mkdir -p "$HOME_DIR/.config/posting" "$HOME_DIR/.local/share/posting/themes"
    link_dotfile "$DOTFILES_DIR/posting/config.yaml" "$HOME_DIR/.config/posting/config.yaml"
    for theme in "$DOTFILES_DIR/posting/themes"/*.yaml; do
        [ -f "$theme" ] || continue
        link_dotfile "$theme" "$HOME_DIR/.local/share/posting/themes/$(basename "$theme")"
    done
fi

if [ -f "$DOTFILES_DIR/tailspin/theme.toml" ]; then
    link_dotfile "$DOTFILES_DIR/tailspin/theme.toml" "$HOME_DIR/.config/tailspin/theme.toml"
fi

# ============================================================================
if [ -d "$DOTFILES_DIR/yazi" ]; then
    remove_if_exists "$HOME_DIR/.config/yazi"
    link_dotfile "$DOTFILES_DIR/yazi" "$HOME_DIR/.config/yazi"
fi

# macOS-only symlinks
# ============================================================================
if [ "$IS_MAC" -eq 1 ]; then
    link_dotfile "$DOTFILES_DIR/mpv" "$HOME_DIR/.config/mpv"
    link_dotfile "$DOTFILES_DIR/lazygit-config.yml" "$HOME_DIR/Library/Application Support/lazygit/config.yml"
    link_dotfile "$DOTFILES_DIR/opencode/themes" "$HOME_DIR/.config/opencode/themes"
    link_dotfile "$DOTFILES_DIR/opencode/tui.json" "$HOME_DIR/.config/opencode/tui.json"
    link_dotfile "$DOTFILES_DIR/qutebrowser/scripts" "$HOME_DIR/.local/qute-scripts"
    link_dotfile "$DOTFILES_DIR/qutebrowser/config.py" "$QUTE_CONFIG_DIR/config.py"
    link_dotfile "$DOTFILES_DIR/qutebrowser/main.py" "$QUTE_CONFIG_DIR/main.py"
    link_dotfile "$DOTFILES_DIR/qutebrowser/greasemonkey" "$QUTE_CONFIG_DIR/greasemonkey"
    link_dotfile "$DOTFILES_DIR/qutebrowser/quickmarks" "$QUTE_CONFIG_DIR/quickmarks"
    chmod +x "$DOTFILES_DIR/qutebrowser/scripts/session-guard" 2>/dev/null || true

    # Pi MCP config is intentionally machine-local; do not install a shared file.

    # Install npm dependencies for any extension that needs them
    for pi_ext_dir in "$HOME_DIR/.pi/agent/extensions/"*/; do
        if [ -f "$pi_ext_dir/package.json" ] && [ ! -d "$pi_ext_dir/node_modules" ]; then
            echo "  󰌶 Installing dependencies for $(basename "$pi_ext_dir")..."
            (cd "$pi_ext_dir" && npm install --silent) || echo "  󰅖 Failed to install for $(basename "$pi_ext_dir")"
        fi
    done

    # Keep Pi on the custom Catppuccin Frappé theme.
    if [ -f "$HOME_DIR/.pi/agent/settings.json" ]; then
        python3 -c "
import json
path = '$HOME_DIR/.pi/agent/settings.json'
s = json.load(open(path))
s['theme'] = 'catppuccin-frappe'
s.setdefault('defaultThinkingLevel', 'low')
json.dump(s, open(path, 'w'), indent=2)
" && echo "  󰆊 Set Pi theme to catppuccin-frappe"
    fi
fi

# ============================================================================
# Linux-only setup
# ============================================================================
if [ "$IS_LINUX" -eq 1 ]; then
    LOCAL_ZSHRC="$HOME_DIR/.zshrc.local"
    if [ ! -f "$LOCAL_ZSHRC" ]; then
        echo "󰌶 Creating $LOCAL_ZSHRC with Linux overrides..."
        cat >"$LOCAL_ZSHRC" <<'EOF'
# Linux overrides for macOS-oriented dotfiles

export PATH="$HOME/.local/bin:$HOME/.local/scripts:$PATH"

if command -v batcat >/dev/null 2>&1 && ! command -v bat >/dev/null 2>&1; then
    alias bat=batcat
fi
if command -v fdfind >/dev/null 2>&1 && ! command -v fd >/dev/null 2>&1; then
    alias fd=fdfind
fi

unalias qt 2>/dev/null || true
unalias qtr 2>/dev/null || true
unalias shellmaster 2>/dev/null || true

EOF
        chown "$USER_NAME:$USER_NAME" "$LOCAL_ZSHRC"
    fi

    if [[ "$SHELL" != *"zsh" ]]; then
        echo "󰌶 Changing default shell to zsh for $USER_NAME..."
        chsh -s "$(command -v zsh)" "$USER_NAME"
    fi
fi

echo "󰸞 Dotfiles installed successfully!"
echo ""
if [ "$IS_MAC" -eq 1 ]; then
    echo "󱀭 Optional: Create ~/.zshrc.local for machine-specific configs."
    echo "󰜎 Primary workflow: Rex + Pi (see README.md)."
else
    echo "Next steps:"
    echo "  1. Primary workflow: Rex + Pi (see README.md)."
    echo "  2. Open nvim and run :Lazy! sync"
    echo "  3. Review $HOME_DIR/.zshrc.local for Linux-specific overrides."
fi
echo ""
