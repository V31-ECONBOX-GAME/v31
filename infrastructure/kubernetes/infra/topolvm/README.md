## 1. 删除

```bash
cd /Users/wangxiang/IdeaProjects/v31/infrastructure/kubernetes/infra/topolvm

# 卸载前确认已迁移仍需使用的卷
helmfile --kube-context v31-prod destroy --deleteWait
```

## 2. 安装

```bash
cd /Users/wangxiang/IdeaProjects/v31/infrastructure/kubernetes/infra/topolvm

# 各 worker 需有 topolvm 卷组，Lima 在初始化 worker 时创建
helmfile --kube-context v31-prod sync

# 查看 Pod 和默认存储类
kubectl --context v31-prod -n topolvm-system get pods -o wide
kubectl --context v31-prod get storageclass topolvm-provisioner
```
