## 1. 删除

```bash
cd /Users/wangxiang/IdeaProjects/v31/infrastructure/kubernetes/infra/cert-manager

helmfile --kube-context v31-prod destroy --deleteWait
kubectl --context v31-prod -n cert-manager delete secret infra-ca-signing app-ca-signing data-ca-signing --ignore-not-found
kubectl --context v31-prod -n trust-manager delete configmap root-ca-source --ignore-not-found
```

## 2. 安装

```bash
# 生成根 CA 和三个中间 CA
certs=ca-config/certificates
bash "$certs/generate-ca.sh"

# 安装 cert-manager 和 trust-manager
helmfile --kube-context v31-prod -l name=trust-manager sync --include-needs --timeout 1200

# 导入三个签发密钥和根证书
for ca in infra-ca app-ca data-ca; do
  kubectl --context v31-prod -n cert-manager create secret tls "$ca-signing" \
    --cert=<(cat "$certs/intermediates/$ca/$ca.crt" "$certs/root/root-ca.crt") \
    --key="$certs/intermediates/$ca/$ca.key" || break
done
kubectl --context v31-prod -n trust-manager create configmap root-ca-source --from-file="ca.crt=$certs/root/root-ca.crt"

# 安装签发器和根证书分发规则，等待就绪
helmfile --kube-context v31-prod -l name=ca-config sync
kubectl --context v31-prod wait --for=condition=Ready --timeout=120s clusterissuer/infra-ca clusterissuer/app-ca clusterissuer/data-ca
kubectl --context v31-prod wait --for=condition=Synced --timeout=120s bundle/root-ca
```
