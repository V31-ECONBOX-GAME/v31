# SeaweedFS

Argo CD Application 的 Git 源路径为 `infrastructure/kubernetes/apps/seaweedfs`，目标命名空间为 `seaweedfs`。选择 Kustomize 并开启自动同步。仓库的 Argo CD 配置已设置 `kustomize.buildOptions: --enable-helm`，现有安装需先在 `infrastructure/kubernetes/infra/argo-cd` 执行 `helmfile apply` 使设置生效。

## 首次同步

三个 worker 的 S3 盘使用 XFS，标签分别为 `lima-w1-s3`、`lima-w2-s3`、`lima-w3-s3`。kubelet 按标签为 volume Pod 挂盘。master 和 filer 需要 TopoLVM。在本目录执行以下命令，生成 S3 凭据并直接写入集群。已有 `seaweedfs-s3` Secret 时沿用原凭据。

```bash
kubectl apply -f namespace.yaml
python3 -c '
import json, secrets
credential = {"accessKey": secrets.token_hex(10), "secretKey": secrets.token_hex(20)}
print(json.dumps({"identities": [{"name": "admin", "credentials": [credential], "actions": ["Admin", "Read", "Write", "List", "Tagging"]}]}))
' | kubectl -n seaweedfs create secret generic seaweedfs-s3 --from-file=seaweedfs_s3_config=/dev/stdin
```

如果 Argo CD 尚未跟踪此目录，登录 Argo CD 后用以下命令注册应用。仓库地址应与 Argo CD 已配置的仓库凭据匹配。

```bash
argocd app create seaweedfs \
  --repo "$(git remote get-url origin)" \
  --path infrastructure/kubernetes/apps/seaweedfs \
  --dest-server https://kubernetes.default.svc \
  --dest-namespace seaweedfs \
  --sync-policy automated
```

## 同步后验证

```bash
kubectl -n seaweedfs get pods,pvc -o wide
kubectl -n seaweedfs port-forward svc/seaweedfs-s3 8333:8333
```

集群内 S3 地址为 `http://seaweedfs-s3.seaweedfs.svc:8333`。端口转发后可用 S3 客户端访问 `http://localhost:8333`，使用上述 Secret 中的 `accessKey` 和 `secretKey`。

三个 volume server 各使用一台 worker 的本地盘，对象数据保留两份。三个 master 和一个 filer 的元数据保存在各自的 TopoLVM PVC 上。filer 为单实例，其所在节点离线时 S3 入口也会暂时不可用。
