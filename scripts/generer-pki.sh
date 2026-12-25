#!/usr/bin/env bash
# Génère la PKI du lab : CA racine + certificat wildcard *.ztna.lab
# Les clés privées restent locales (ignorées par Git).
set -euo pipefail
cd "$(dirname "$0")/../certs"

if [[ -f ca.key ]]; then
  echo "La CA existe déjà (certs/ca.key) : rien à faire."; exit 0
fi

openssl genrsa -out ca.key 4096
openssl req -x509 -new -key ca.key -sha256 -days 365 \
  -subj "/CN=SecureFinance Lab Root CA/O=SecureFinance" -out ca.crt

openssl genrsa -out ztna.key 2048
openssl req -new -key ztna.key -subj "/CN=*.ztna.lab/O=SecureFinance" -out ztna.csr
cat > ztna.ext <<'EXT'
basicConstraints=CA:FALSE
keyUsage=digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
subjectAltName=DNS:*.ztna.lab,DNS:ztna.lab
EXT
openssl x509 -req -in ztna.csr -CA ca.crt -CAkey ca.key -CAcreateserial \
  -days 365 -sha256 -extfile ztna.ext -out ztna.crt

chmod 600 ca.key
chmod 644 ztna.key
echo "PKI générée :"
openssl x509 -in ztna.crt -noout -subject -issuer -ext subjectAltName
