# zsh history
# https://zsh.sourceforge.io/Doc/Release/Options.html#History
# Two layers keep every command without slowing the shell. zsh reads the whole
# history file into every new shell and keeps the list in memory, so the live
# history (HISTSIZE, SAVEHIST) is sized to load fast; every command also goes to
# an archive that zsh never loads, so nothing is lost. hgrep searches it.
# ~/.zshenv turns off Apple Terminal's per-window history so this one history is
# shared.
HISTFILE="${ZDOTDIR:-$HOME}/.zsh_history"

# The archive: ~/.local/state/zsh/history unless HISTARCHIVE is set, in a
# ~/.zshrc.d file that sorts before this one (such as 00-local.zsh) or in the
# environment. The first shell to find it missing starts it from the history
# file; noclobber leaves it alone for a second shell starting at the same
# moment. Like the history file, only you can read it.
HISTARCHIVE=${HISTARCHIVE:-${XDG_STATE_HOME:-$HOME/.local/state}/zsh/history}
if [[ -o interactive && ! -e $HISTARCHIVE ]]; then
    (
        umask 077
        mkdir -p -- "${HISTARCHIVE:h}" && setopt noclobber && cat -- "$HISTFILE" >"$HISTARCHIVE"
    ) 2>/dev/null
fi

# Assigned directly rather than as ${VAR:-default}: /etc/zshrc sets these before
# this runs, so a default would never apply. Override any of them in an unmanaged
# file that sorts later, such as local.zsh.
HISTSIZE=100000                # entries kept in memory
SAVEHIST=100000                # entries kept in the history file
setopt EXTENDED_HISTORY        # record when each command started and how long it ran
setopt INC_APPEND_HISTORY_TIME # write each command to the file as soon as it finishes
setopt HIST_IGNORE_SPACE       # skip commands typed with a leading space
setopt HIST_IGNORE_ALL_DUPS    # drop the older copy when a command repeats
setopt HIST_REDUCE_BLANKS      # trim superfluous blanks
setopt HIST_VERIFY             # show history expansions before running them

# __dotfiles_history_archive LINE appends LINE, a command zsh is about to run, to
# the archive with its start time, in the format EXTENDED_HISTORY writes (a line
# break inside a command becomes a backslash and a new line). Empty lines, lines
# typed with a leading space, and a repeat of the line before are skipped. A
# single append per command never overwrites another shell's. An archive deleted
# meanwhile is created again, readable only by you. It returns 0, so zsh still
# saves the line to its own history.
__dotfiles_history_archive() {
    local nl=$'\n'
    local line=${1%$nl}
    if [[ -n $line && $line != ' '* && $line != "${__dotfiles_history_last-}" ]]; then
        if [[ ! -e $HISTARCHIVE ]]; then
            (umask 077 && mkdir -p -- "${HISTARCHIVE:h}" && : >>"$HISTARCHIVE") 2>/dev/null
        fi
        print -r -- ": ${EPOCHSECONDS}:0;${line//$nl/\\$nl}" 2>/dev/null >>"$HISTARCHIVE"
        __dotfiles_history_last=$line
    fi
    return 0
}
zmodload -F zsh/datetime p:EPOCHSECONDS
autoload -Uz add-zsh-hook
add-zsh-hook zshaddhistory __dotfiles_history_archive

# Completing words from history (M-/): a menu, without duplicates
zstyle ':completion:*:history-words' menu yes
zstyle ':completion:*:history-words' remove-all-dups yes
