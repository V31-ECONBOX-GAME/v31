#!/usr/bin/env bash
set -euo pipefail
umask 077

harbor_dir=$(dirname "$0")
harbor_ip=${harbor_ip:-10.10.0.60}

cd "$harbor_dir"
mkdir -p root proxy

openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:prime256v1 \
  -pkeyopt ec_param_enc:named_curve -out root/root-ca.key
openssl x509 -new -sha256 -days 3650 -key root/root-ca.key -out root/root-ca.crt \
  -set_subject '/CN=Harbor Root CA' \
  -extfile <(printf '%s\n' \
    'basicConstraints=critical,CA:TRUE,pathlen:0' \
    'keyUsage=critical,keyCertSign,cRLSign')

openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:prime256v1 \
  -pkeyopt ec_param_enc:named_curve -out proxy/proxy-ca.key
serial=$(openssl rand -hex 16)
harbor_ip="$harbor_ip" openssl x509 -new -sha256 -days 365 -set_serial "0x$serial" \
  -set_subject '/CN=harbor-proxy' -force_pubkey proxy/proxy-ca.key \
  -CA root/root-ca.crt -CAkey root/root-ca.key -out proxy/proxy-ca.crt \
  -extfile <(printf '%s\n' \
    'basicConstraints=critical,CA:FALSE' \
    'keyUsage=critical,digitalSignature' \
    'extendedKeyUsage=serverAuth' \
    'subjectAltName=IP:$ENV::harbor_ip')
