# Harbor

## 启动已有实例

Docker VM 已启动时，在 Mac 上执行以下命令。VM 停止时先执行 `limactl start docker`。

```bash
limactl shell docker -- sudo docker compose -p harbor -f /data/harbor/run/docker-compose.yml start
```

打开 [Harbor 控制台](https://10.10.0.60)。此命令使用 VM 上已生成的 Compose 配置。已有实例如需切换到外部数据库，应先迁移原 `registry` 库，再重新生成 Compose 配置。仅修改仓库文件不会迁移数据。

## 首次安装

在尚未安装 Harbor 的 Docker VM 上，确认 `/data` 已挂载，并按 `harbor.yml` 中的路径放好服务端 TLS 证书和私钥。证书需要覆盖 `10.10.0.60`，使用其他地址时同步修改 `hostname`。[Harbor HTTPS 配置](https://goharbor.io/docs/main/install-config/configure-https/)

从 Mac 的本目录启动 [PostgreSQL](../postgresql/compose.yaml) 和 [Valkey](../valkey/compose.yaml)。Harbor 通过 Docker VM 的 `10.10.0.60:5432` 和 `10.10.0.60:6379` 连接两个独立的 Compose 项目。

```bash
docker --context lima-docker compose -f ../postgresql/compose.yaml up -d
docker --context lima-docker compose -f ../valkey/compose.yaml up -d
docker --context lima-docker compose -f ../postgresql/compose.yaml exec -T postgresql pg_isready -h 127.0.0.1 -U postgres
```

PostgreSQL 首次初始化空数据卷时会自动创建 `registry` 库，Harbor 启动时会创建表。复用已初始化的数据卷时，需确认其中已有 `registry` 库。[Harbor 外部数据库配置](https://goharbor.io/docs/main/install-config/configure-yml-file/)

看到 `accepting connections` 后，从 Mac 执行 `limactl shell docker`，然后在 VM 内安装 Harbor。

```bash
curl -fLO https://github.com/goharbor/harbor/releases/download/v2.16.0/harbor-online-installer-v2.16.0-arm64.tgz
sudo install -d -m 0700 /data/harbor/run
sudo tar -xzf harbor-online-installer-v2.16.0-arm64.tgz -C /data/harbor/run --strip-components=1
sudo install -m 0600 /Users/wangxiang/IdeaProjects/v31/infrastructure/docker/kube/harbor/harbor.yml /data/harbor/run/harbor.yml
sudo sh -c 'cd /data/harbor/run && COMPOSE_PROJECT_NAME=harbor ./install.sh'
```

官方安装器会生成 `/data/harbor/run/docker-compose.yml` 并启动 Harbor。首次登录使用 `admin` 和 `harbor.yml` 中的 `harbor_admin_password`。[官方安装说明](https://goharbor.io/docs/main/install-config/run-installer-script/)
