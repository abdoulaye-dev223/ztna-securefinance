#!/usr/bin/env bash
# Démo 1 – Exposition (tests T3 à T5, scénario 2)
# Ce que voit un attaquant : seuls les trois points d'entrée répondent,
# l'application, la base et la supervision sont invisibles, et le PEP
# renvoie tout visiteur non authentifié vers le fournisseur d'identité.
set -u
cd "$(dirname "$0")" && source ./demo-common.sh
besoin nmap curl
verifier_hosts

titre "Démo 1 – Ce que voit un attaquant sur le réseau du lab"

etape "1. Scan de tous les ports TCP de $CIBLE"
cmd "nmap -Pn -p- --min-rate 2000 $CIBLE"
GREP=$(mktemp)
nmap -Pn -p- --min-rate 2000 -oG "$GREP" "$CIBLE"
OUVERTS=$(grep -oE '[0-9]+/open' "$GREP" | cut -d/ -f1 | sort -n | tr '\n' ' ')
rm -f "$GREP"
if [ "$OUVERTS" = "443 8080 8443 " ]; then
  ok "Ports ouverts : $OUVERTS→ Pomerium, honeypot, Keycloak. Rien d'autre."
else
  ko "Ports ouverts : ${OUVERTS:-aucun} (attendu : 443 8080 8443)"
fi
pause

etape "2. Tentative d'accès direct aux services internes"
for p in "5000:application Finance" "5432:PostgreSQL" "3000:Grafana" "3100:Loki" "22:SSH"; do
  port="${p%%:*}"; nom="${p#*:}"
  cmd "connexion TCP $CIBLE:$port ($nom)"
  if port_ouvert "$CIBLE" "$port"; then ko "$port ouvert : inattendu !"; else ok "$port injoignable : $nom n'est pas exposé"; fi
done
pause

etape "3. Accès à l'application sans être authentifié"
for chemin in / /admin /api/clients; do
  cmd "curl -s -o /dev/null -w '%{http_code} %{redirect_url}' https://$APP$chemin"
  rep=$(curl -s "${CA_CURL[@]}" -o /dev/null -w '%{http_code} %{redirect_url}' "https://$APP$chemin")
  code="${rep%% *}"; dest="${rep#* }"
  if [ "$code" = 302 ] || [ "$code" = 301 ]; then
    ok "HTTP $code → redirection vers ${dest%%\?*}"
  else
    ko "HTTP $code (attendu : redirection vers la connexion)"
  fi
done
info "Le PEP (Pomerium) ne laisse rien passer sans identité : il renvoie vers Keycloak (OIDC + MFA)."

titre "Fin de la démo 1"
