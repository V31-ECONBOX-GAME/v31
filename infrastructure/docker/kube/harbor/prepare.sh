#!/bin/sh
set -eu

# The upstream tool generates new inter-service credentials on every run.
[ ! -f /config/.ready ] || exit 0
mkdir -p /compose_location /hostfs/tls /data/secret/install

ip=$(python3 -c 'import yaml; print(yaml.safe_load(open("/input/harbor.yml"))["hostname"])')
openssl req -x509 -newkey rsa:3072 -nodes -days 365 -subj "/CN=$ip" \
    -addext "subjectAltName=IP:$ip" -addext "extendedKeyUsage=serverAuth" \
    -keyout /hostfs/tls/server.key -out /hostfs/tls/server.crt

# Keep the initial passwords for retries, including an interrupted first start.
if [ ! -f /data/secret/install/passwords ]; then
    (umask 077
     printf "harbor_admin_password: '%s'\ndatabase:\n  password: '%s'\n" \
         "$(openssl rand -hex 16)" "$(openssl rand -hex 24)" > /data/secret/install/passwords.tmp)
    mv /data/secret/install/passwords.tmp /data/secret/install/passwords
fi
cat /input/harbor.yml /data/secret/install/passwords > /tmp/harbor.yml
python3 main.py prepare --conf /tmp/harbor.yml
cp -p /data/secret/registry/root.crt /config/registry/root.crt
chown 999:999 /config/db/env
chown 10000:10000 /config/core/env /config/jobservice/env /config/registryctl/env
touch /config/.ready
