# Restate

Argo CD 从 `infrastructure/kubernetes/apps/restate` 部署 Restate。Kustomize 使用官方 Helm chart 安装 Restate Operator 3.4.1 和 CRD，随后 Operator 在 `restate` 命名空间创建并初始化 Restate Server 1.8.2 集群。[官方 Kubernetes 部署说明](https://docs.restate.dev/server/deploy/kubernetes)

需要三台可调度的 worker，每台至少预留 500m CPU、2 GiB 内存和 16 GiB TopoLVM 空间。三个 Restate Pod 分布在不同节点，元数据使用 Raft，日志和分区均配置两个副本。健康集群失去一台 worker 时，剩余两台可以继续处理请求。当前使用本地持久卷，尚未配置对象存储快照。生产环境应先配置快照，以便回收旧日志、扩容和恢复数据。[集群复制](https://docs.restate.dev/server/clusters) · [快照配置](https://docs.restate.dev/server/snapshots)

## Argo CD 部署

将此目录推送到 Argo CD 已连接的仓库。首次注册应用时，在仓库根目录执行以下命令。

```bash
argocd app create restate \
  --repo "$(git remote get-url origin)" \
  --path infrastructure/kubernetes/apps/restate \
  --dest-server https://kubernetes.default.svc \
  --dest-namespace restate-operator \
  --sync-policy automated
```

同步后检查三个 Pod 是否分别落在不同 worker，所有分区是否都有 leader 和 follower。

```bash
kubectl -n restate-operator rollout status deployment/restate-operator --timeout=5m
kubectl wait --for=condition=Ready restatecluster/restate --timeout=10m
kubectl -n restate get pods,pvc -o wide
kubectl -n restate exec restate-0 -- restatectl status
```

## 业务调用与管理

`istio-apps` 中的应用通过 `http://restate.restate.svc:8080` 调用已注册的服务。手动注册集群内的 SDK 服务时，给该服务的 **Pod 模板** 加上 `allow.restate.dev/restate: "true"` 标签，使 Restate 可以回调它。使用 Operator 的 `RestateDeployment` 部署业务服务时，Operator 会加上该标签。

管理 API 和 Web UI 通过本地端口转发访问。执行后打开 `http://localhost:9070`。

```bash
kubectl -n restate port-forward svc/restate 9070:9070
```
