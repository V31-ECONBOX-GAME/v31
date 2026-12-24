#!/usr/bin/env bash
set -euo pipefail
umask 077

harbor_dir=$(dirname "$0")
harbor_ip=${harbor_ip:-10.10.0.60}

cd "$harbor_dir"
mkdir -p root proxy

openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:prime256v1 \
  -pkeyopt ec_param_enc:named_curve -out root/root-ca.key
openssl req -new -x509 -sha256 -days 3650 -key root/root-ca.key -out root/root-ca.crt \
  -subj '/CN=Harbor Root CA' \
  -addext 'basicConstraints=critical,CA:TRUE,pathlen:0' \
  -addext 'keyUsage=critical,keyCertSign,cRLSign'

openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:prime256v1 \
  -pkeyopt ec_param_enc:named_curve -out proxy/proxy-ca.key
serial=$(openssl rand -hex 16)
openssl req -new -x509 -sha256 -days 365 -set_serial "0x$serial" \
  -key proxy/proxy-ca.key -subj '/CN=harbor-proxy' \
  -CA root/root-ca.crt -CAkey root/root-ca.key -out proxy/proxy-ca.crt \
  -addext 'basicConstraints=critical,CA:FALSE' \
  -addext 'keyUsage=critical,digitalSignature' \
  -addext 'extendedKeyUsage=serverAuth' \
  -addext "subjectAltName=IP:$harbor_ip"
