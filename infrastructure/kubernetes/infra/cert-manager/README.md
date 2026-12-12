# 部署 cert-manager

## 检查已部署的 v31-prod

```bash
kubectl --context v31-prod get clusterissuer app-ca data-ca infra-ca
kubectl --context v31-prod get bundle root-ca
```

三个签发器均为 `Ready=True`、根证书分发为 `Synced=True` 时，部署已完成。

## 首次部署到空集群

在同一个终端依次执行下面的步骤。每一步成功后再继续。

### 1. 进入部署目录并确认集群

```bash
cd /Users/wangxiang/IdeaProjects/v31/infrastructure/kubernetes/infra/cert-manager
context=$(kubectl config current-context)
certs=ca-config/certificates
printf '%s\n' "$context"
kubectl --context "$context" get nodes
```

### 2. 检查目标集群是否已有 CA

```bash
kubectl --context "$context" -n trust-manager get configmap root-ca-source \
  --ignore-not-found -o name
```

```bash
kubectl --context "$context" -n cert-manager get secret \
  infra-ca-signing app-ca-signing data-ca-signing --ignore-not-found -o name
```

两条命令均成功且没有输出时才继续。看到 ConfigMap 或 Secret 名称就停止首次部署。

### 3. 生成根 CA 和中间 CA

这一步会替换项目目录中的 CA 证书和私钥。

```bash
"$certs/generate-ca.sh"
```

### 4. 安装 cert-manager 和 trust-manager

```bash
helmfile --kube-context "$context" -f helmfile.yaml \
  -l name=trust-manager apply --include-needs --timeout 1200
```

### 5. 导入三个中间 CA

**导入 `infra-ca`**

```bash
kubectl --context "$context" -n cert-manager create secret tls infra-ca-signing \
  --cert=<(cat "$certs/intermediates/infra-ca/infra-ca.crt" "$certs/root/root-ca.crt") \
  --key="$certs/intermediates/infra-ca/infra-ca.key"
```

**导入 `app-ca`**

```bash
kubectl --context "$context" -n cert-manager create secret tls app-ca-signing \
  --cert=<(cat "$certs/intermediates/app-ca/app-ca.crt" "$certs/root/root-ca.crt") \
  --key="$certs/intermediates/app-ca/app-ca.key"
```

**导入 `data-ca`**

```bash
kubectl --context "$context" -n cert-manager create secret tls data-ca-signing \
  --cert=<(cat "$certs/intermediates/data-ca/data-ca.crt" "$certs/root/root-ca.crt") \
  --key="$certs/intermediates/data-ca/data-ca.key"
```

### 6. 导入根 CA 的公开证书

```bash
kubectl --context "$context" -n trust-manager create configmap root-ca-source \
  --from-file="ca.crt=$certs/root/root-ca.crt"
```

### 7. 部署签发器和根证书分发规则

```bash
helmfile --kube-context "$context" -f helmfile.yaml -l name=ca-config apply
```

### 8. 等待部署就绪

```bash
kubectl --context "$context" wait --for=condition=Ready --timeout=120s \
  clusterissuer/infra-ca clusterissuer/app-ca clusterissuer/data-ca
```

```bash
kubectl --context "$context" wait --for=condition=Synced --timeout=120s bundle/root-ca
```
