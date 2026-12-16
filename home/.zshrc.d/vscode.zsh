# Visual Studio Code
# https://code.visualstudio.com/docs/setup/mac
# The Homebrew cask links `code` into Homebrew's bin. Otherwise the command inside the app bundle in /Applications or
# ~/Applications (~/.Brewfile's cask directory) joins PATH.
if ! command -v code >/dev/null; then
    for vscode_bin in "/Applications/Visual Studio Code.app/Contents/Resources/app/bin" \
        "$HOME/Applications/Visual Studio Code.app/Contents/Resources/app/bin"; do
        if [[ -d $vscode_bin ]]; then
            path+=("$vscode_bin")
            break
        fi
    done
    unset vscode_bin
fi
