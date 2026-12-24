## 1. 卸载

```bash
cd /Users/wangxiang/IdeaProjects/v31/infrastructure/docker/harbor

limactl shell docker -- sudo docker compose -p harbor -f /data/harbor/run/docker-compose.yml down
```

## 2. 安装

```bash
cd /Users/wangxiang/IdeaProjects/v31/infrastructure/docker/harbor

# 生成根 CA 和 Harbor 服务端证书（复用已有证书时跳过此行）
bash certificates/generate-ca.sh

# 将证书、私钥和 harbor.yml 复制到 Docker VM
limactl shell docker -- sudo bash -se -- "$PWD" <<'SH'
cd "$1"
mountpoint -q /data
install -d -m 0700 /data/harbor/{ca,tls,run}
install -m 0644 certificates/root/root-ca.crt /data/harbor/ca/ca.crt
install -m 0644 certificates/proxy/proxy-ca.crt /data/harbor/tls/server.crt
install -m 0600 certificates/proxy/proxy-ca.key /data/harbor/tls/server.key
install -m 0600 harbor.yml /data/harbor/run/harbor.yml

# 下载 Harbor 安装包并生成配置
cd /data/harbor/run
curl -fLO https://github.com/goharbor/harbor/releases/download/v2.16.0/harbor-online-installer-v2.16.0-arm64.tgz
tar -xzf harbor-online-installer-v2.16.0-arm64.tgz --strip-components=1
./prepare
SH

# PostgreSQL 和 Valkey 就绪后，启动 Harbor
limactl shell docker -- sudo docker compose -p harbor -f /data/harbor/run/docker-compose.yml up -d --wait
curl -fsS --cacert certificates/root/root-ca.crt https://10.10.0.60:18001/api/v2.0/ping
```

## 3. 更新证书

```bash
cd /Users/wangxiang/IdeaProjects/v31/infrastructure/docker/harbor

# 使用已准备好的新证书。更换根 CA 时，先让 Harbor 客户端信任新根 CA
limactl shell docker -- sudo bash -se -- "$PWD" <<'SH'
cd "$1"
install -m 0644 certificates/root/root-ca.crt /data/harbor/ca/ca.crt
install -m 0644 certificates/proxy/proxy-ca.crt /data/harbor/tls/server.crt
install -m 0600 certificates/proxy/proxy-ca.key /data/harbor/tls/server.key

# 更新代理实际读取的文件，再重启代理
cert_dir=/data/harbor/data/secret/cert
cp /data/harbor/tls/server.crt "$cert_dir/server.crt"
cp /data/harbor/tls/server.key "$cert_dir/server.key"
cd /data/harbor/run
docker compose -p harbor -f docker-compose.yml restart --no-deps proxy
SH

curl -fsS --cacert certificates/root/root-ca.crt https://10.10.0.60:18001/api/v2.0/ping
```
