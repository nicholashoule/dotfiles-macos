# .zprofile
#
# Login shell setup, read before ~/.zshrc. macOS Terminal and iTerm2 open a login shell for each window, so this runs
# once per window there.
#
# Order of operations:
#   1. /etc/zprofile   runs path_helper, which rebuilds PATH from /etc/paths
#   2. this file       Homebrew's environment, after path_helper so it stays first
#   3. ~/.zshrc        interactive setup
#
# Keep per-shell settings (aliases, completions, prompt) in ~/.zshrc or ~/.zshrc.d; this file is for work that only
# needs to happen at login.

# Homebrew lives in /opt/homebrew on Apple silicon and /usr/local on Intel. `brew shellenv` sets HOMEBREW_PREFIX and
# puts brew's directories first on PATH; its output runs only if brew produced it successfully. It also adds to INFOPATH
# each time, so typeset -U keeps the entries unique in a login shell started from another shell.
for brew_bin in /opt/homebrew/bin/brew /usr/local/bin/brew; do
    if [[ -x $brew_bin ]] && brew_env=$("$brew_bin" shellenv); then
        typeset -TU INFOPATH infopath
        eval "$brew_env"
        break
    fi
done
unset brew_bin brew_env
