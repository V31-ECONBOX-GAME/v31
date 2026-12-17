#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
context=${1:?Kubernetes context required}
k() { kubectl --context="$context" "$@"; }
fail() { echo "$*" >&2; exit 1; }
exists() {
  local result
  result=$(k -n "$1" get "$2" --ignore-not-found -o name) || exit 1
  test -n "$result"
}

# Only the first handover needs the Git checkout and legacy Application checks.
legacy=()
if ! exists argocd applicationset/platform; then
  source=$(k create --dry-run=client -f applicationset.yaml -o json | jq -e '.spec.generators[0].git')
  repo=$(jq -er '.repoURL' <<<"$source")
  branch=$(jq -er '.revision' <<<"$source")
  rev=$(git ls-remote --exit-code "$repo" "refs/heads/$branch" | cut -f1)
  git cat-file -e "$rev^{commit}" || fail "Fetch $branch before bootstrap."
  for dir in ../../apps/*/; do
    path=infrastructure/kubernetes/apps/$(basename "$dir")/kustomization.yaml
    git show "$rev:$path" | grep '^helmCharts:' >/dev/null ||
      fail "Publish the Kustomize applications to $branch before bootstrap."
  done
  git diff --quiet "$rev" -- ../../apps ||
    fail "The local applications differ from $branch. Check out the published version first."

  previous=$(k -n argocd get applications.argoproj.io -o json)
  for pair in cloudnative-pg postgresql:cluster istio-base:base istiod istio-cni:cni ztunnel \
              keycloak:keycloakx restate-operator:restate-operator-helm seaweedfs; do
    name=${pair%:*}
    app=$(jq -c --arg name "$name" '.items[] | select(.metadata.name==$name)' <<<"$previous")
    [[ -n "$app" ]] || continue
    jq -e --arg chart "${pair#*:}" '.spec.project=="platform" and .spec.source.chart==$chart and
      (.metadata.finalizers|length)==0 and (.metadata.ownerReferences|length)==0 and
      .operation==null and .metadata.deletionTimestamp==null' <<<"$app" >/dev/null ||
      fail "Cannot safely hand over Application $name."
    legacy+=("$name")
  done
  if (( ${#legacy[@]} )) && [[ ${MIGRATE_LEGACY_APPS:-false} != true ]]; then
    fail "Legacy Applications still exist. Follow the migration in the Argo CD README."
  fi
fi

k -n argocd get cm argocd-cm -o json | jq -e '.data["kustomize.buildOptions"] | contains("--enable-helm")' >/dev/null ||
  fail "Enable Helm in Argo CD before bootstrap."
k -n kube-system get cm cilium-config -o json |
  jq -e '.data["cni-exclusive"]=="false" and .data["bpf-lb-sock-hostns-only"]=="true"' >/dev/null ||
  fail "Apply the Kubespray Cilium settings for Istio Ambient first."
gateway_crd=$(k get crd gateways.gateway.networking.k8s.io --ignore-not-found -o name)
if [[ -z "$gateway_crd" ]]; then
  file=$(mktemp)
  trap 'rm -f "$file"' EXIT
  curl -fsSL https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.5.1/standard-install.yaml -o "$file"
  echo "751002b3b91a87f7ae3bd2517c79a47a8d7ed6702901808a1cf9bd97d284f9b8  $file" | shasum -a 256 -c -
  k apply --server-side -f "$file"
fi
k wait --for=condition=Established crd/gateways.gateway.networking.k8s.io crd/httproutes.gateway.networking.k8s.io

# Seed credentials outside Git. Argo CD manages the namespace labels on sync.
for ns in keycloak postgresql seaweedfs; do
  found=$(k get namespace "$ns" --ignore-not-found -o name)
  [[ -n "$found" ]] || k create namespace "$ns"
done
for user in harbor keycloak; do
  if ! exists postgresql "secret/$user-db"; then
    if exists "$user" "secret/$user-db" || exists postgresql service/postgresql-rw; then
      fail "Restore postgresql/$user-db from backup."
    fi
    openssl rand -hex 32 | tr -d '\n' |
      k -n postgresql create secret generic "$user-db" --type=kubernetes.io/basic-auth \
        --from-literal=username="$user" --from-file=password=/dev/stdin
  fi
done
k -n postgresql get secret keycloak-db -o json |
  jq -e 'select(.data.password|length>0) | {apiVersion:"v1",kind:"Secret",
    metadata:{namespace:"keycloak",name:"keycloak-db"},data:{password:.data.password}}' |
  k apply --server-side -f -
if ! exists keycloak secret/keycloak-bootstrap; then
  if exists keycloak statefulset/keycloak; then fail "Restore keycloak/keycloak-bootstrap from backup."; fi
  openssl rand -hex 24 | tr -d '\n' |
    k -n keycloak create secret generic keycloak-bootstrap --from-file=password=/dev/stdin
fi
if ! exists seaweedfs secret/s3-config; then
  if exists restate secret/restate-s3 || exists harbor secret/harbor-s3 || exists seaweedfs statefulset/seaweedfs-filer; then
    fail "Restore seaweedfs/s3-config from backup."
  fi
  openssl rand -hex 32 | jq -Rs '{identities:[{name:"restate",
    credentials:[{accessKey:"restate",secretKey:rtrimstr("\n")}],
    actions:["Read:restate","Write:restate","List:restate","Tagging:restate"]}]}' |
    k -n seaweedfs create secret generic s3-config --from-file=seaweedfs_s3_config=/dev/stdin
fi
restate_credentials() {
  k -n seaweedfs get secret s3-config -o json |
    jq -e '.data.seaweedfs_s3_config | @base64d | fromjson | .identities[] |
      select(.name=="restate") | .credentials[0] | select(.accessKey and .secretKey) |
      {apiVersion:"v1",kind:"Secret",metadata:{namespace:"restate",name:"restate-s3"},
       data:{accessKey:(.accessKey|@base64),secretKey:(.secretKey|@base64)}}'
}
restate_credentials >/dev/null || fail "Restore the Restate identity in seaweedfs/s3-config."

# Only explicitly requested migrations may remove old, unowned Application objects.
k apply --dry-run=server -f project.yaml -f applicationset.yaml
if (( ${#legacy[@]} )); then
  k -n argocd delete applications.argoproj.io "${legacy[@]}" --cascade=orphan
fi
k apply -f project.yaml -f applicationset.yaml
k -n argocd wait --for=condition=ResourcesUpToDate applicationset/platform --timeout=300s

# These inputs exist only after the database and storage controllers start.
k -n postgresql wait --for=create secret/postgresql-ca --timeout=900s
k -n postgresql get secret postgresql-ca -o json |
  jq -e 'select(.data["ca.crt"] | length>0) | {apiVersion:"v1",kind:"ConfigMap",
    metadata:{name:"postgresql-ca",namespace:"keycloak"},data:{"ca.crt":(.data["ca.crt"]|@base64d)}}' |
  k apply --server-side -f -
k -n seaweedfs wait --for=create statefulset/seaweedfs-filer --timeout=600s
for component in master volume filer; do
  k -n seaweedfs rollout status "statefulset/seaweedfs-$component" --timeout=900s
done
weed_shell() { printf '%s\n' "$1" | k -n seaweedfs exec -i seaweedfs-filer-0 -- /usr/bin/weed shell; }
has_bucket() { weed_shell s3.bucket.list | awk '$1=="restate"{found=1} END{exit !found}'; }
if ! has_bucket; then
  weed_shell 's3.bucket.create --name restate'
  has_bucket
fi
if ! weed_shell fs.configure | jq -e 'any(.locations[]?; .locationPrefix=="/buckets/restate/" and .replication=="002")' >/dev/null; then
  weed_shell 'fs.configure -locationPrefix=/buckets/restate/ -replication=002 -apply'
fi
# The operator owns this namespace.
k wait --for=create namespace/restate --timeout=600s
restate_credentials | k apply --server-side -f -
k -n restate wait --for=create statefulset/restate --timeout=300s
k -n restate rollout status statefulset/restate --timeout=900s
k wait --for=condition=Ready restatecluster/restate --timeout=900s
if ! k -n restate exec restate-0 -- restatectl config get | grep 'Partition replication: {node: 3}' >/dev/null; then
  k -n restate exec restate-0 -- restatectl config set --partition-replication 3 --yes
fi
