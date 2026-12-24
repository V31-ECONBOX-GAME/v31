## 1. 删除

```bash
cd /Users/wangxiang/IdeaProjects/v31/infrastructure/kubernetes/infra/reloader
helmfile --kube-context v31-prod destroy --deleteWait
```

## 2. 安装

```bash
cd /Users/wangxiang/IdeaProjects/v31/infrastructure/kubernetes/infra/reloader
helmfile --kube-context v31-prod sync

# 检查 Reloader 状态
kubectl --context v31-prod -n reloader get pods
```
