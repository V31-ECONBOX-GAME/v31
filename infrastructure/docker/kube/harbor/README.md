# Harbor

在本目录使用仓库的 `lima-docker` Docker context 部署。虚拟机已停止时先执行 `limactl start docker`。

```bash
docker compose up -d
docker compose ps -a
```

首次启动时，Compose 运行 Harbor v2.16.0 的官方 `prepare` 镜像生成配置、密码和 HTTPS 证书，再启动 Harbor 各服务。`prepare` 完成后状态为 `Exited (0)`。

打开 [Harbor 控制台](https://10.10.0.60)，使用 `admin` 和以下命令显示的初始密码登录。

```bash
docker compose exec core sed -n 's/^HARBOR_ADMIN_PASSWORD=//p' /run/harbor.env
```

首次访问需信任自签名证书。可以从代理容器导出公钥证书，验证 HTTPS 和各组件的健康状态。

```bash
docker compose cp proxy:/etc/cert/server.crt /tmp/harbor.crt
curl --fail --cacert /tmp/harbor.crt https://10.10.0.60/api/v2.0/health
```

执行 `docker compose down` 停止并移除容器。`data`、`config`、`logs` 三个命名卷分别保存业务数据和密钥、服务配置、运行日志。再次执行 `docker compose up -d` 会复用这些卷。
