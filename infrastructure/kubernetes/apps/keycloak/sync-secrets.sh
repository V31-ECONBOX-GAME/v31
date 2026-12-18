#!/usr/bin/env bash
set -euo pipefail

context=${1:-$(kubectl config current-context)}
kube=(kubectl --context "$context")

"${kube[@]}" wait --for=create namespace/keycloak --timeout=5m
"${kube[@]}" -n postgresql wait --for=create secret/keycloak-password --timeout=5m
"${kube[@]}" -n postgresql get secret keycloak-password postgresql-ca -o json |
  jq -e '
    def field($name; $key):
      (.items[] | select(.metadata.name == $name) | .data[$key] | strings | select(length > 0))
      // error("Missing " + $key + " in " + $name);
    {
      apiVersion: "v1",
      kind: "Secret",
      metadata: {name: "keycloak-db", namespace: "keycloak"},
      type: "Opaque",
      data: {
        password: field("keycloak-password"; "password"),
        "ca.crt": field("postgresql-ca"; "ca.crt")
      }
    }
  ' | "${kube[@]}" apply --server-side --field-manager=keycloak-secret-sync -f -

bootstrap=$("${kube[@]}" -n keycloak get secret keycloak-bootstrap --ignore-not-found -o name)
if [[ -z "$bootstrap" ]]; then
  openssl rand -hex 32 | tr -d '\n' |
    "${kube[@]}" -n keycloak create secret generic keycloak-bootstrap --from-file=password=/dev/stdin
fi
