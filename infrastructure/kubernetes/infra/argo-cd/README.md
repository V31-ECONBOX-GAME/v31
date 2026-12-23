## 1. 删除

```bash
cd /Users/wangxiang/IdeaProjects/v31/infrastructure/kubernetes/infra/argo-cd

helmfile --kube-context v31-prod destroy --deleteWait
kubectl --context v31-prod -n argocd delete secret argocd-valkey argocd-server-tls argocd-repo-server-serving-tls --ignore-not-found
```

## 2. 安装 / 更新

```bash
cd /Users/wangxiang/IdeaProjects/v31/infrastructure/kubernetes/infra/argo-cd

# 先部署启用 TLS 的 Valkey，本机需安装 jq
kubectl --context v31-prod wait --for=condition=Ready --timeout=120s clusterissuer/infra-ca
helmfile --kube-context v31-prod sync

# 等待两张 ECDSA P-256 证书就绪，确认入口 IP 为 10.200.0.2
kubectl --context v31-prod -n argocd wait --for=condition=Ready --timeout=120s \
  certificate/argocd-server certificate/argocd-repo-server
kubectl --context v31-prod -n argocd get svc argocd-server
```

## 3. 从 macOS 访问

```bash
# 在本目录验证 HTTPS
curl --fail --cacert ../cert-manager/ca-config/certificates/root/root-ca.crt https://10.200.0.2/healthz

# 本机信任上述根证书后，用 admin 和初始密码登录
kubectl --context v31-prod -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d
echo
open https://10.200.0.2
```

## 4. 运维

```bash
# 应用同步期间查看各容器资源用量
kubectl --context v31-prod -n argocd top pod --containers
```

```bash
# Repo Server 证书续期后，重启以加载新证书
kubectl --context v31-prod -n argocd rollout restart deployment/argocd-repo-server
kubectl --context v31-prod -n argocd rollout status deployment/argocd-repo-server
```

```bash
# Valkey 密码轮换后，同步凭据并重启使用缓存的组件
./sync-valkey-secret.sh v31-prod
kubectl --context v31-prod -n argocd rollout restart \
  deployment/argocd-server deployment/argocd-repo-server statefulset/argocd-application-controller
```
