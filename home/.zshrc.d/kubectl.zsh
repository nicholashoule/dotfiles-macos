# kubectl
# https://kubernetes.io/docs/concepts/configuration/organize-cluster-access-kubeconfig/
# Uncomment defaults to use them; values already set take precedence.
# Kubeconfig files hold cluster credentials; keep them out of this repository.
# export KUBECONFIG=${KUBECONFIG:-$HOME/.kube/config}  # colon-separated files are merged
# export KUBE_EDITOR=${KUBE_EDITOR:-vim}

# The generated completion runs only if kubectl produced it successfully.
if [[ -o interactive ]] && (( $+functions[compdef] )) && command -v kubectl >/dev/null; then
    if kubectl_completion=$(kubectl completion zsh); then
        eval "$kubectl_completion"
    fi
    unset kubectl_completion
    # alias k=kubectl
fi
