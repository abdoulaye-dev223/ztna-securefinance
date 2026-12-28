#!/usr/bin/env bash
# Démo 2 – Chiffrement TLS 1.3 (tests T12 à T15, scénario 3)
# Options :
#   TESTSSL=1  lance aussi un audit testssl des protocoles (plus long)
#   CAPTURE=1  capture le trafic avec tshark (sudo) et vérifie qu'il n'y a rien en clair
#   IFACE=eth1 interface de capture
set -u
cd "$(dirname "$0")" && source ./demo-common.sh
besoin openssl curl
verifier_hosts

# Affiche les lignes utiles d'une connexion openssl en mode -brief
resume_tls() { grep -E 'Protocol version|Ciphersuite|Peer certificate|Verification|alert|error' | sed 's/^/  /'; }

titre "Démo 2 – Les communications sont chiffrées en TLS 1.3"

etape "1. Pomerium (point d'entrée, port 443)"
cmd "openssl s_client -connect $APP:443 -servername $APP -brief"
openssl s_client -connect "$APP:443" -servername "$APP" "${CA_OPENSSL[@]}" -brief </dev/null 2>&1 | resume_tls
pause

etape "2. Keycloak (fournisseur d'identité, port 8443) en TLS 1.3"
cmd "openssl s_client -connect $AUTH:8443 -servername $AUTH -tls1_3 -brief"
openssl s_client -connect "$AUTH:8443" -servername "$AUTH" "${CA_OPENSSL[@]}" -tls1_3 -brief </dev/null 2>&1 | resume_tls

etape "3. Keycloak en TLS 1.2 : doit être refusé"
cmd "openssl s_client -connect $AUTH:8443 -servername $AUTH -tls1_2 -brief"
if openssl s_client -connect "$AUTH:8443" -servername "$AUTH" "${CA_OPENSSL[@]}" -tls1_2 -brief </dev/null >/tmp/tls12.txt 2>&1 \
   && grep -q 'Protocol version' /tmp/tls12.txt; then
  ko "TLS 1.2 accepté par Keycloak (inattendu)"
else
  ok "TLS 1.2 refusé par Keycloak : seul TLS 1.3 est autorisé"
  grep -m1 -E 'alert|error' /tmp/tls12.txt | sed 's/^/  /'
fi
rm -f /tmp/tls12.txt
pause

etape "4. Chaîne de certificats présentée par Pomerium"
cmd "openssl s_client -connect $APP:443 -servername $APP -showcerts"
openssl s_client -connect "$APP:443" -servername "$APP" "${CA_OPENSSL[@]}" -showcerts </dev/null 2>/dev/null \
  | grep -E '^ *[0-9]+ s:|^ +i:|Verify return code' | sed 's/^/  /'
info "Le certificat *.ztna.lab est signé par la CA du lab, que Kali connaît : pas d'avertissement, pas de contournement."
info "Limite assumée : Pomerium (édition Core) accepte aussi TLS 1.2, avec des suites ECDHE + AEAD uniquement."
pause

if [ "${TESTSSL:-0}" = 1 ]; then
  T=$(command -v testssl || command -v testssl.sh || true)
  if [ -n "$T" ]; then
    etape "5. Audit des protocoles avec testssl"
    cmd "$(basename "$T") --protocols $APP:443"
    "$T" --quiet --color 0 --protocols "$APP:443" | grep -E 'SSLv|TLS 1' | sed 's/^/  /'
  else
    ko "testssl n'est pas installé (sudo apt install testssl.sh)"
  fi
  pause
fi

if [ "${CAPTURE:-0}" = 1 ]; then
  besoin tshark
  IFACE="${IFACE:-eth1}"; PCAP=/tmp/demo-tls.pcap
  etape "6. Capture réseau pendant une requête vers l'application ($IFACE)"
  cmd "sudo tshark -i $IFACE -a duration:6 -f 'host $CIBLE' -w $PCAP"
  sudo rm -f "$PCAP"
  sudo tshark -q -i "$IFACE" -a duration:6 -f "host $CIBLE" -w "$PCAP" 2>/dev/null &
  sleep 2
  curl -s "${CA_CURL[@]}" -o /dev/null "https://$APP/"
  curl -s "${CA_CURL[@]}" -o /dev/null "https://$AUTH:8443/realms/securefinance/"
  wait
  HTTP=$(sudo tshark -r "$PCAP" -Y http 2>/dev/null | wc -l)
  [ "$HTTP" = 0 ] && ok "Aucun paquet HTTP en clair dans la capture" || ko "$HTTP paquets HTTP en clair"
  info "Versions négociées (Server Hello, 0x0304 = TLS 1.3) :"
  sudo tshark -r "$PCAP" -Y 'tls.handshake.type == 2' -T fields -e ip.src -e tcp.srcport \
    -e tls.handshake.extensions.supported_version 2>/dev/null | sort -u | sed 's/^/  /'
  info "Seul le nom du service (SNI) reste visible dans le Client Hello."
  info "Capture enregistrée dans $PCAP (ouvrable dans Wireshark)."
fi

titre "Fin de la démo 2"
