# PostgreSQL

Argo CD 的 Git 源路径为 `infrastructure/kubernetes/apps/postgresql`，目标命名空间为 `postgresql`。Kustomize 使用 Helm chart 安装 CloudNativePG Operator 和 CRD，下一同步阶段创建数据库集群。需要三个可调度的 worker，每台至少有 8 GiB 可用的 TopoLVM 空间。

## 自动部署

将此目录推送到 Argo CD 可读取的仓库。如果尚未注册 Application，在仓库内执行：

```bash
argocd app create postgresql \
  --repo "$(git remote get-url origin)" \
  --path infrastructure/kubernetes/apps/postgresql \
  --dest-server https://kubernetes.default.svc \
  --dest-namespace postgresql \
  --sync-policy automated
```

## 验证

```bash
kubectl -n postgresql wait --for=condition=Ready --timeout=10m cluster.postgresql.cnpg.io/postgresql
kubectl -n postgresql get pods -l cnpg.io/cluster=postgresql -o wide
kubectl -n postgresql get svc postgresql-rw postgresql-ro
```

## 应用连接

数据库名和用户名均为 `v31`。读写连接使用 `postgresql-rw.postgresql.svc:5432`；主库切换后，应用通过同一地址重新连接。只读查询可使用 `postgresql-ro.postgresql.svc:5432`。

Operator 在初始化时生成密码，保存在 `postgresql` 命名空间的 `postgresql-app` Secret 中。以下命令在本机打开应用数据库的 `psql` 会话。

```bash
kubectl -n postgresql port-forward svc/postgresql-rw 15432:5432
```

在另一个终端执行：

```bash
PGPASSWORD="$(kubectl -n postgresql get secret postgresql-app -o jsonpath='{.data.password}' | base64 -d)" \
  psql 'host=localhost port=15432 dbname=v31 user=v31 sslmode=require'
```
