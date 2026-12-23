## 1. 删除

```bash
cd /Users/wangxiang/IdeaProjects/v31/infrastructure/kubernetes/infra/valkey

helmfile --kube-context v31-prod -l name=valkey destroy --deleteWait

# 删除 TLS 证书和密码
kubectl --context v31-prod -n valkey delete certificate valkey-tls --ignore-not-found
kubectl --context v31-prod -n valkey delete secret valkey-tls --ignore-not-found
kubectl --context v31-prod -n valkey delete secret valkey-credentials valkey-sentinel-credentials --ignore-not-found

# 停止向 valkey 分发根证书
kubectl --context v31-prod label namespace valkey v31bank.org/trust-root-ca-
kubectl --context v31-prod -n valkey delete configmap root-ca --ignore-not-found

# 删除三个数据卷，数据将丢失
kubectl --context v31-prod -n valkey delete pvc valkey-data-valkey-0 valkey-data-valkey-1 valkey-data-valkey-2 --ignore-not-found

# 删除命名空间会一并删除其中的所有资源，包括未单独删除的 PVC
kubectl --context v31-prod delete namespace valkey --ignore-not-found
```

## 2. 安装

```bash
cd /Users/wangxiang/IdeaProjects/v31/infrastructure/kubernetes/infra/valkey

# 先按 cert-manager 和 topolvm 的 README 完成安装，准备至少 3 个可调度节点

# 仅首次安装时创建命名空间，分别生成 Valkey 和 Sentinel 的密码
kubectl --context v31-prod create namespace valkey
for secret in valkey-credentials valkey-sentinel-credentials; do
  openssl rand -hex 32 | sed 's/^/password=/' | \
    kubectl --context v31-prod -n valkey create secret generic "$secret" --from-env-file=/dev/stdin || break
done

# Helmfile 自动申请 TLS 证书，安装 Valkey 和 Sentinel
helmfile --kube-context v31-prod sync
kubectl --context v31-prod -n valkey get pods -o wide
```

## 3.Kubectl 临时端口转发连接
```bash
# 输出密码
kubectl --context v31-prod -n valkey \
  get secret valkey-credentials \
  -o jsonpath='{.data.password}' | base64 -d; echo
kubectl --context v31-prod -n valkey \
  get secret valkey-sentinel-credentials \
  -o jsonpath='{.data.password}' | base64 -d; echo
```
### 读
```bash
# svc/valkey-read服务端口转发
kubectl --context v31-prod -n valkey \
  port-forward svc/valkey-read 6379:6379

# 连接信息
# 主机: localhost
# 端口: 6379
# tls证书: ../cert-manager/ca-config/certificates/root/root-ca.crt
# 用户名: default
# 密码: <从上面的命令中获取>
```
### 写
```bash
# 通过 Sentinel 查询当前 Master
kubectl --context v31-prod -n valkey exec valkey-sentinel-0 -- \
  env REDISCLI_AUTH='<从上面的命令中获取>' \
  valkey-cli --tls --cacert /tls/ca.crt \
  --user sentinel -p 26379 --raw \
  SENTINEL get-master-addr-by-name valkey

# valkey pod端口转发(根据上面查到的修改)
kubectl --context v31-prod -n valkey \
  port-forward pod/valkey-0 6379:6379

# 连接信息
# 主机: localhost
# 端口: 6379
# tls证书: ../cert-manager/ca-config/certificates/root/root-ca.crt
# 用户名: default
# 密码: <从上面的命令中获取>
```