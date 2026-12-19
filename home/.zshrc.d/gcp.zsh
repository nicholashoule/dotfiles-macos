# Google Cloud CLI
# https://cloud.google.com/sdk/docs/properties
# CLOUDSDK_<SECTION>_<PROPERTY> overrides gcloud config; credentials stay in ~/.config/gcloud.

# Quiet by default: no survey prompts and no usage statistics sent to Google.
export CLOUDSDK_SURVEY_DISABLE_PROMPTS=${CLOUDSDK_SURVEY_DISABLE_PROMPTS:-true}
export CLOUDSDK_CORE_DISABLE_USAGE_REPORTING=${CLOUDSDK_CORE_DISABLE_USAGE_REPORTING:-true}

# Uncomment defaults to use them on every machine, or set them in ~/.zshrc.d/local.zsh for this one; values already set
# take precedence.
# export CLOUDSDK_CORE_PROJECT=${CLOUDSDK_CORE_PROJECT:-example-project}
# export CLOUDSDK_COMPUTE_REGION=${CLOUDSDK_COMPUTE_REGION:-us-central1}
# export CLOUDSDK_COMPUTE_ZONE=${CLOUDSDK_COMPUTE_ZONE:-us-central1-a}
# export GOOGLE_CLOUD_PROJECT=${GOOGLE_CLOUD_PROJECT:-example-project}  # client libraries

# An archive install in ~/google-cloud-sdk is wired up here, so install.sh need not edit ~/.zshrc. It goes first on
# PATH, also when it is there already, as ~/.dotnet does in dotnet.zsh. The Homebrew cask already links gcloud; only its
# completion script is loaded.
gcloud_sdk="$HOME/google-cloud-sdk"
if [[ -d $gcloud_sdk/bin ]]; then
    path=("$gcloud_sdk/bin" ${path:#$gcloud_sdk/bin})
elif [[ -n ${HOMEBREW_PREFIX-} && -d $HOMEBREW_PREFIX/share/google-cloud-sdk ]]; then
    gcloud_sdk="$HOMEBREW_PREFIX/share/google-cloud-sdk"
fi
if [[ -o interactive && -f $gcloud_sdk/completion.zsh.inc ]] && (( $+functions[compdef] )); then
    source "$gcloud_sdk/completion.zsh.inc"
fi
unset gcloud_sdk
