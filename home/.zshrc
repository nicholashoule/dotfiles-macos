# .zshrc
#
# Interactive shell setup. zsh reads this for every interactive shell, login or
# not; macOS Terminal and iTerm2 open login shells, so ~/.zprofile runs first.
# Scripts do not read it, but programs launched from the shell inherit its exports.
#
# Order of operations:
#   1. ~/.zshenv                  every zsh, scripts included
#   2. /etc/zprofile, ~/.zprofile login shells: path_helper, then Homebrew
#   3. /etc/zshrc                 system defaults (history file, key bindings)
#   4. this file                  ~/.local/bin and ~/bin lead PATH so user tools
#                                 win, and the helpers in ~/.local/share/helpers/sh
#                                 go last; DO_NOT_TRACK opts out of telemetry;
#                                 ls colors; the completion system
#   5. ~/.zshrc.d/*.zsh           one file per tool, sourced in alphabetical order;
#                                 prefix a name with 00- or zz- to run it first or last.
#                                 Machine-specific settings go in an unmanaged
#                                 ~/.zshrc.d/local.zsh, which loads with the others.
#
# Startup cost: this runs for every new shell, so keep it fast.
#   - typeset -U keeps PATH and fpath entries unique, so re-sourcing this file or
#     nesting shells does not grow them.
#   - Snippets skip missing tools and load completions and the prompt only in
#     interactive shells.
#   - compinit and each command substitution (go env, completion generators,
#     prompt init) take time; measure the total with: time zsh -i -c exit

# User specific environment
# Duplicates are dropped from the end, so ~/.local/bin and ~/bin stay first.
typeset -U path fpath
path=("$HOME/.local/bin" "$HOME/bin" $path)
# Helper commands from this repository, appended so they never shadow another
# command; typeset -U drops the new copy when one is already on PATH.
if [[ -d $HOME/.local/share/helpers/sh ]]; then
    path+=("$HOME/.local/share/helpers/sh")
fi
export PATH

# Opt out of telemetry in tools that honor the Console Do Not Track convention;
# tool-specific opt-outs live in ~/.zshrc.d.
export DO_NOT_TRACK=${DO_NOT_TRACK:-1}

# Colors: CLICOLOR turns on BSD ls colors when ls writes to a terminal, and
# LSCOLORS picks them (see `man ls`).
export CLICOLOR=${CLICOLOR:-1}
export LSCOLORS=${LSCOLORS:-Gxfxcxdxbxegedabagacad}

# Completion: Homebrew's zsh functions, then compinit once per shell. -i skips
# directories that others can write to instead of prompting; if Homebrew
# completions go missing, run: chmod -R go-w "$(brew --prefix)/share"
# bashcompinit adds `complete` for tools that ship bash-style completion.
# Completion lists use the default colors.
if [[ -n ${HOMEBREW_PREFIX-} ]]; then
    fpath=("$HOMEBREW_PREFIX/share/zsh/site-functions" $fpath)
fi
autoload -Uz compinit bashcompinit
compinit -i
bashcompinit
zstyle ':completion:*' list-colors ''

# User specific aliases and functions
# (N) skips the loop when there are no snippets; -f skips dangling links (for
# example, after the clone moves).
for rc in ~/.zshrc.d/*.zsh(N); do
    if [[ -f $rc ]]; then
        source "$rc"
    fi
done
unset rc
