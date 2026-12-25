"""Honeypot SecureFinance : faux portail « Admin Finance » + fausse API.
Projet pédagogique ZTNA (M2 SYRIUS) - toutes les données sont FICTIVES.
Toute requête reçue ici est suspecte par nature : aucun utilisateur légitime n'y vient."""
import json
import time
from collections import defaultdict, deque
from datetime import datetime
from zoneinfo import ZoneInfo

from flask import Flask, Response, jsonify, render_template_string, request

app = Flask(__name__)
app.json.ensure_ascii = False
TZ = ZoneInfo("Europe/Paris")

# Détection de balayage automatisé : SCAN_SEUIL chemins distincts en SCAN_FENETRE_S secondes
SCAN_FENETRE_S = 60
SCAN_SEUIL = 15
OUTILS_CONNUS = ("nmap", "nikto", "sqlmap", "gobuster", "dirb", "ffuf", "wfuzz", "feroxbuster",
                 "masscan", "zgrab", "nuclei", "hydra", "whatweb", "python-requests", "curl", "wget")

# Honeytoken : faux identifiants volontairement « oubliés » dans /backup/config.old
HONEYTOKEN_UTILISATEUR = "admin.finance"
HONEYTOKEN_MOT_DE_PASSE = "Fin@nce-Backup-2025!"

historique = defaultdict(deque)   # ip -> [(horodatage, chemin)]
dernier_signalement = {}          # ip -> horodatage de la dernière alerte de scan


def ip_client():
    return request.headers.get("X-Forwarded-For", request.remote_addr or "").split(",")[0].strip()


def journal(evenement, gravite, **champs):
    """Événement de sécurité en JSON sur la sortie standard (collecté à l'étape 5)."""
    print(json.dumps({
        "source": "honeypot", "evenement": evenement, "gravite": gravite,
        "heure": datetime.now(TZ).isoformat(timespec="seconds"),
        "ip": ip_client(), "methode": request.method, "chemin": request.path,
        "user_agent": request.headers.get("User-Agent", ""), **champs,
    }, ensure_ascii=False), flush=True)


@app.before_request
def surveiller():
    ip, maintenant = ip_client(), time.time()
    h = historique[ip]
    h.append((maintenant, request.path))
    while h and maintenant - h[0][0] > SCAN_FENETRE_S:
        h.popleft()
    ua = request.headers.get("User-Agent", "").lower()
    outil = next((o for o in OUTILS_CONNUS if o in ua), None)
    journal("requete_leurre", "moyenne", outil_detecte=outil)
    distincts = len({chemin for _, chemin in h})
    if distincts >= SCAN_SEUIL and maintenant - dernier_signalement.get(ip, 0) > SCAN_FENETRE_S:
        dernier_signalement[ip] = maintenant
        journal("scan_detecte", "haute", chemins_distincts=distincts,
                fenetre_s=SCAN_FENETRE_S, outil_detecte=outil)


PAGE_LOGIN = """<!doctype html><html lang="fr"><head><meta charset="utf-8">
<title>SecureFinance - Console Admin Finance</title>
<style>body{font-family:system-ui,sans-serif;background:#eef1f5;display:flex;justify-content:center;padding-top:8vh}
.carte{background:#fff;padding:2rem;border-radius:8px;width:340px;box-shadow:0 2px 8px #0002}
h1{font-size:1.2rem;color:#0f3d5e}input{width:100%;padding:.5rem;margin:.3rem 0 1rem;box-sizing:border-box}
button{width:100%;padding:.6rem;background:#0f3d5e;color:#fff;border:0;border-radius:4px}
.err{color:#b91c1c}.pied{font-size:.75rem;color:#6b7280;margin-top:1rem}</style></head><body>
<div class="carte"><h1>SecureFinance<br>Console Admin Finance</h1>
{% if erreur %}<p class="err">{{ erreur }}</p>{% endif %}
<form method="post" action="/login">
<label>Identifiant</label><input name="username" autocomplete="off">
<label>Mot de passe</label><input name="password" type="password">
<button type="submit">Se connecter</button></form>
<p class="pied">Version 2.3.1 (legacy) - accès réservé à la direction financière</p></div></body></html>"""

CONFIG_OLD = """# config.old - sauvegarde du 14/03/2025 (NE PAS PUBLIER)
APP_ENV=production
DB_HOST=db-finance.interne
DB_USER=finance_app
ADMIN_USER=admin.finance
ADMIN_PASSWORD=Fin@nce-Backup-2025!
# Compte de service SSO pour les sauvegardes nocturnes
SSO_URL=https://auth.ztna.lab:8443/realms/securefinance/account
BACKUP_SSO_USER=svc-backup
BACKUP_SSO_PASSWORD=Backup-Svc#2025
"""

CLIENTS_CSV = "id;client;iban;encours_eur\n" + "".join(
    f"{i};Client fictif {i:03d};FR76 0000 0000 0000 0000 0000 {i:03d};{i * 125000}\n"
    for i in range(1, 21))


@app.get("/")
def accueil():
    return render_template_string(PAGE_LOGIN, erreur=None)


@app.route("/login", methods=["GET", "POST"])
def login():
    if request.method == "GET":
        return render_template_string(PAGE_LOGIN, erreur=None)
    utilisateur = request.form.get("username", "")
    mot_de_passe = request.form.get("password", "")
    if utilisateur == HONEYTOKEN_UTILISATEUR and mot_de_passe == HONEYTOKEN_MOT_DE_PASSE:
        journal("honeytoken_utilise", "critique", utilisateur=utilisateur,
                detail="identifiants issus de /backup/config.old")
    else:
        journal("tentative_connexion_leurre", "haute", utilisateur=utilisateur,
                longueur_mot_de_passe=len(mot_de_passe))
    time.sleep(1)  # ralentit le bruteforce
    return render_template_string(PAGE_LOGIN, erreur="Identifiant ou mot de passe incorrect."), 401


@app.get("/robots.txt")
def robots():
    return Response("User-agent: *\nDisallow: /backup/\nDisallow: /export/\nDisallow: /api/v1/\n",
                    mimetype="text/plain")


@app.get("/backup/config.old")
def config_old():
    journal("fichier_leurre_consulte", "haute", fichier="backup/config.old")
    return Response(CONFIG_OLD, mimetype="text/plain")


@app.get("/export/clients_2026.csv")
def export_clients():
    journal("fichier_leurre_consulte", "haute", fichier="export/clients_2026.csv")
    return Response(CLIENTS_CSV, mimetype="text/csv",
                    headers={"Content-Disposition": "attachment; filename=clients_2026.csv"})


@app.get("/api/v1/health")
def api_health():
    return jsonify({"status": "ok", "service": "finance-api", "version": "2.3.1"})


@app.route("/api/v1/<path:ressource>", methods=["GET", "POST", "PUT", "DELETE"])
def api_leurre(ressource):
    journal("api_leurre", "haute", ressource=ressource)
    return jsonify({"error": "unauthorized", "message": "Bearer token manquant ou invalide"}), 401


@app.errorhandler(404)
def introuvable(_):
    return jsonify({"error": "not_found"}), 404
