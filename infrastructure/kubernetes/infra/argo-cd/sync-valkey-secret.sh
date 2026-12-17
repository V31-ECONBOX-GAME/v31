#!/usr/bin/env bash
set -euo pipefail

context=${1:-$(kubectl config current-context)}
kube=(kubectl --context "$context")

"${kube[@]}" create namespace argocd --dry-run=client -o yaml |
  "${kube[@]}" apply --server-side -f -

"${kube[@]}" -n valkey get secret valkey-credentials valkey-sentinel-credentials -o json |
  jq -e '
    def password($name):
      (.items[] | select(.metadata.name == $name) | .data.password | strings | select(length > 0))
      // error("Missing password in Secret " + $name);
    {
      apiVersion: "v1",
      kind: "Secret",
      metadata: {name: "argocd-valkey", namespace: "argocd"},
      type: "Opaque",
      data: {
        "redis-username": ("default" | @base64),
        "redis-password": password("valkey-credentials"),
        "redis-sentinel-username": ("sentinel" | @base64),
        "redis-sentinel-password": password("valkey-sentinel-credentials")
      }
    }
  ' | "${kube[@]}" apply --server-side --field-manager=argocd-valkey-sync -f -
