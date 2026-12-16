# Homebrew packages for this setup, installed as ~/.Brewfile, the file that `brew bundle --global` reads by default.
# https://docs.brew.sh/Brew-Bundle-and-Brewfile
# Install or upgrade everything with the brew-bundle.sh helper, which the brew-bundle setup step runs, or with `brew
# bundle --global`.
# homebrew/core and homebrew/cask need no tap, and the fonts from the retired homebrew/cask-fonts tap now live in
# homebrew/cask.

# Install apps and fonts for this user only, and require checksums.
cask_args appdir: "~/Applications", require_sha: true

# Command-line tools
brew "coreutils" if OS.mac?  # GNU core utilities, g-prefixed
brew "dos2unix" if OS.mac?   # Convert DOS line endings to Unix line endings
brew "findutils" if OS.mac?  # GNU find, locate, updatedb, and xargs, g-prefixed
brew "fzf" if OS.mac?        # Fuzzy finder
brew "gnupg" if OS.mac?      # GnuPG for macOS, needed for signing commits
brew "jq" if OS.mac?         # Command-line JSON processor
brew "ripgrep" if OS.mac?    # Fast recursive search (rg)
brew "shellcheck" if OS.mac? # the repository's pre-commit hook runs it on staged Bash files
brew "tmux" if OS.mac?       # Terminal multiplexer
brew "tree" if OS.mac?       # Display directories as trees
brew "wget" if OS.mac?       # Download files from the web
brew "kubectx" if OS.mac?    # Switch between Kubernetes contexts and namespaces
brew "uv" if OS.mac?         # Extremely fast Python package installer and resolver, written in Rust

# Oh My Posh prompt, only where the oh-my-posh setup step installed it, so this upgrades it and never adds it for
# someone who uses another prompt. Trusts only that formula from its tap. https://ohmyposh.dev/docs/installation/macos
if File.exist?("#{HOMEBREW_PREFIX}/bin/oh-my-posh")
  tap "jandedobbeleer/oh-my-posh", trusted: {
    formula: "oh-my-posh"
  }
  brew "jandedobbeleer/oh-my-posh/oh-my-posh"
end

# Font
cask "font-meslo-lg-nerd-font" # MesloLGL Nerd Font, for the icons prompts show

# VS Code extensions are in ~/.config/vscode/extensions.txt, which install-vscode.sh installs.
