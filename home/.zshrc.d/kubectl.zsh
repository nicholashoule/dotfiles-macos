# kubectl
# https://kubernetes.io/docs/concepts/configuration/organize-cluster-access-kubeconfig/
# Uncomment defaults to use them on every machine, or set them in ~/.zshrc.d/local.zsh for this one; values already set
# take precedence. Kubeconfig files hold cluster credentials; keep them out of this repository.
# export KUBECONFIG=${KUBECONFIG:-$HOME/.kube/config}  # colon-separated files are merged
# export KUBE_EDITOR=${KUBE_EDITOR:-vim}

# The first Tab after kubectl loads its completion (see 00-completion.zsh).
if [[ -o interactive ]] && command -v kubectl >/dev/null; then
    lazy_completion kubectl kubectl completion zsh
    # alias k=kubectl
fi
