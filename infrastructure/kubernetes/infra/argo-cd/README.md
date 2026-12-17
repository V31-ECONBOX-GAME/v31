# Argo CD

## 部署

在本目录执行以下命令。首次安装和配置升级时，Helmfile 调用 `kubectl` 和 `jq`，将 `valkey` 命名空间的两组凭据同步到 `argocd/argocd-valkey`。

```bash
helmfile apply
kubectl -n argocd get pods
```

Argo CD 通过 `valkey-sentinel.valkey.svc:26379` 发现组 `valkey` 的当前主库，使用逻辑库 1 存储缓存。数据连接使用 `default` 账户，主库发现使用 `sentinel` 账户。

## 访问

```bash
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d
echo
kubectl -n argocd port-forward svc/argocd-server 8080:443
```

打开 <https://localhost:8080>，以 `admin` 登录。

## Valkey 凭据轮换

Valkey 端完成轮换后，在本目录同步新凭据并重启使用缓存的组件，使它们重新读取 Secret。

```bash
./sync-valkey-secret.sh
kubectl -n argocd rollout restart deployment/argocd-server deployment/argocd-repo-server statefulset/argocd-application-controller
```
