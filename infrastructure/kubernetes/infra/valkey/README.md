## 1. 删除

```bash
cd /Users/wangxiang/IdeaProjects/v31/infrastructure/kubernetes/infra/valkey

helmfile --kube-context v31-prod -l name=valkey destroy --deleteWait

# 删除 TLS 证书和密码
kubectl --context v31-prod -n valkey delete certificate valkey-tls --ignore-not-found
kubectl --context v31-prod -n valkey delete secret valkey-tls --ignore-not-found
kubectl --context v31-prod -n valkey delete secret valkey-credentials valkey-sentinel-credentials --ignore-not-found

# 停止向 valkey 分发根证书
kubectl --context v31-prod label namespace valkey v31bank.org/trust-root-ca-
kubectl --context v31-prod -n valkey delete configmap root-ca --ignore-not-found

# 删除三个数据卷，数据将丢失
kubectl --context v31-prod -n valkey delete pvc valkey-data-valkey-0 valkey-data-valkey-1 valkey-data-valkey-2 --ignore-not-found

# 删除命名空间会一并删除其中的所有资源，包括未单独删除的 PVC
kubectl --context v31-prod delete namespace valkey --ignore-not-found
```

## 2. 安装

```bash
cd /Users/wangxiang/IdeaProjects/v31/infrastructure/kubernetes/infra/valkey

# 先按 cert-manager 和 topolvm 的 README 完成安装，准备至少 3 个可调度节点

# 仅首次安装时创建命名空间，分别生成 Valkey 和 Sentinel 的密码
kubectl --context v31-prod create namespace valkey
for secret in valkey-credentials valkey-sentinel-credentials; do
  openssl rand -hex 32 | sed 's/^/password=/' | \
    kubectl --context v31-prod -n valkey create secret generic "$secret" --from-env-file=/dev/stdin || break
done

# Helmfile 自动申请 TLS 证书，安装 Valkey 和 Sentinel
helmfile --kube-context v31-prod sync
kubectl --context v31-prod -n valkey get pods -o wide
```
