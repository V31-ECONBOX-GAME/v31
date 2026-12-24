## 1. 删除

```bash
cd /Users/wangxiang/IdeaProjects/v31/infrastructure/kubernetes/infra/external-secrets

# 卸载 External Secrets，保留 CRD
helmfile --kube-context v31-prod destroy --deleteWait
```

## 2. 安装

```bash
cd /Users/wangxiang/IdeaProjects/v31/infrastructure/kubernetes/infra/external-secrets

# 确认 webhook 证书的签发器已就绪
kubectl --context v31-prod wait --for=condition=Ready --timeout=120s clusterissuer/infra-ca

helmfile --kube-context v31-prod sync
kubectl --context v31-prod -n external-secrets get pods
```
