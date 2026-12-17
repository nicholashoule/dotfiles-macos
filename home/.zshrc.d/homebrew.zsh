# Homebrew
# https://docs.brew.sh/Manpage#environment
# ~/.zprofile runs `brew shellenv`; this file only sets defaults.

# Telemetry: no analytics sent to Homebrew. `brew analytics off` also records the choice for brew runs that do not
# inherit this environment.
export HOMEBREW_NO_ANALYTICS=${HOMEBREW_NO_ANALYTICS:-1}

# Uncomment defaults to use them on every machine, or set them in ~/.zshrc.d/local.zsh for this one; values already set
# take precedence.
# export HOMEBREW_NO_ENV_HINTS=${HOMEBREW_NO_ENV_HINTS:-1}  # hide hints about these variables
# export HOMEBREW_CASK_OPTS='--appdir=~/Applications'      # install apps for this user only
