#!/usr/bin/env bash
# cspell:words vimrc psql iterm appimage bname dconf
set -eu
set -o pipefail
if [[ "${TRACE-0}" == "1" ]]; then set -o xtrace; fi
SCRIPT_DIR=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )
BACKUP_DIR="$SCRIPT_DIR/.backups/$(date +%Y%m%d%H%M%S)"

#
# helper functions
#

function run {
    c="${1%/}"
    if [ "$c" == "nvim" ]; then
        c="vim"
    fi
    c="link_$c"
    "$c"
}

function link_all {
    echo "Linking all configs"
    for dir in "$SCRIPT_DIR"/*/
    do
        dir=${dir%*/}
        dir=${dir##*/}
        if [ "$dir" != "~" ];
        then
            run $dir
        fi
    done
}

function make_link {
    target="$1"
    src="$2"

    if [ -L "$src" ]; then
        rm "$src"
    fi
    if [ -e "$src" ]; then
        mkdir -p "$BACKUP_DIR"
        backup_path="$BACKUP_DIR$src"
        mkdir -p "$(dirname "$backup_path")"
        echo "$src already exists, backing up to $backup_path"
        mv "$src" "$backup_path"
    fi
    parent_dir=$(dirname "$src")
    mkdir -p "$parent_dir"
    echo "Creating symlink for $src --> $target"
    ln -sf "$target" "$src"
}

function get_submodule {
    REPO="$1"
    FOLDER="$2"

    if [ ! -e "$FOLDER" ];
    then
        echo "Cloning $REPO to $FOLDER"
        git clone --depth 1 "$REPO" "$FOLDER"
    else
        echo "Updating git repo in $FOLDER"
        git --git-dir="$FOLDER/.git" pull
    fi
}

#
# config functions
#

function link_code-server {
    make_link "$SCRIPT_DIR/code-server" "$HOME/.config/code-server"
    mkdir -p "$HOME/.local/code-server"
    echo "To enable code-server user service, run:"
    echo "systemctl --user enable --now code-server"
    echo ""
}

function link_vim {
    VUNDLE_URL="https://github.com/gmarik/Vundle.vim.git"
    VUNDLE_DIR="$SCRIPT_DIR/vim/vim/bundle/Vundle.vim"

    if [ ! -e "$VUNDLE_DIR" ];
    then
        echo "Downloading Vundle"
        get_submodule "$VUNDLE_URL" "$VUNDLE_DIR"
    fi

    echo "Linking vim"
    make_link "$SCRIPT_DIR/vim/vimrc" "$HOME/.vimrc"
    make_link "$SCRIPT_DIR/vim/vim" "$HOME/.vim"
    make_link "$SCRIPT_DIR/nvim" "$HOME/.config/nvim"

    echo "Downloading plugins"
    vim +PluginInstall +qall
}


function link_git {
    echo "Linking git"
    for file in "$SCRIPT_DIR"/git/*;
    do
        bname=$(basename "$file")
        make_link "$SCRIPT_DIR/git/$bname" "$HOME/.$bname"
    done
}

function link_psql {
    echo "Linking psql"
    for file in "$SCRIPT_DIR"/psql/*;
    do
        bname=$(basename "$file")
        make_link "$file" "$HOME/.$bname"
    done
}

function link_shell {
    echo "Linking shell"
    for file in "$SCRIPT_DIR"/shell/*;
    do
        bname=$(basename "$file")
        make_link "$SCRIPT_DIR/shell/$bname" "$HOME/.$bname"
    done
}

function link_tmux {
    echo "Linking tmux"
    make_link "$SCRIPT_DIR/tmux/tmux.conf" "$HOME/.tmux.conf"
}

function link_sqlite {
    echo "Linking sqlite"
    make_link "$SCRIPT_DIR/sqlite/sqliterc" "$HOME/.sqliterc"
}

function link_docker-plugins {
    echo "Linking Docker"
    make_link "$SCRIPT_DIR/docker-plugins" "$HOME/.docker/cli-plugins"
}

function link_scripts {
    echo "Linking scripts"
    for script in "$SCRIPT_DIR"/scripts/*
    do
        bname=$(basename "$script")
        name="${bname%.*}"
        make_link "$script" "$HOME/.local/bin/$name"
    done
}

function link_ssh {
    echo "Linking SSH TODO"
    # TODO
}

function link_gnome {
    echo "Updating Gnome Settings"
    "$SCRIPT_DIR/gnome/setup_gnome.sh"
}

function link_iterm2 {
    echo "Linking iterm2"
    "$SCRIPT_DIR/iterm2/iterm2.sh"
}

function link_appimage {
    local pattern="$1"
    local desktop_file="$2"

    # shellcheck disable=SC2206
    appimage=( $HOME/.local/bin/$pattern )
    if [ -f "${appimage[0]}" ]; then
        echo ">> found: appimage: ${appimage[0]}"
        make_link "$SCRIPT_DIR/apps/$desktop_file" "$HOME/.local/share/applications/$desktop_file"
    fi
}

function link_apps {
    echo "Linking apps"
    if [ "$(uname)" != "Linux" ]; then
        echo "Apps only supported on Linux"
        exit 1
    fi
    for app in "$SCRIPT_DIR"/apps/*.desktop
    do
        bname=$(basename "$app")
        # only copy if app is installed or if named *-app.desktop
        if [[ "$bname" == *-app.desktop ]]; then
            echo "STATIC APP: $bname"
            make_link "$app" "$HOME/.local/share/applications/$bname"
        elif [ -f "/usr/share/applications/$bname" ]; then
            echo ">> $bname installed"
            make_link "$app" "$HOME/.local/share/applications/$bname"
        else
            echo "app $bname not found, skipping..."
        fi
    done


    ## AppImage files in ~/.local/bin
    link_appimage "OrcaSlicer*.AppImage" "orcaslicer.desktop"
    link_appimage "FreeCAD*.AppImage" "freecad.desktop"

    ## CLIs bundled inside desktop apps
    # OpenCode desktop ships its CLI but does not put it on PATH
    if [ -x "/opt/OpenCode/resources/opencode-cli" ]; then
        echo ">> found: OpenCode desktop CLI"
        make_link "/opt/OpenCode/resources/opencode-cli" "$HOME/.local/bin/opencode"
    fi

    update-desktop-database "$HOME/.local/share/applications/"
}

function link_claude {
    echo "Linking Claude Code"
    make_link "$SCRIPT_DIR/claude/settings.json" "$HOME/.claude/settings.json"
    make_link "$SCRIPT_DIR/claude/ccstatusline/settings.json" "$HOME/.ccstatusline/settings.json"
}

function link_opencode {
    echo "Linking opencode"
    # Link files individually: ~/.config/opencode also holds secrets (omlx.key, service.json)
    make_link "$SCRIPT_DIR/opencode/opencode.json" "$HOME/.config/opencode/opencode.json"
    for file in "$SCRIPT_DIR"/opencode/plugins/*
    do
        bname=$(basename "$file")
        make_link "$file" "$HOME/.config/opencode/plugins/$bname"
    done
    if [ ! -s "$HOME/.config/opencode/omlx.key" ]; then
        echo "> oMLX models need an API key in ~/.config/opencode/omlx.key (chmod 600)"
    fi
}

function link_environment.d {
    echo "Linking environment.d"
    for file in "$SCRIPT_DIR"/environment.d/*
    do
        bname=$(basename "$file")
        echo "linking env: $file"
        make_link "$file" "$HOME/.config/environment.d/$bname"
    done
    echo "> You need to log out and back it to have the new environment take effect."
}

function link_bash-completion {
    echo "Linking bash-completion"
    mkdir -p "$HOME/.local/share/bash-completion/completions"

    # 1Password CLI
    # Re-run setup.sh if op is updated to regenerate completions
    if command -v op &> /dev/null; then
        echo "Generating op completion"
        op completion bash > "$HOME/.local/share/bash-completion/completions/op"
    fi
}

function link_dev {
    run git
    run vim
    run shell
    run scripts
    run tmux
    run psql
    run sqlite
    run bash-completion
}

function link_server {
    link_dev
    run claude
    run code-server
    run docker-plugins
    run ssh
}


function link_mac {
    link_dev
    run iterm2
}

function link_linux_desktop {
    link_server
    run apps
    run opencode
    run environment.d

    # if dconf for gnome is present, restore gnome settings
    if command -v "dconf" &> /dev/null; then
        run gnome
    fi
}

args=("$@")

function auto {
    # test if running in codespaces
    if [ "${CODESPACES-}" = true ] ; then
        echo 'Enabling codespaces mode'
        args+=(dev)
    fi

    # If running over ssh, assume server
    if [[ -n "${SSH_CONNECTION:-}" ]] || [[ -n "${SSH_CLIENT:-}" ]]; then
        echo 'SSH detected: Enabling server mode'
        args+=(server)
    fi

    # Running in a desktop session (value will be "wayland" or "x11")
    if [[ "${XDG_SESSION_TYPE:-}" == "wayland" ]] || [[ "${XDG_SESSION_TYPE:-}" == "x11" ]]; then
        echo "${XDG_SESSION_TYPE:-} detected: Enabling desktop mode"
        args+=(linux_desktop)
    fi

    # Running on macOS
    if [[ "$OSTYPE" == "darwin"* ]]; then
        echo 'macOS detected: Enabling Mac mode'
        args+=(mac)
    fi
}

if [ "${#args[@]}" -eq 0 ];
then
    echo "No arguments provided, running in auto mode"
    auto
fi

# run all links
for arg in "${args[@]}"
do
    run "$arg"
done

# Ensure dotfiles have secure permissions (not group-writable)
echo "Fixing dotfile permissions..."
find "$SCRIPT_DIR" -type f -exec chmod g-w {} +
echo "Done!"

