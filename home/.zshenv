# .zshenv
#
# Read by every zsh, scripts included, before any other startup file, so it holds
# only what must be set that early.

# Apple Terminal keeps a separate history per window and merges it only at exit.
# Turning that off lets ~/.zshrc.d/history.zsh share one history and save each
# command as it finishes. /etc/zshrc_Apple_Terminal reads this before ~/.zshrc.
SHELL_SESSION_HISTORY=0
