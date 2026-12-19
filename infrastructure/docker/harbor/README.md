# Harbor

## 启动已有实例

Docker VM 已启动时，在 Mac 上执行以下命令。VM 停止时先执行 `limactl start docker`。

```bash
limactl shell docker -- sudo docker compose -p harbor -f /data/harbor/run/docker-compose.yml start
```

打开 [Harbor 控制台](https://10.10.0.60)。此命令使用 VM 上已生成的 Compose 配置。已有实例如需切换到外部数据库，应先迁移原 `registry` 库，再重新生成 Compose 配置。仅修改仓库文件不会迁移数据。

## 首次安装

在尚未安装 Harbor 的 Docker VM 上，先确认 `/data` 已挂载。

### 准备 HTTPS 证书

现有 Harbor 使用私有 CA `V31 Harbor Root CA` 签发的 ECDSA P-256 证书。CA 证书位于 `/data/harbor/ca/ca.crt`，服务端证书和私钥分别位于 `/data/harbor/tls/server.crt` 和 `/data/harbor/tls/server.key`。`harbor.yml` 的 `https.certificate` 和 `https.private_key` 指向这两个文件，安装器通过 `prepare` 把它们配置给 Nginx。重装时可以复用已有证书和私钥。[Harbor HTTPS 配置](https://goharbor.io/docs/main/install-config/configure-https/)

在全新 VM 上，从 Mac 执行下面的命令，用 OpenSSL 创建 P-256 CA，并为 `10.10.0.60` 签发带 IP SAN 的 P-256 服务端证书。已有文件时命令会退出。使用其他地址时，同时修改 `harbor_ip` 和 `harbor.yml` 中的 `hostname`。

```bash
limactl shell docker -- sudo sh -s <<'SH'
set -eu
umask 077

harbor_dir=/data/harbor
harbor_ip=10.10.0.60
for file in ca/ca.key ca/ca.crt ca/ca.srl tls/server.key tls/server.crt; do
  if [ -e "$harbor_dir/$file" ]; then
    printf '已有文件：%s\n' "$harbor_dir/$file" >&2
    exit 1
  fi
done

install -d -m 0700 "$harbor_dir/ca" "$harbor_dir/tls"
cd "$harbor_dir"

openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:prime256v1 -out ca/ca.key
openssl req -new -x509 -sha256 -days 3650 -key ca/ca.key -out ca/ca.crt \
  -subj '/CN=V31 Harbor Root CA' \
  -addext 'basicConstraints=critical,CA:TRUE,pathlen:0' \
  -addext 'keyUsage=critical,keyCertSign,cRLSign'

openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:prime256v1 -out tls/server.key
openssl req -new -key tls/server.key -subj "/CN=$harbor_ip" |
  openssl x509 -req -sha256 -days 365 -CA ca/ca.crt -CAkey ca/ca.key \
    -CAcreateserial -out tls/server.crt -extfile /dev/fd/3 3<<EOF
basicConstraints=critical,CA:FALSE
keyUsage=critical,digitalSignature
extendedKeyUsage=serverAuth
subjectAltName=IP:$harbor_ip
EOF

openssl verify -CAfile ca/ca.crt -purpose sslserver -verify_ip "$harbor_ip" tls/server.crt
SH
```

访问 Harbor 的客户端需要信任 `ca.crt`。CA 私钥 `ca.key` 留在签发端，用于后续续签。

### 安装 Harbor

从 Mac 的本目录启动 [PostgreSQL](../kube/postgresql/compose.yaml) 和 [Valkey](../kube/valkey/compose.yaml)。Harbor 通过 Docker VM 的 `10.10.0.60:5432` 和 `10.10.0.60:6379` 连接两个独立的 Compose 项目。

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
