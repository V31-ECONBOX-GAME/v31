# Valkey Sentinel

部署需要三台可调度的 worker 和 `topolvm-provisioner` 存储类。每台 worker 运行一个数据 Pod 和一个 Sentinel。三个数据 Pod 组成一主两备，各有一个 4 GiB PVC。主库所在的 worker 离线后，其余两个 Sentinel 可选出新主库。主库至少有一台健康备库时才接受写入。Valkey 使用异步复制，切换时仍可能丢失尚未复制的写入。[Valkey Sentinel 文档](https://valkey.io/topics/sentinel/)

## 首次安装

在本目录创建命名空间，为数据节点和 Sentinel 分别生成密码，然后部署。

```bash
kubectl create namespace valkey --dry-run=client -o yaml | kubectl apply -f -
for secret in valkey-credentials valkey-sentinel-credentials; do
  openssl rand -hex 32 | sed 's/^/password=/' | \
    kubectl -n valkey create secret generic "$secret" --from-env-file=/dev/stdin
done
helmfile apply
kubectl -n valkey get pods -o wide
```

## 客户端连接

应用使用 Sentinel 模式，主库组名为 `valkey`。通过 Sentinel 发现当前主库后连接其 6379 端口，断线重连时重新发现。原来的 `valkey.valkey.svc:6379` 在这个拓扑下会把连接分配给任一数据节点，写请求可能落到只读备库。

| 用途 | 地址 | 用户名 | 密码来源 |
| --- | --- | --- | --- |
| Sentinel 发现主库 | `valkey-sentinel.valkey.svc:26379` | `sentinel` | `valkey-sentinel-credentials` 的 `password` |
| 读写主库 | Sentinel 返回的地址 | `default` | `valkey-credentials` 的 `password` |

## 验证故障切换

在测试集群执行以下命令，查看 Sentinel 是否达到仲裁数、当前主库地址及其复制状态。正常情况下会看到 `OK`、`role:master` 和 `connected_slaves:2`。

```bash
kubectl -n valkey exec svc/valkey-sentinel -c sentinel -- sh -ec '
  export VALKEYCLI_AUTH="$(cat /sentinel-auth/password)"
  valkey-cli --user sentinel -p 26379 SENTINEL ckquorum valkey
  set -- $(valkey-cli --user sentinel -p 26379 --raw SENTINEL get-master-addr-by-name valkey)
  printf "当前主库 %s:%s\n" "$1" "$2"
  VALKEYCLI_AUTH="$(cat /valkey-users-secret/password)" \
    valkey-cli -h "$1" -p "$2" INFO replication
'
kubectl -n valkey get pods -o wide
```

根据返回的主库 Pod 名和 `NODE` 列确定其 worker。在 Lima 测试环境用 `limactl stop <worker>` 停止该虚拟机。待剩余 Sentinel 选主后，重新执行查询，应看到另一台 worker 上的 Pod 成为主库。用 `limactl start <worker>` 恢复原节点，等待新主库的 `connected_slaves` 回到 2。

## 升级

已运行 Sentinel 的实例执行 `helmfile apply` 即可，沿用原 Secret 和 PVC。

如果集群中已部署上一版单实例，先安排停写和备份。单实例使用 PVC `valkey`，新 StatefulSet 为每个 Pod 创建独立 PVC，直接升级会启动空库。迁移时保留 `valkey-credentials`，创建独立的 `valkey-sentinel-credentials`，在切换应用前完成数据恢复并验证两台备库已同步。
