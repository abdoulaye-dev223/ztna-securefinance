# ZTNA SecureFinance — Architecture Zero Trust avec détection avancée

> Projet M2 SYRIUS — UCE Cybersécurité 2026 · Abdoulaye DIALLO
> Rendu du rapport : 3 janvier 2027 · Soutenance : 4 janvier 2027

## 1. Contexte
SecureFinance Consulting, cabinet de conseil financier, traite des données clients hautement confidentielles.
- 60 % des employés en télétravail
- Augmentation des tentatives de phishing ciblées

**Objectif :** concevoir et simuler une architecture ZTNA (Zero Trust Network Access) avec MFA, RBAC,
chiffrement TLS 1.3, honeypots et supervision centralisée.

## 2. Avancement
- [x] Étape 0 — Lab : VM Ubuntu 26.04 + Docker, réseau ZTNA-Lab, Kali branchée
- [x] Étape 0bis — Dépôt Git / GitHub
- [x] Étape 1 — Application métier fictive + zones réseau
- [x] Étape 2 — Keycloak : OIDC, MFA TOTP, 3 rôles
- [x] Étape 3 — Pomerium : PEP, refus par défaut, RBAC, contexte, TLS 1.3
- [x] Étape 4 — Honeypots (portail, API, leurres)
- [x] Étape 5 — Logs et alertes (Alloy + Loki + Grafana)
- [x] Étape 6 — Tests et scénarios d'attaque
- [ ] Étape 7 — Rapport, diagrammes, démo

## 3. Architecture
*(diagramme à venir dans `docs/diagrammes/`)*

### Plan d'adressage
| Machine  | Interface         | IP             | Rôle                           |
|----------|-------------------|----------------|--------------------------------|
| ztna-lab | enp0s3 (NAT)      | 10.0.2.15      | Internet + administration SSH  |
| ztna-lab | enp0s8 (ZTNA-Lab) | 10.10.10.10/24 | Point d'entrée de l'entreprise (Pomerium :443, Keycloak :8443, honeypot :8080) |
| Kali     | eth1 (ZTNA-Lab)   | 10.10.10.5     | Télétravailleur / attaquant    |

### Zones et flux
| Zone | Réseau Docker | Composants | Exposition |
|------|---------------|------------|------------|
| EDGE | `ztna-edge` | Pomerium v0.32 (PEP) | Point d'entrée unique : `10.10.10.10:443` (HTTPS) |
| APPS | `ztna-apps` (`internal: true`) | `app-finance` :5000 | Aucun port publié, aucun accès Internet |
| IDENTITY | `ztna-identity` (`internal: true`) | PostgreSQL 17 (base Keycloak) | Invisible, joignable uniquement par Keycloak |
| EDGE (IdP) | `ztna-edge` | Keycloak 26.8 (alias `auth.ztna.lab`) | `10.10.10.10:8443`, HTTPS uniquement |
| DECOY | `ztna-decoy` (isolé) | Honeypot (faux portail + fausse API) | `10.10.10.10:8080`, HTTP volontairement |
| MONITORING | `ztna-monitoring` (`internal: true`) | Alloy, Loki, Grafana | Aucun port publié ; Grafana via Pomerium (admins) |
| Hôte | pare-feu `ufw` | SSH d'administration | `22/tcp` uniquement sur `enp0s3` (NAT) |

**Flux autorisés**
- Kali → `https://app.ztna.lab` (`10.10.10.10:443`) → Pomerium (PEP)
- Pomerium → `app-finance:5000` via `ztna-apps`
- Kali → `https://auth.ztna.lab:8443` → Keycloak (redirection OIDC, certificat signé par la CA du lab)
- Keycloak → `keycloak-db:5432` via `ztna-identity`
- Kali → `http://10.10.10.10:8080` → honeypot (zone DECOY isolée, chaque requête est journalisée)
- Alloy → socket Docker (lecture des journaux) → `loki:3100`
- Admin → `https://grafana.ztna.lab` → Pomerium (groupe `admins`) → `grafana:3000` → `loki:3100`
- Windows → `127.0.0.1:2222` → SSH `enp0s3:22` (administration du lab)
- **Tout le reste est refusé par défaut** (`ufw default deny incoming` + réseau Docker interne)

## 4. Stack technique
| Fonction           | Outil                                  |
|--------------------|----------------------------------------|
| Virtualisation     | VirtualBox 7.2                         |
| OS serveur         | Ubuntu Server 26.04.1 LTS              |
| Conteneurs         | Docker + Docker Compose                |
| IdP / OIDC / MFA   | Keycloak 26.8 + PostgreSQL 17, MFA TOTP |
| PKI du lab         | OpenSSL : CA racine + certificat `*.ztna.lab` |
| Proxy ZTNA / TLS   | Pomerium v0.32 (PEP, refus par défaut, RBAC) |
| Application métier | Flask 3.1 + Gunicorn (non-root)        |
| Honeypots          | Flask : faux portail + fausse API, détection de scan |
| Logs / alertes     | Grafana Alloy → Loki 3.5 → Grafana 12 (provisionnés) |
| Tests              | curl, testssl.sh, Wireshark, OWASP ZAP |

### Chiffrement TLS

| Point d'entrée | TLS 1.3 | TLS 1.2 | TLS ≤ 1.1 / SSL | Configuration |
|---|---|---|---|---|
| Pomerium `:443` | ✅ négocié par défaut (`TLS_AES_256_GCM_SHA384`) | accepté, suites ECDHE + AEAD uniquement | refusés | minimum TLS 1.2 non réglable dans Pomerium Core |
| Keycloak `:8443` | ✅ (`TLS_AES_256_GCM_SHA384`) | **refusé** (alerte 70 `protocol_version`) | refusés | `KC_HTTPS_PROTOCOLS: TLSv1.3` |

- Certificat : `CN=*.ztna.lab`, émis par `SecureFinance Lab Root CA`, RSA 2048, `sha256WithRSAEncryption`, valide un an.
- Capture réseau : *Server Hello* en TLS 1.3, aucun HTTP en clair, données applicatives illisibles.
- Limites et perspectives : SNI visible en clair (pas d'ECH), pas d'échange de clés post-quantique, TLS 1.2 encore accepté par Pomerium.

### Honeypots (détection)

Un faux portail **« Console Admin Finance »** et une fausse **API** sont exposés en HTTP sur `10.10.10.10:8080`,
dans une zone isolée (`ztna-decoy`). Aucun utilisateur légitime n'y accède : toute interaction est suspecte.

| Événement JSON | Déclencheur | Gravité |
|---|---|---|
| `requete_leurre` | Toute requête (avec détection d'outil par User-Agent) | moyenne |
| `tentative_connexion_leurre` | Connexion au faux portail (le mot de passe n'est jamais stocké, seulement sa longueur) | haute |
| `fichier_leurre_consulte` | Lecture de `/backup/config.old` ou de l'export clients | haute |
| `api_leurre` | Appel à l'API factice `/api/v1/*` | haute |
| `honeytoken_utilise` | Utilisation des faux identifiants « oubliés » dans `config.old` | **critique** |
| `scan_detecte` | ≥ 15 chemins distincts en 60 s depuis une même IP | haute |

Durcissement du conteneur : système de fichiers en lecture seule, `cap_drop: ALL`, `no-new-privileges`, utilisateur non-root.
Constat : nikto usurpe un User-Agent de navigateur (non détecté par signature), mais il est détecté par son **comportement**.

**Chaîne de leurres (niveau 3)** : `config.old` contient aussi les identifiants d'un compte de service SSO `svc-backup`. Ce compte existe réellement dans Keycloak mais il est **désactivé** : aucun usage légitime n'est possible, donc toute tentative de connexion (`LOGIN_ERROR`, `error="user_disabled"`) est une alerte sans faux positif. Le compte est désactivé plutôt que simplement privé de groupe, pour empêcher un attaquant d'y enrôler sa propre MFA.

### Supervision et alertes (SOC)

Chaîne de collecte : **Grafana Alloy** (lit les journaux de tous les conteneurs via le socket Docker) → **Loki** (stockage, 14 jours)
→ **Grafana** (tableau de bord + alertes). Aucun de ces composants n'est exposé : la console est accessible uniquement
via Pomerium sur `https://grafana.ztna.lab`, **réservée au groupe `admins`** (avec MFA).

Tableau de bord et alertes sont **provisionnés en code** (`monitoring/`), donc versionnés et reproductibles.

| Alerte | Requête (LogQL, fenêtre 5 min) | Gravité |
|---|---|---|
| Honeytoken utilisé | `evenement="honeytoken_utilise"` (honeypot), groupé par IP | critique |
| Compte leurre Keycloak visé | `LOGIN_ERROR` + `username="svc-backup"` (Keycloak), IP extraite par regexp | critique |
| Scan automatisé détecté | `evenement="scan_detecte"` (honeypot), groupé par IP | haute |
| Échecs d'authentification répétés | ≥ 5 `LOGIN_ERROR` du realm `securefinance` en 5 min (hors compte leurre), groupés par IP | haute |

Chaque alerte indique **quoi**, **qui** (IP source) et **que faire** (actions de réponse).
Ajustements réalisés : exclusion des lignes non JSON (`| __error__=""`) et du faux positif Pomerium `user-unauthenticated`.
Point de vigilance : le socket Docker monté (en lecture seule) dans Alloy donne un accès très privilégié à l'hôte.

## 5. Installation et lancement
*(à compléter au fur et à mesure)*

    git clone git@github.com:abdoulaye-dev223/ztna-securefinance.git
    cd ztna-securefinance
    cp .env.example .env   # puis renseigner les secrets
    ./scripts/generer-pki.sh   # CA du lab + certificat *.ztna.lab
    docker compose up -d

## 6. Comptes de démonstration
*(à compléter à l'étape 2 — jamais de vrais mots de passe ici)*

| Utilisateur | Groupe Keycloak | Accès attendu (étape 3) |
|-------------|-----------------|-------------------------|
| `alice.employe` | `employes` | Application Finance |
| `bob.admin` | `admins` | Application Finance + administration |
| `eve.externe` | *(aucun)* | **Refusé** malgré mot de passe + MFA valides |
| `svc-backup` | *(aucun — compte **désactivé**)* | **Compte leurre** : toute tentative déclenche `LOGIN_ERROR` / `user_disabled` |

Tous les comptes ont la MFA TOTP obligatoire (*Configure OTP* en action par défaut).
Protection anti-bruteforce : verrouillage temporaire (5 min, jusqu'à 15 min) après 5 échecs de mot de passe **ou 5 échecs du code MFA** (« Maximum Secondary Authentication Failures », initialement à 0 : les codes OTP faux ne verrouillaient pas le compte, faiblesse détectée par le test T26 et corrigée). Journaux d'événements utilisateurs et admin activés.

**Client OIDC `pomerium`** : client confidentiel (Authorization Code flow uniquement), redirection `https://authenticate.ztna.lab/oauth2/callback`, groupes transmis dans le claim `groups`. Son secret est stocké dans `.env` (non versionné).

**Politique d'accès (Pomerium, `pomerium/config.yaml`)** — refus par défaut :
1. `https://app.ztna.lab/admin` → groupe `admins` uniquement
2. `https://app.ztna.lab` → groupes `employes` ou `admins`
3. Tout le reste → refusé (un utilisateur authentifié sans groupe obtient un 403)

**Contrôles contextuels**
- **Localisation** (Pomerium) : `deny` si l'IP source n'appartient pas au réseau de confiance `10.10.10.0/24`. Un `deny` l'emporte sur un `allow`, même pour un administrateur.
- **Horaires** (application, défense en profondeur) : les employés n'ont accès que du lundi au vendredi, de 8h à 20h (heure de Paris) ; les admins (astreinte) ne sont pas concernés. Chaque refus est journalisé en JSON (`acces_refuse_horaire`). Ce contrôle est placé dans l'application car les critères horaires de Pomerium (`time_of_day`, `day_of_week`) sont réservés aux éditions Zero/Enterprise.

## 7. Tests et preuves
| # | Test | Résultat attendu | Résultat observé | Preuve |
|---|------|------------------|------------------|--------|
| T1 | Accès direct à l'app depuis l'hôte (`curl localhost:5000`) | Connexion refusée | `Could not connect to server` | `docs/preuves/T1` |
| T2 | Accès depuis la zone APPS (conteneur sur `ztna-apps`) | Application fonctionnelle | `{"status":"ok"}` + 4 clients | `docs/preuves/T2` |
| T3 | Scan `nmap -p-` depuis Kali (avant ufw) | Port 5000 invisible | Seul `22/tcp` ouvert | `docs/preuves/T3` |
| T4 | Scan `nmap -p-` depuis Kali (après ufw) | Aucun port ouvert | 65535 ports *filtered* | `docs/preuves/T4` |
| T5 | Scan `nmap -p-` depuis Kali (Keycloak en ligne) | Seul 8443 ouvert | Seul `8443/tcp` ouvert, 65534 ports *filtered* | `docs/preuves/T5` |
| T6 | Alice → `https://app.ztna.lab` | Redirection Keycloak + MFA, puis page Finance | Page Finance, `alice@securefinance.lab`, groupe `employes` | `docs/preuves/T6` |
| T7 | Alice → `/admin` | Refus (RBAC) | **403 Forbidden** renvoyé par Pomerium | `docs/preuves/T7` |
| T8 | Bob → `/admin` | Accès autorisé | Page Administration, `bob@securefinance.lab` (`admins`) | `docs/preuves/T8` |
| T9 | Eve → `https://app.ztna.lab` | Refus malgré mot de passe + MFA valides | **403** ; `/.pomerium/` montre Eve authentifiée mais sans groupe | `docs/preuves/T9` |
| T10a | Alice dans les horaires | Accès + heure de Paris | Page Finance, heure serveur correcte | `docs/preuves/T10` |
| T10b | Alice hors horaires (fermeture simulée à 18h) | Refus | **403 « Accès refusé hors horaires »** + événement JSON | `docs/preuves/T10` |
| T10c | Bob (admin) hors horaires | Accès (astreinte) | Page Finance | `docs/preuves/T10` |
| T11a | Accès depuis le réseau de confiance `10.10.10.0/24` | Accès | Page Finance | `docs/preuves/T11` |
| T11b | Accès hors réseau de confiance (plage réduite à `/30`) | Refus | **403** ; log Pomerium `deny-why-true: source-ip-unauthorized` malgré `claim-ok` | `docs/preuves/T11` |
| T12 | `openssl s_client` vers Pomerium | TLS 1.3 + certificat vérifié | `TLSv1.3`, `TLS_AES_256_GCM_SHA384`, *verify 0 (ok)* ; TLS 1.2 accepté (ECDHE-AES-GCM) | `docs/preuves/T12` |
| T13 | `openssl s_client` vers Keycloak | TLS 1.3 uniquement | TLS 1.3 OK ; TLS 1.2 **refusé** (`alert protocol version`) | `docs/preuves/T13` |
| T14 | Audit `testssl.sh` de Pomerium | Pas de SSL / TLS ≤ 1.1, TLS 1.3 offert | SSLv2/3, TLS 1.0/1.1 *not offered* ; TLS 1.3 *offered* ; forward secrecy OK | `docs/preuves/T14` |
| T15 | Capture Wireshark sur le réseau du lab | Handshake TLS 1.3, aucun contenu en clair | *Server Hello* TLS 1.3, filtre `http` vide, *Application Data* illisible | `docs/preuves/T15` |
| T16 | Connexion au faux portail (`admin`/`admin`) | Refus + journalisation | « incorrect » + `tentative_connexion_leurre` | `docs/preuves/T16` |
| T17 | `robots.txt` → `/backup/config.old` + export CSV | Fichiers leurres journalisés | `fichier_leurre_consulte` ×2 | `docs/preuves/T17` |
| T18 | Appel de l'API leurre `/api/v1/clients` | 401 + journalisation | 401 + `api_leurre` | `docs/preuves/T18` |
| T19 | Connexion avec les identifiants trouvés dans `config.old` | Alerte critique | `honeytoken_utilise` (critique) | `docs/preuves/T19` |
| T20 | Scan `nikto` (60 s) | Détection du balayage | `scan_detecte` : 6 744 chemins distincts en 60 s | `docs/preuves/T20` |
| T21 | Identifiants `svc-backup` (volés dans `config.old`) essayés sur le vrai Keycloak | Refus + détection | « Account is disabled » ; `LOGIN_ERROR user_disabled`, IP `10.10.10.5` | `docs/preuves/T21` |
| T22 | Collecte centralisée | Journaux de tous les conteneurs dans Loki | 8 conteneurs présents dans Loki (`label/container/values`) | `docs/preuves/T22` |
| T23 | Tableau de bord SOC après attaque rejouée | Compteurs mis à jour | Honeytokens 2, compte leurre 2, scans 1, refus PEP 0 (faux positifs exclus) | `docs/preuves/T23` |
| T24 | Alertes (attaque complète rejouée en < 5 min) | Alertes déclenchées avec IP + actions | **3 alertes en état *Firing*** (honeytoken, compte leurre, scan), IP `10.10.10.5` | `docs/preuves/T24` |
| T25 | Mot de passe d'Alice volé (hameçonnage), sans son téléphone | Accès refusé | Bloqué à l'écran du code OTP, codes faux refusés | `docs/preuves/T25` |
| T26 | 5 codes OTP faux, puis le vrai code | Verrouillage du compte | Vrai code refusé ; journal `user_temporarily_disabled` après 5 `invalid_user_credentials` | `docs/preuves/T26` |
| T27 | Supervision du bruteforce | Détection SOC | Pic d'échecs Keycloak sur le tableau de bord + alerte « échecs répétés » | `docs/preuves/T27` |

## 8. Scénarios d'attaque (laboratoire uniquement)
1. Identifiants compromis → la MFA bloque l'accès ✅ (T25 à T27)
2. Tentative de contournement des contrôles ZTNA
3. Tentative d'interception du trafic → protection TLS 1.3

## 9. Structure du dépôt
    app-finance/   Application métier fictive
    keycloak/      Configuration de l'IdP
    pomerium/      Configuration du proxy ZTNA
    honeypots/     Portail et API leurres
    monitoring/    Grafana + Loki
    certs/         Certificats (clés privées ignorées par Git)
    scripts/       Scripts de démonstration et de tests
    docs/          Diagrammes, preuves, rapport

## 10. Journal de bord
- **19/12/2026** — Mise en place du lab : VM Ubuntu 26.04, Docker, réseau ZTNA-Lab, IP fixe 10.10.10.10, Kali connectée.
- **20/12/2026** — Création du dépôt GitHub.
- **23/12/2026** — Étape 1 : application Flask en zone privée (`ztna-apps`), pare-feu ufw, fuseau Europe/Paris, tests T1 à T4 réussis.
- **23/12/2026** — Étape 2 (partie 1) : PKI du lab, Keycloak 26.8 en HTTPS (mode production), realm `securefinance`, groupes `employes`/`admins`, 3 utilisateurs, MFA TOTP obligatoire validée, anti-bruteforce, journaux d'événements.
- **25/12/2026** — Étape 2 terminée : MFA enrôlée pour les 3 comptes, client OIDC `pomerium` avec claim `groups`, secrets de Pomerium générés, test T5 réussi (seul Keycloak 8443 exposé).
- **25/12/2026** — Étape 3a : Pomerium v0.32 en PEP (HTTPS, refus par défaut, RBAC par groupes Keycloak), route `/admin` réservée aux admins, tests T6 à T9 réussis (Eve authentifiée mais refusée).
- **25/12/2026** — Étape 3b : contrôles contextuels — filtrage par IP source dans Pomerium, horaires d'accès dans l'application avec journalisation JSON ; tests T10 et T11 réussis.
- **25/12/2026** — Étape 3c : Keycloak limité à TLS 1.3, audit testssl.sh et capture Wireshark ; tests T12 à T15 réussis. **Étape 3 terminée.**
- **25/12/2026** — Étape 4a : honeypot Web + API isolé (zone DECOY), honeytoken dans `config.old`, détection comportementale des scans ; tests T16 à T20 réussis.
- **25/12/2026** — Étape 4b : compte leurre `svc-backup` (désactivé) dans Keycloak, identifiants plantés dans le honeypot ; test T21 réussi. **Étape 4 terminée.**
- **25/12/2026** — Étape 5 : collecte Alloy → Loki → Grafana, tableau de bord SOC et 3 alertes provisionnés en code, console protégée par le ZTNA ; tests T22 à T24 réussis. **Socle obligatoire complet.**
- **26/12/2026** — Étape 6 : scénario « identifiants compromis » — la MFA bloque l'attaquant, verrouillage après 5 codes faux (faiblesse de configuration corrigée), 4e alerte (bruteforce) ; tests T25 à T27 réussis. Bonus : un samedi soir, même avec mot de passe et code valides, l'accès d'un employé est refusé par le contrôle horaire (défense en profondeur).

## Démonstration
Voir [scripts/DEMO.md](scripts/DEMO.md).
