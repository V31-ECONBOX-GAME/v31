#!/usr/bin/env bash
set -euo pipefail
umask 077

cd "$(dirname "$0")"
issuers=$(awk -F: '
  /^issuers:/ { in_issuers = 1; next }
  in_issuers && /^[^[:space:]#]/ { exit }
  in_issuers && /^  [^[:space:]#][^:]*:/ {
    sub(/^  ["\047]?/, "", $1)
    sub(/["\047]?[[:space:]]*$/, "", $1)
    print $1
  }
' ../values.yaml)
if [[ -z "$issuers" ]]; then
  printf 'No intermediate CAs configured.\n' >&2
  exit 1
fi

mkdir -p root
openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:prime256v1 \
  -pkeyopt ec_param_enc:named_curve -out root/root-ca.key
openssl x509 -new -sha256 -days 3650 -key root/root-ca.key -out root/root-ca.crt \
  -set_subject '/CN=CertManager Root CA' \
  -extfile <(printf '%s\n' \
    'basicConstraints=critical,CA:TRUE,pathlen:1' \
    'keyUsage=critical,keyCertSign,cRLSign')

issuer_common_name() {
  LC_ALL=C awk -F '-+' '{
    sub(/-+$/, "")
    for (i = 1; i <= NF; i++) {
      word = toupper(substr($i, 1, 1)) substr($i, 2)
      if (i == NF && word == "Ca") {
        word = "CA"
      }
      printf "%s%s", (i == 1 ? "" : " "), word
    }
    print ""
  }' <<<"$1"
}

while IFS= read -r issuer; do
  if [[ ! "$issuer" =~ ^[a-z0-9][a-z0-9-]*$ || "$issuer" == root-ca ]]; then
    printf 'Invalid intermediate CA name: %s\n' "$issuer" >&2
    exit 1
  fi

  directory="intermediates/$issuer"
  mkdir -p "$directory"
  openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:prime256v1 \
    -pkeyopt ec_param_enc:named_curve -out "$directory/$issuer.key"
  common_name=$(issuer_common_name "$issuer")
  serial=$(openssl rand -hex 16)
  openssl x509 -new -sha256 -days 1825 -set_serial "0x$serial" \
    -set_subject "/CN=$common_name" -force_pubkey "$directory/$issuer.key" \
    -CA root/root-ca.crt -CAkey root/root-ca.key -out "$directory/$issuer.crt" \
    -extfile <(printf '%s\n' \
      'basicConstraints=critical,CA:TRUE,pathlen:0' \
      'keyUsage=critical,keyCertSign,cRLSign')
done <<<"$issuers"
