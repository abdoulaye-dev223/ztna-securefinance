"""SecureFinance - Application métier fictive (projet ZTNA, données 100 % fictives)."""
from datetime import datetime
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
                                  now=datetime.now().strftime("%d/%m/%Y %H:%M:%S"))


@app.route("/api/clients")
def api_clients():
    user, _ = identite()
    return jsonify({"demandeur": user, "clients": CLIENTS})


@app.route("/health")
def health():
    return jsonify({"status": "ok"})
