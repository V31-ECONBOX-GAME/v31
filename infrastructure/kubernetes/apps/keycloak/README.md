# Keycloak

Argo CD 从 `infrastructure/kubernetes/apps/keycloak` 渲染 codecentric 的 `keycloakx` Helm chart 7.4.1，运行官方 Keycloak 26.8.3 镜像。两个副本分布在不同节点，通过 JDBC_PING 发现彼此。CloudNativePG 在已有的 `postgresql` 集群中创建专用数据库和登录角色，名称均为 `keycloak`。连接地址为 `postgresql-rw.postgresql.svc:5432`，客户端使用集群 CA 校验数据库证书。[Chart](https://github.com/codecentric/helm-charts/tree/master/charts/keycloakx) · [CloudNativePG 角色管理](https://cloudnative-pg.io/docs/1.31/declarative_role_management/)

## 首次部署

1. 先同步仓库中的 PostgreSQL 和 Istio，确认 cert-manager 的 `app-ca` 已就绪。将 `keycloak.v31bank.internal` 解析到 `istio-ingress/istio-ingressgateway` 的 LoadBalancer IP，并让访问端信任签发链的根 CA。使用其他域名时，同时修改 `gateway.yaml` 和 `values.yaml`。
2. 将配置推送到 Argo CD 可读的仓库。如果尚未注册 Application，从仓库根目录执行以下命令。

   ```bash
   argocd app create keycloak \
     --repo "$(git remote get-url origin)" \
     --path infrastructure/kubernetes/apps/keycloak \
     --dest-server https://kubernetes.default.svc \
     --dest-namespace keycloak \
     --sync-policy automated
   ```

3. 首次同步开始后，从仓库根目录执行以下命令。脚本等待 CloudNativePG 生成数据库密码，将密码和数据库 CA 公钥复制到 `keycloak/keycloak-db`，并首次创建随机的管理员密码。已有的管理员密码会保留。

   ```bash
   infrastructure/kubernetes/apps/keycloak/sync-secrets.sh v31-prod
   kubectl --context v31-prod -n keycloak rollout status statefulset/keycloak --timeout=10m
   ```

## 登录与验证

通过 `https://keycloak.v31bank.internal/admin/` 登录，初始用户名为 `bootstrap-admin`。以下命令读取初始密码。首次登录后，创建并验证常驻管理员账号，再在 Keycloak 中删除临时账号。

```bash
kubectl --context v31-prod -n keycloak get secret keycloak-bootstrap \
  -o jsonpath='{.data.password}' | base64 -d
```

从仓库根目录验证登录入口和 OIDC issuer。

```bash
curl --fail --silent --show-error \
  --cacert infrastructure/kubernetes/infra/cert-manager/ca-config/certificates/root/root-ca.crt \
  https://keycloak.v31bank.internal/realms/master/.well-known/openid-configuration \
  | jq -er '.issuer | select(. == "https://keycloak.v31bank.internal/realms/master")'
```

数据库密码或数据库 CA 变更后，重新执行 `sync-secrets.sh`，再执行 `kubectl --context v31-prod -n keycloak rollout restart statefulset/keycloak`，让两个副本依次读取新凭据。
