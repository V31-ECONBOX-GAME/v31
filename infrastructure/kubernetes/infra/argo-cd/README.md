# Argo CD

Run from the repository root. Install TopoLVM, cert-manager, the root CA bundle and Valkey first.
Use the Kubespray Cilium settings for Istio Ambient. Back up existing Secrets and data before migration.

## Check disks

```bash
for n in 1 2 3; do
  limactl shell "worker$n" -- sudo sh -ec '
    test "$(findmnt -rn -M /var/lib/seaweedfs -t xfs -o LABEL)" = "$1"
    install -d /var/lib/seaweedfs/data
  ' sh "lima-w$n-s3" || break
done
```

## Check the published configuration

Merge the five application directories and the Argo CD configuration into `master` first.

```bash
git fetch origin master
git diff --exit-code origin/master -- infrastructure/kubernetes/apps
helmfile --kube-context v31-prod -f infrastructure/kubernetes/infra/argo-cd/helmfile.yaml diff
```

## Install or update

```bash
helmfile --kube-context v31-prod -f infrastructure/kubernetes/infra/argo-cd/helmfile.yaml sync
```

## Migrate existing chart Applications once

Use this command in place of the initial install if the nine chart Applications already exist.
It deletes only the old Application objects with no finalizers or owners, then installs the directory generator.
It leaves workloads, volumes and the separate Harbor Application in place. Sync may roll out changed workloads.

```bash
MIGRATE_LEGACY_APPS=true helmfile --kube-context v31-prod -f infrastructure/kubernetes/infra/argo-cd/helmfile.yaml sync
```

## Verify

```bash
kubectl --context v31-prod -n argocd get applicationset platform
kubectl --context v31-prod -n argocd get applications
```

Expect `istio`, `keycloak`, `postgresql`, `restate` and `seaweedfs` to become `Synced` and `Healthy`.

## Check workloads

```bash
kubectl --context v31-prod -n postgresql get clusters,databases
kubectl --context v31-prod -n seaweedfs get statefulsets,pvc
kubectl --context v31-prod -n istio-system get deployments,daemonsets
kubectl --context v31-prod get gateways.gateway.networking.k8s.io -A
kubectl --context v31-prod -n keycloak get statefulsets,deployments
kubectl --context v31-prod -n restate exec restate-0 -- restatectl partitions list
```

Check that all three PostgreSQL instances are ready, both databases are applied and both gateways are programmed.
Each SeaweedFS StatefulSet should have three ready replicas. Each of the 24 Restate partitions should have one
active leader and two active followers.

## Bootstrap

The Helmfile hook checks Cilium, installs missing Gateway API CRDs, seeds credentials and applies the
AppProject and ApplicationSet. It copies the PostgreSQL CA to Keycloak, prepares the Restate bucket
and configures partition replication. Rerun the Helmfile sync after a PostgreSQL CA change or recovery.
Restore missing credentials from backup when data already exists.

## Update applications

Merge changes under [apps](../../apps) into `master`. Argo CD discovers each direct child directory,
runs Kustomize with Helm enabled and repairs drift. Pruning is disabled. Review retired resources separately.
For a new destination or cluster-scoped kind, update [project.yaml](project.yaml) and sync the Helmfile first.

## Test against an existing cluster

```bash
(
  set -eo pipefail
  for dir in infrastructure/kubernetes/apps/*/; do
    kustomize build --enable-helm "$dir" |
      kubectl --context v31-prod apply --server-side --dry-run=server --field-manager=argocd-controller -f -
  done
)
```

## Sign in

[Open Argo CD](https://10.200.0.6) as `admin`. Copy the initial password on macOS.

```bash
kubectl --context v31-prod -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -D | pbcopy
```
