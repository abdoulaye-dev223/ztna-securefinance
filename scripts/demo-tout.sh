#!/usr/bin/env bash
# Enchaîne les trois démos. AUTO=1 ./demo-tout.sh pour supprimer les pauses.
set -u
cd "$(dirname "$0")" || exit 1
./demo-1-exposition.sh
./demo-2-tls.sh
./demo-3-honeypot.sh
