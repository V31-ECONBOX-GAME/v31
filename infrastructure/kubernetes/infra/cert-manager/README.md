# 部署 cert-manager

## 已部署的 `v31-prod`

执行以下命令检查。三个签发器均为 `Ready=True`、根证书分发为 `Synced=True` 时，首次部署已经完成。

```bash
kubectl --context v31-prod get clusterissuer app-ca data-ca infra-ca
kubectl --context v31-prod get bundle root-ca
```

## 首次部署到空集群

1. 确认当前 Kubernetes context 是要部署的空集群。

   ```bash
   kubectl config current-context
   kubectl get nodes
   ```

2. 复制并执行下面整个命令块。第 2 步会用一套新的 CA 替换项目目录中的证书和私钥。

   ```bash
   bash <<'BASH'
   set -euo pipefail
   cd /Users/wangxiang/IdeaProjects/v31/infrastructure/kubernetes/infra/cert-manager
   context=$(kubectl config current-context)
   certs=ca-config/certificates

   # 1. 检查目标集群还没有导入 CA
   root_source=$(kubectl --context "$context" -n trust-manager get configmap root-ca-source \
     --ignore-not-found -o name)
   signing_secrets=$(kubectl --context "$context" -n cert-manager get secret \
     infra-ca-signing app-ca-signing data-ca-signing --ignore-not-found -o name)
   if [[ -n "$root_source$signing_secrets" ]]; then
     printf '%s\n' '目标集群已有 CA 材料，停止首次部署。' >&2
     exit 1
   fi

   # 2. 生成新的根 CA 和三个中间 CA
   "$certs/generate-ca.sh"

   # 3. 安装 cert-manager 和 trust-manager
   helmfile --kube-context "$context" -f helmfile.yaml \
     -l name=trust-manager apply --include-needs --timeout 1200

   # 4. 导入三个中间 CA 的证书链和私钥
   for issuer in infra-ca app-ca data-ca; do
     prefix="$certs/intermediates/$issuer/$issuer"
     kubectl --context "$context" -n cert-manager create secret tls "$issuer-signing" \
       --cert=<(cat "$prefix.crt" "$certs/root/root-ca.crt") --key="$prefix.key"
   done

   # 5. 导入根 CA 的公开证书
   kubectl --context "$context" -n trust-manager create configmap root-ca-source \
     --from-file="ca.crt=$certs/root/root-ca.crt"

   # 6. 部署签发器和根证书分发规则
   helmfile --kube-context "$context" -f helmfile.yaml -l name=ca-config apply

   # 7. 等待部署就绪
   kubectl --context "$context" wait --for=condition=Ready --timeout=120s \
     clusterissuer/infra-ca clusterissuer/app-ca clusterissuer/data-ca
   kubectl --context "$context" wait --for=condition=Synced --timeout=120s bundle/root-ca
   BASH
   ```
