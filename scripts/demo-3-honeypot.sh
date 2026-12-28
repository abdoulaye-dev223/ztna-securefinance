#!/usr/bin/env bash
# Démo 3 – Attaque du honeypot et détection (tests T16 à T21, T24)
# Rejoue la chaîne d'un attaquant : reconnaissance, fuite organisée,
# vol d'identifiants leurres, fausse API, puis balayage automatisé.
# Chaque action produit un événement JSON → Alloy → Loki → alerte Grafana.
# Option : NIKTO=1 lance aussi un vrai scan nikto (30 s).
set -u
cd "$(dirname "$0")" && source ./demo-common.sh
besoin curl

# Identifiants LEURRES : ce sont des appâts publiés volontairement dans /backup/config.old.
# Ils ne donnent accès à rien ; leur seule utilisation déclenche une alerte critique.
LEURRE_USER='admin.finance'
LEURRE_PASS='Fin@nce-Backup-2025!'

code_http() { curl -s -o /dev/null -w '%{http_code}' "$@"; }

titre "Démo 3 – Un attaquant tombe dans le piège"
info "Cible : $HONEYPOT (vieille « Console Admin Finance », aucun utilisateur légitime n'y va)"

etape "1. Reconnaissance : robots.txt"
cmd "curl $HONEYPOT/robots.txt"
curl -s "$HONEYPOT/robots.txt" | sed 's/^/  /'
pause

etape "2. La « fuite » : un vieux fichier de configuration"
cmd "curl $HONEYPOT/backup/config.old"
curl -s "$HONEYPOT/backup/config.old" | sed 's/^/  /'
info "→ événement fichier_leurre_consulte (gravité haute)"
pause

etape "3. Export clients (faux) et fausse API"
cmd "curl $HONEYPOT/export/clients_2026.csv | head -4"
curl -s "$HONEYPOT/export/clients_2026.csv" | head -4 | sed 's/^/  /'
for ep in /api/v1/clients /api/v1/users; do
  cmd "curl $HONEYPOT$ep"
  info "HTTP $(code_http "$HONEYPOT$ep") → événement api_leurre"
done
pause

etape "4. L'attaquant utilise les identifiants trouvés"
cmd "curl -d username=$LEURRE_USER -d password=*** $HONEYPOT/login"
c=$(code_http --data-urlencode "username=$LEURRE_USER" --data-urlencode "password=$LEURRE_PASS" "$HONEYPOT/login")
info "HTTP $c : la connexion échoue pour l'attaquant…"
ok "…mais l'événement honeytoken_utilise (gravité CRITIQUE) est émis avec son IP"
pause

etape "5. Balayage automatisé : 25 chemins en quelques secondes"
CHEMINS=(/admin /administrator /wp-admin /wp-login.php /phpmyadmin /.env /.git/config /config.php
  /backup /backup.zip /db.sql /dump.sql /server-status /console /manager/html /api /api/v2
  /login.php /admin.php /test /old /private /uploads /cgi-bin/ /.htaccess)
cmd "for c in ${CHEMINS[0]} ${CHEMINS[1]} … ; do curl $HONEYPOT\$c; done"
n=0
for ch in "${CHEMINS[@]}"; do code_http "$HONEYPOT$ch" >/dev/null; n=$((n+1)); done
ok "$n chemins distincts demandés : au-delà de 15 en 60 s → événement scan_detecte (gravité haute)"

if [ "${NIKTO:-0}" = 1 ]; then
  besoin nikto
  etape "5 bis. Vrai scanner : nikto (il se fait passer pour Chrome, mais son comportement le trahit)"
  cmd "nikto -h $HONEYPOT -maxtime 30s"
  nikto -h "$HONEYPOT" -maxtime 30s 2>/dev/null | tail -5 | sed 's/^/  /'
fi
pause

etape "6. Étape manuelle : le compte leurre sur le vrai Keycloak"
info "Dans Firefox : https://$APP → identifiant svc-backup, mot de passe trouvé dans config.old"
info "→ « Account is disabled » ; Keycloak journalise LOGIN_ERROR user_disabled (alerte CRITIQUE)"

titre "Côté défense"
info "Grafana : https://grafana.ztna.lab (bob.admin, après MFA)"
info "  • tableau de bord SOC : compteurs honeytokens, compte leurre et scans"
info "  • Alerting → Alert rules : les alertes passent « Firing » en 1 à 2 minutes, avec l'IP de Kali"
titre "Fin de la démo 3"
