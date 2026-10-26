# Homebrew packages for this setup, installed as ~/.Brewfile, the file that
# `brew bundle --global` reads by default.
# https://docs.brew.sh/Brew-Bundle-and-Brewfile
# Install or upgrade everything with the brew-bundle.sh helper, which the
# brew-bundle setup step runs, or with `brew bundle --global`.
# homebrew/core and homebrew/cask need no tap, and the fonts from the retired
# homebrew/cask-fonts tap now live in homebrew/cask.

# Install apps and fonts for this user only, and require checksums.
cask_args appdir: "~/Applications", require_sha: true

# Command-line tools
brew "coreutils" if OS.mac?  # GNU core utilities, g-prefixed
brew "dos2unix" if OS.mac?   # Convert DOS line endings to Unix line endings
brew "findutils" if OS.mac?  # GNU find, locate, updatedb, and xargs, g-prefixed
brew "gnupg" if OS.mac?      # GnuPG for macOS, needed for signing commits
brew "jq" if OS.mac?         # Command-line JSON processor
brew "shellcheck" if OS.mac? # the repository's pre-commit hook runs it on staged Bash files
brew "tmux" if OS.mac?       # Terminal multiplexer
brew "tree" if OS.mac?       # Display directories as trees
brew "wget" if OS.mac?       # Download files from the web
brew "kubectx" if OS.mac?    # Switch between Kubernetes contexts and namespaces
brew "uv" if OS.mac?         # Extremely fast Python package installer and resolver, written in Rust

# Trusts only named formulae, casks or commands from a tap.
# Oh My Posh prompt tap (trusting ONLY the bare oh-my-posh formula)
tap "jandedobbeleer/oh-my-posh", trusted: {
  formula: "oh-my-posh"
}

# Prompt and font. The oh-my-posh setup step installs the formula first and turns
# on config auto-reload; brew-bundle then keeps it upgraded.
brew "jandedobbeleer/oh-my-posh/oh-my-posh" # Oh My Posh prompt formula, https://ohmyposh.dev/docs/installation/macos
cask "font-meslo-lg-nerd-font"              # MesloLGL Nerd Font for the prompt's glyphs, used by Oh My Posh

# VS Code extensions, off by default. Uncomment a line to have brew bundle install
# that extension for this user; it needs VS Code's `code` command on PATH.
# vscode "editorconfig.editorconfig" # EditorConfig support for VS Code
# vscode "ms-vscode.cpptools"        # C/C++ support for VS Code
