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
- [ ] Étape 3 — Pomerium : PEP, refus par défaut, RBAC, contexte, TLS 1.3
- [ ] Étape 4 — Honeypots (portail, API, leurres)
- [ ] Étape 5 — Logs et alertes (Grafana + Loki)
- [ ] Étape 6 — Tests et scénarios d'attaque
- [ ] Étape 7 — Rapport, diagrammes, démo

## 3. Architecture
*(diagramme à venir dans `docs/diagrammes/`)*

### Plan d'adressage
| Machine  | Interface         | IP             | Rôle                           |
|----------|-------------------|----------------|--------------------------------|
| ztna-lab | enp0s3 (NAT)      | 10.0.2.15      | Internet + administration SSH  |
| ztna-lab | enp0s8 (ZTNA-Lab) | 10.10.10.10/24 | Point d'entrée de l'entreprise (Keycloak :8443) |
| Kali     | eth1 (ZTNA-Lab)   | 10.10.10.5     | Télétravailleur / attaquant    |

### Zones et flux
| Zone | Réseau Docker | Composants | Exposition |
|------|---------------|------------|------------|
| EDGE | `ztna-edge` | Pomerium *(étape 3)* | Seul point d'entrée prévu : `10.10.10.10:443` |
| APPS | `ztna-apps` (`internal: true`) | `app-finance` :5000 | Aucun port publié, aucun accès Internet |
| IDENTITY | `ztna-identity` (`internal: true`) | PostgreSQL 17 (base Keycloak) | Invisible, joignable uniquement par Keycloak |
| EDGE (IdP) | `ztna-edge` | Keycloak 26.8 (alias `auth.ztna.lab`) | `10.10.10.10:8443`, HTTPS uniquement |
| Hôte | pare-feu `ufw` | SSH d'administration | `22/tcp` uniquement sur `enp0s3` (NAT) |

**Flux autorisés**
- Kali → `10.10.10.10:443` → Pomerium *(étape 3)*
- Pomerium → `app-finance:5000` via `ztna-apps`
- Kali → `https://auth.ztna.lab:8443` → Keycloak (redirection OIDC, certificat signé par la CA du lab)
- Keycloak → `keycloak-db:5432` via `ztna-identity`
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
| Proxy ZTNA / TLS   | Pomerium *(étape 3)*                   |
| Application métier | Flask 3.1 + Gunicorn (non-root)        |
| Honeypots          | Flask + Canarytokens *(étape 4)*       |
| Logs / alertes     | Grafana + Loki *(étape 5)*             |
| Tests              | curl, testssl.sh, Wireshark, OWASP ZAP |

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

Tous les comptes ont la MFA TOTP obligatoire (*Configure OTP* en action par défaut).
Protection anti-bruteforce : verrouillage temporaire après 5 échecs. Journaux d'événements utilisateurs et admin activés.

**Client OIDC `pomerium`** : client confidentiel (Authorization Code flow uniquement), redirection `https://authenticate.ztna.lab/oauth2/callback`, groupes transmis dans le claim `groups`. Son secret est stocké dans `.env` (non versionné).

## 7. Tests et preuves
| # | Test | Résultat attendu | Résultat observé | Preuve |
|---|------|------------------|------------------|--------|
| T1 | Accès direct à l'app depuis l'hôte (`curl localhost:5000`) | Connexion refusée | `Could not connect to server` | `docs/preuves/T1` |
| T2 | Accès depuis la zone APPS (conteneur sur `ztna-apps`) | Application fonctionnelle | `{"status":"ok"}` + 4 clients | `docs/preuves/T2` |
| T3 | Scan `nmap -p-` depuis Kali (avant ufw) | Port 5000 invisible | Seul `22/tcp` ouvert | `docs/preuves/T3` |
| T4 | Scan `nmap -p-` depuis Kali (après ufw) | Aucun port ouvert | 65535 ports *filtered* | `docs/preuves/T4` |
| T5 | Scan `nmap -p-` depuis Kali (Keycloak en ligne) | Seul 8443 ouvert | Seul `8443/tcp` ouvert, 65534 ports *filtered* | `docs/preuves/T5` |
| 6 | | | | |

## 8. Scénarios d'attaque (laboratoire uniquement)
1. Identifiants compromis → la MFA bloque l'accès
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
