## 1. 删除

```bash
cd /Users/wangxiang/IdeaProjects/v31/infrastructure/kubernetes/infra/argo-cd

helmfile --kube-context v31-prod destroy --deleteWait
kubectl --context v31-prod -n argocd delete secret \
  argocd-valkey argocd-server-tls argocd-repo-server-serving-tls --ignore-not-found
```

## 2. 安装

```bash
cd /Users/wangxiang/IdeaProjects/v31/infrastructure/kubernetes/infra/argo-cd

# 先安装 cert-manager、External Secrets、启用 TLS 的 Valkey 和 Reloader
# Repo Server 的 TLS Secret 更新后，Reloader 会自动重启 Repo Server
kubectl --context v31-prod wait --for=condition=Ready --timeout=120s clusterissuer/infra-ca
helmfile --kube-context v31-prod sync

# 检查 Valkey 凭据、证书和入口 IP
kubectl --context v31-prod -n argocd wait --for=condition=Ready --timeout=120s \
  externalsecret/argocd-valkey certificate/argocd-server certificate/argocd-repo-server
kubectl --context v31-prod -n argocd get svc argocd-server
```

## 3. 访问

```bash
cd /Users/wangxiang/IdeaProjects/v31/infrastructure/kubernetes/infra/argo-cd

# 验证 HTTPS
curl --fail --cacert ../cert-manager/ca-config/certificates/root/root-ca.crt https://10.200.0.2/healthz

# macOS 信任根 CA 后，用 admin 和初始密码登录
kubectl --context v31-prod -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo
open https://10.200.0.2
```
