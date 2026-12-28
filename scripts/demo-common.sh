#!/usr/bin/env bash
# shellcheck disable=SC2034  # variables utilisées par les scripts qui chargent ce fichier
# Fonctions communes aux scripts de démonstration.
# À lancer depuis Kali (10.10.10.5), sur le réseau ZTNA-Lab.
# Chaque valeur peut être changée par variable d'environnement, ex. : CIBLE=10.10.10.10 ./demo-1-exposition.sh

CIBLE="${CIBLE:-10.10.10.10}"                      # VM ztna-lab
APP="${APP:-app.ztna.lab}"                         # application derrière Pomerium (443)
AUTH="${AUTH:-auth.ztna.lab}"                      # Keycloak (8443)
HONEYPOT="${HONEYPOT:-http://10.10.10.10:8080}"    # leurre, volontairement en HTTP
CA="${CA:-$HOME/securefinance-ca.crt}"             # certificat public de la CA du lab
AUTO="${AUTO:-0}"                                  # AUTO=1 : pas de pause entre les étapes

if [ -t 1 ]; then
  B=$'\e[1m'; V=$'\e[32m'; R=$'\e[31m'; J=$'\e[33m'; C=$'\e[36m'; N=$'\e[0m'
else
  B=''; V=''; R=''; J=''; C=''; N=''
fi

titre() { printf '\n%s══════ %s ══════%s\n' "$B$C" "$*" "$N"; }
etape() { printf '\n%s▶ %s%s\n' "$B" "$*" "$N"; }
cmd()   { printf '%s$ %s%s\n' "$J" "$*" "$N"; }
ok()    { printf '%s✔ %s%s\n' "$V" "$*" "$N"; }
ko()    { printf '%s✘ %s%s\n' "$R" "$*" "$N"; }
info()  { printf '  %s\n' "$*"; }
pause() { [ "$AUTO" = 1 ] && return 0; read -rp "$(printf '%s[Entrée pour continuer]%s ' "$C" "$N")" _ || true; }

# Vérifie que les outils nécessaires sont installés
besoin() {
  for o in "$@"; do
    command -v "$o" >/dev/null 2>&1 || { ko "outil manquant : $o (sudo apt install $o)"; exit 1; }
  done
}

# Vérifie que les noms du lab se résolvent (/etc/hosts de Kali)
verifier_hosts() {
  for h in "$APP" "$AUTH"; do
    getent hosts "$h" >/dev/null || { ko "$h ne se résout pas : ajoute « $CIBLE $APP $AUTH authenticate.ztna.lab grafana.ztna.lab » dans /etc/hosts"; exit 1; }
  done
}

# Options de vérification TLS : la CA du lab si le fichier existe, sinon le magasin système
if [ -f "$CA" ]; then CA_OPENSSL=(-CAfile "$CA"); CA_CURL=(--cacert "$CA"); else CA_OPENSSL=(); CA_CURL=(); fi

# Teste un port TCP sans outil externe (2 s maximum)
port_ouvert() { timeout 2 bash -c "exec 3<>/dev/tcp/$1/$2" 2>/dev/null; }
