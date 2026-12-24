## 1. 删除

```bash
cd /Users/wangxiang/IdeaProjects/v31/infrastructure/kubernetes/infra/cert-manager

helmfile --kube-context v31-prod destroy --deleteWait
```

## 2. 安装

```bash
# 使用现有 CA 文件安装。缺少文件时先执行 ca-config/certificates/generate-ca.sh
helmfile --kube-context v31-prod sync --timeout 1200
```

## 3. 更新证书

```bash
helmfile --kube-context v31-prod -l name=ca-config sync --take-ownership --sync-args='--server-side=false'

# 触发所有命名空间中全部 Certificate 的续签（包括其他签发器管理的证书）
cmctl renew --context v31-prod --all --all-namespaces
`````
``