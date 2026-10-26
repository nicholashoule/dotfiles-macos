# zsh history
# https://zsh.sourceforge.io/Doc/Release/Options.html#History
# Assigned directly rather than as ${VAR:-default}: /etc/zshrc sets these before
# this runs, so a default would never apply. Override any of them in an unmanaged
# file that sorts later, such as local.zsh. ~/.zshenv turns off Apple Terminal's
# per-window history so this one history is shared.
HISTFILE="${ZDOTDIR:-$HOME}/.zsh_history"
HISTSIZE=50000                 # entries kept in memory
SAVEHIST=50000                 # entries kept in the history file
setopt EXTENDED_HISTORY        # record when each command started and how long it ran
setopt INC_APPEND_HISTORY_TIME # write each command to the file as soon as it finishes
setopt HIST_IGNORE_SPACE       # skip commands typed with a leading space
setopt HIST_IGNORE_ALL_DUPS    # drop the older copy when a command repeats
setopt HIST_REDUCE_BLANKS      # trim superfluous blanks
setopt HIST_VERIFY             # show history expansions before running them

# Completing words from history (M-/): a menu, without duplicates
zstyle ':completion:*:history-words' menu yes
zstyle ':completion:*:history-words' remove-all-dups yes
