## 1. 删除

```bash
cd /Users/wangxiang/IdeaProjects/v31/infrastructure/kubernetes/infra/metrics-server

helmfile --kube-context v31-prod -l name=metrics-server destroy --deleteWait
kubectl --context v31-prod -n kube-system delete secret metrics-server --ignore-not-found
```

## 2. 安装 / 更新

```bash
cd /Users/wangxiang/IdeaProjects/v31/infrastructure/kubernetes/infra/metrics-server

# 确认签发器就绪
kubectl --context v31-prod wait --for=condition=Ready --timeout=120s clusterissuer/infra-ca

# 安装或更新 metrics-server，由 cert-manager 签发并自动续期 ECDSA P-256 服务端证书
helmfile --kube-context v31-prod -l name=metrics-server sync --timeout 300

# 确认证书和 Metrics API 就绪
kubectl --context v31-prod -n kube-system wait --for=condition=Ready --timeout=120s certificate/metrics-server
kubectl --context v31-prod wait --for=condition=Available --timeout=120s apiservice/v1beta1.metrics.k8s.io
kubectl --context v31-prod top nodes
```
