# Scripts de démonstration

Les scripts se lancent **depuis Kali** (10.10.10.5), sur le réseau `ZTNA-Lab`, quand les 8 conteneurs du lab tournent.

## Prérequis sur Kali
- `/etc/hosts` : `10.10.10.10 auth.ztna.lab app.ztna.lab authenticate.ztna.lab grafana.ztna.lab`
- La CA du lab dans `~/securefinance-ca.crt`. Sinon, on peut donner un autre chemin avec `CA=...`.
- Les outils `nmap`, `curl` et `openssl`. Pour les options : `testssl.sh`, `tshark` et `nikto`.

## Déroulé
| Script | Ce qu'il montre | Tests |
|---|---|---|
| `demo-1-exposition.sh` | Seuls 443, 8080 et 8443 répondent. Les services internes sont injoignables. Sans identité, on est redirigé vers Keycloak. | T3–T5, scénario 2 |
| `demo-2-tls.sh` | TLS 1.3 sur Pomerium et Keycloak. TLS 1.2 refusé par Keycloak. Chaîne de certificats vérifiée. | T12–T15, scénario 3 |
| `demo-3-honeypot.sh` | Reconnaissance, fuite organisée, honeytoken, fausse API et balayage. Les alertes se déclenchent dans Grafana. | T16–T21, T24 |
| `demo-tout.sh` | Enchaîne les trois démos | — |

Les démos de contrôle d'accès (Alice, Bob, Eve, MFA, verrouillage) se font dans Firefox. Pour celles-là, voir les tests T6–T11 et T25–T27 du README.

## Options
```bash
AUTO=1 ./demo-tout.sh                  # sans pause
TESTSSL=1 CAPTURE=1 ./demo-2-tls.sh    # audit testssl et capture tshark (sudo)
NIKTO=1 ./demo-3-honeypot.sh           # vrai scan nikto en plus
```

Les identifiants présents dans `demo-3-honeypot.sh` sont des **leurres**. Ils sont publiés volontairement par le honeypot et ne donnent accès à rien.
