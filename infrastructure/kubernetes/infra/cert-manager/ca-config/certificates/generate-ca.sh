#!/usr/bin/env bash
set -euo pipefail
umask 077
cd "$(dirname "$0")"

if (( $# != 0 )); then
  printf 'Usage: %s\n' "$0" >&2
  exit 2
fi

issuers=$(helm template ca-config .. --show-only templates/cluster-issuers.yaml |
  awk '/^  name: "/ {gsub(/"/, "", $2); print $2}')
if [[ -z "$issuers" ]]; then
  printf 'No intermediate CAs configured.\n' >&2
  exit 1
fi

# Build the entire replacement before touching the current files.
stage=.ca-generation
if ! mkdir "$stage"; then
  printf 'Cannot start CA generation. Check %s.\n' "$stage" >&2
  exit 1
fi
published=false
cleanup() {
  local status=$? directory
  trap - EXIT
  if [[ "$published" == false ]]; then
    for directory in root intermediates; do
      if [[ ! -d "$stage/new/$directory" && -e "$directory" && -d "$stage/previous" ]]; then
        mv "$directory" "$stage/new/" || exit 1
      fi
      if [[ -e "$stage/previous/$directory" || -L "$stage/previous/$directory" ]]; then
        mv "$stage/previous/$directory" . || exit 1
      fi
    done
  fi
  rm -r "$stage"
  exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

mkdir -p "$stage/new/root" "$stage/new/intermediates"
root="$stage/new/root/root-ca"
generate_key() {
  # Go's X.509 parser requires named EC parameters.
  openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:prime256v1 \
    -pkeyopt ec_param_enc:named_curve -out "$1"
}
generate_key "$root.key"
openssl req -new -x509 -sha256 -days 3650 -subj '/CN=CertManager Root CA' \
  -key "$root.key" -out "$root.crt" \
  -addext 'basicConstraints=critical,CA:TRUE,pathlen:1' \
  -addext 'keyUsage=critical,keyCertSign,cRLSign' \
  -addext 'subjectKeyIdentifier=hash'

cat > "$stage/intermediate.cnf" <<'CONF'
basicConstraints = critical,CA:TRUE,pathlen:0
keyUsage = critical,keyCertSign,cRLSign
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid:always
CONF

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
  common_name=$(issuer_common_name "$issuer")
  directory="$stage/new/intermediates/$issuer"
  mkdir "$directory"
  generate_key "$directory/$issuer.key"
  openssl req -new -sha256 -subj "/CN=$common_name" -key "$directory/$issuer.key" -out "$stage/intermediate.csr"
  serial=$(openssl rand -hex 16)
  if ! openssl x509 -req -sha256 -days 1825 -set_serial "0x$serial" \
    -in "$stage/intermediate.csr" -CA "$root.crt" -CAkey "$root.key" \
    -extfile "$stage/intermediate.cnf" -out "$directory/$issuer.crt" 2>"$stage/signing.log"; then
    printf 'Failed to sign %s.\n' "$issuer" >&2
    cat "$stage/signing.log" >&2
    exit 1
  fi
done <<<"$issuers"

mkdir "$stage/previous"
for directory in root intermediates; do
  if [[ -e "$directory" || -L "$directory" ]]; then
    mv "$directory" "$stage/previous/"
  fi
done
mv "$stage/new/root" "$stage/new/intermediates" .
published=true
printf '%s\n' 'Generation complete.'
