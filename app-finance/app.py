"""SecureFinance - Application métier fictive (projet ZTNA, données 100 % fictives)."""
import json
import os
from datetime import datetime
from zoneinfo import ZoneInfo
from flask import Flask, request, jsonify, render_template_string

app = Flask(__name__)
app.json.ensure_ascii = False

CLIENTS = [
    {"id": 1, "nom": "Atelier Lumen SARL",    "conseiller": "C. Morel",  "encours": 1250000, "risque": "Modéré"},
    {"id": 2, "nom": "Famille Varenne",       "conseiller": "C. Morel",  "encours": 830000,  "risque": "Faible"},
    {"id": 3, "nom": "Boréal Logistique SAS", "conseiller": "N. Garnier","encours": 4200000, "risque": "Élevé"},
    {"id": 4, "nom": "Cabinet Ostrea",        "conseiller": "N. Garnier","encours": 560000,  "risque": "Faible"},
]

PAGE = """<!doctype html>
<html lang="fr"><head><meta charset="utf-8"><title>SecureFinance - Portefeuille clients</title>
<style>
 body{font-family:system-ui,sans-serif;margin:2rem;background:#f5f7fa;color:#1f2937}
 .bandeau{background:#0f3d5e;color:#fff;padding:.8rem 1rem;border-radius:6px}
 .id{background:#fff;border:1px solid #d1d5db;padding:.8rem 1rem;border-radius:6px;margin:1rem 0}
 table{border-collapse:collapse;width:100%;background:#fff}
 th,td{border:1px solid #d1d5db;padding:.5rem;text-align:left} th{background:#e5e7eb}
 .note{font-size:.85rem;color:#6b7280}
</style></head><body>
<div class="bandeau"><strong>SecureFinance</strong> - Application interne : accès uniquement via la passerelle ZTNA</div>
<div class="id">Utilisateur : <strong>{{ user }}</strong> &nbsp;|&nbsp; Groupes : <strong>{{ groups or "aucun" }}</strong>
 &nbsp;|&nbsp; Heure serveur : {{ now }}</div>
<h2>Portefeuille clients</h2>
<table><tr><th>#</th><th>Client</th><th>Conseiller</th><th>Encours (EUR)</th><th>Risque</th></tr>
{% for c in clients %}<tr><td>{{ c.id }}</td><td>{{ c.nom }}</td><td>{{ c.conseiller }}</td>
<td>{{ "{:,}".format(c.encours).replace(",", " ") }}</td><td>{{ c.risque }}</td></tr>{% endfor %}
</table>
<p class="note">Données entièrement fictives - projet pédagogique M2 SYRIUS.</p>
</body></html>"""


def identite():
    """Identité injectée par le proxy ZTNA (Pomerium) - étape 3."""
    user = request.headers.get("X-Pomerium-Claim-Email", "anonyme")
    groups = request.headers.get("X-Pomerium-Claim-Groups", "")
    return user, groups


@app.route("/")
def index():
    user, groups = identite()
    return render_template_string(PAGE, user=user, groups=groups, clients=CLIENTS,
                                  now=datetime.now(TZ).strftime("%d/%m/%Y %H:%M:%S"))


@app.route("/api/clients")
def api_clients():
    user, _ = identite()
    return jsonify({"demandeur": user, "clients": CLIENTS})


@app.route("/health")
def health():
    return jsonify({"status": "ok"})


@app.route("/admin")
def admin():
    user, groups = identite()
    return render_template_string(
        "<h1>SecureFinance - Administration</h1>"
        "<p>Connecté : <strong>{{ u }}</strong> (groupes : {{ g }})</p>"
        "<p>Zone réservée au groupe <code>admins</code>.</p>", u=user, g=groups)


# ---------- Contrôle contextuel : horaires d'accès (défense en profondeur) ----------
TZ = ZoneInfo("Europe/Paris")
HEURE_DEBUT = int(os.environ.get("HEURE_DEBUT", "8"))
HEURE_FIN = int(os.environ.get("HEURE_FIN", "20"))
JOURS_OUVRES = range(0, 5)  # du lundi (0) au vendredi (4)

PAGE_HORAIRE = """<!doctype html><html lang="fr"><head><meta charset="utf-8"><title>Accès refusé</title></head>
<body style="font-family:system-ui,sans-serif;margin:2rem">
<h1>403 - Accès refusé hors horaires</h1>
<p>Utilisateur : <strong>{{ user }}</strong></p>
<p>L'application est accessible aux employés du lundi au vendredi, de {{ debut }}h à {{ fin }}h (heure de Paris).</p>
<p>Heure actuelle : {{ now }}</p></body></html>"""


def journal(evenement, **champs):
    """Événement de sécurité en JSON sur la sortie standard (collecté à l'étape 5)."""
    print(json.dumps({"source": "app-finance", "evenement": evenement, **champs},
                     ensure_ascii=False), flush=True)


@app.before_request
def controle_horaire():
    if request.path == "/health":
        return None
    user, groups = identite()
    liste_groupes = [g.strip() for g in groups.split(",") if g.strip()]
    maintenant = datetime.now(TZ)
    if "admins" in liste_groupes:
        return None  # les administrateurs (astreinte) ne sont pas soumis aux horaires
    dans_horaires = (maintenant.weekday() in JOURS_OUVRES
                     and HEURE_DEBUT <= maintenant.hour < HEURE_FIN)
    if not dans_horaires:
        journal("acces_refuse_horaire", utilisateur=user, groupes=liste_groupes,
                chemin=request.path, heure=maintenant.isoformat(timespec="seconds"),
                ip=request.headers.get("X-Forwarded-For", request.remote_addr))
        return render_template_string(PAGE_HORAIRE, user=user, debut=HEURE_DEBUT, fin=HEURE_FIN,
                                      now=maintenant.strftime("%d/%m/%Y %H:%M:%S")), 403
    return None
