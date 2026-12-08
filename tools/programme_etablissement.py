"""Ajoute à notions.json les notions du programme fourni par Bebou (08/12/2026)
qui manquaient à l'inventaire du référentiel, et aligne la répartition par année.

Idempotent : relancer le script ne duplique rien.
Usage : python3 tools/programme_etablissement.py
"""
import json
import pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
NOTIONS = ROOT / "app/assets/content/notions.json"
PARCOURS = ROOT / "app/assets/content/parcours.json"
REF = "Programme de l'établissement (transmis par l'étudiant le 08/12/2026)"


def n(id, subject, domain, chapter, title, year, skills, formulas, prereq):
    return {"id": id, "subject": subject, "domain": domain, "chapter": chapter, "title": title, "year": year,
            "status": "Non développé", "skills": skills, "formulas": formulas, "prerequisites": prereq,
            "reference": REF, "inventoryChecked": True, "remark": "Ajouté d'après le programme de l'établissement"}


M, S = "Mathématiques", "Sciences appliquées"
NEW = [
    n("M-LA-01", M, "Transformation de Laplace", "Définition", "Transformée de Laplace : définition, transformées usuelles, linéarité", 2,
      "Calculer la transformée d'un échelon, d'une rampe, d'une exponentielle, d'un sinus ou cosinus ; utiliser la linéarité et une table",
      "L[f](p) = ∫₀^∞ f(t)e^(−pt) dt ; L[U(t)] = 1/p ; L[t] = 1/p² ; L[e^(−at)] = 1/(p + a)", ["M-CI-05", "M-FV-04"]),
    n("M-LA-02", M, "Transformation de Laplace", "Propriétés", "Dérivation, retard, théorèmes de la valeur initiale et finale", 2,
      "Transformer une dérivée avec conditions initiales ; traduire un retard ; obtenir les valeurs initiale et finale sans revenir au temporel",
      "L[f'] = pF(p) − f(0⁺) ; L[f(t − τ)U(t − τ)] = e^(−τp)F(p) ; lim f(t) (t→∞) = lim pF(p) (p→0)", ["M-LA-01"]),
    n("M-LA-03", M, "Transformation de Laplace", "Applications", "Transformée inverse, résolution d'équations différentielles, fonction de transfert", 2,
      "Décomposer en éléments simples ; retrouver l'original ; résoudre une équation différentielle linéaire ; écrire H(p) = S(p)/E(p) d'un système",
      "1/(p(1 + τp)) → 1 − e^(−t/τ) ; H(p) = K/(1 + τp)", ["M-LA-02", "M-ED-01"]),
    n("M-ST-01", M, "Statistique et estimation", "Statistique descriptive", "Statistique descriptive à une et deux variables", 1,
      "Calculer moyenne, médiane, quartiles, écart type ; tracer un nuage de points ; ajuster par moindres carrés",
      "x̄ = Σxᵢ/n ; σ² = Σ(xᵢ − x̄)²/n ; a = cov(x, y)/V(x), b = ȳ − a x̄", []),
    n("M-ST-02", M, "Statistique et estimation", "Estimation", "Estimation ponctuelle et intervalle de confiance", 2,
      "Estimer une moyenne ou une proportion à partir d'un échantillon ; construire et interpréter un intervalle de confiance à 95 %",
      "[x̄ − 1,96 s/√n ; x̄ + 1,96 s/√n] ; [f − 1,96√(f(1 − f)/n) ; f + 1,96√(f(1 − f)/n)]", ["M-ST-01", "M-P1-06"]),
    n("S-EL-16", S, "Énergie et électricité", "Régime sinusoïdal", "Réseau triphasé déséquilibré : courant de neutre, puissances", 1,
      "Calculer les courants de ligne d'un récepteur étoile déséquilibré avec neutre ; calculer le courant de neutre ; évaluer les puissances phase par phase ; rôle du neutre",
      "I_N = I₁ + I₂ + I₃ (complexes) ; P = P₁ + P₂ + P₃", ["S-EL-11", "M-NC-04"]),
    n("S-EL-17", S, "Énergie et électricité", "Régimes transitoires", "Régimes transitoires des circuits RC et RL (commutation)", 1,
      "Établir l'équation d'un circuit RC ou RL ; déterminer la constante de temps ; tracer charge et décharge ; continuité de u_C et de i_L ; surtension à l'ouverture d'un circuit inductif",
      "τ = RC ; τ = L/R ; u_C(t) = E(1 − e^(−t/τ)) ; i(t) = (E/R)e^(−t/τ)", ["S-EL-04", "M-ED-01"]),
    n("S-MO-10", S, "Énergie et électricité", "Modulation de l'énergie électrique", "Redressement commandé à thyristors", 2,
      "Décrire l'amorçage d'un thyristor ; relier angle de retard et valeur moyenne ; fonctionnement en onduleur assisté",
      "Pont complet mono : ⟨u⟩ = (2V√2/π) cos α ; tri : ⟨u⟩ = (3U√2/π) cos α", ["S-MO-03"]),
    n("S-MO-11", S, "Énergie et électricité", "Modulation de l'énergie électrique", "Onduleurs : pleine onde et MLI", 2,
      "Décrire un onduleur en pont ; tracer la tension pleine onde ; principe de la MLI ; fondamental et harmoniques",
      "Pleine onde : U = E ; fondamental U₁ = 4E/(π√2)", ["S-MO-03", "M-SF-03"]),
    n("S-MO-12", S, "Énergie et électricité", "Modulation de l'énergie électrique", "Gradateurs", 2,
      "Décrire un gradateur à angle de phase et à trains d'ondes ; calculer la puissance transmise",
      "Trains d'ondes : P = (n_on/n) P_max", ["S-MO-02"]),
    n("S-CV-07", S, "Convertisseurs électromécaniques", "Machine synchrone", "Machine synchrone : alternateur et moteur", 2,
      "Relier vitesse, fréquence et pôles ; modèle de Behn-Eschenburg ; diagramme de Fresnel ; rôle de l'excitation ; moteur synchrone à aimants",
      "n = 60f/p ; V = E − jXI ; P = 3VI cos φ", ["S-CV-01", "S-EL-09"]),
    n("S-DY-06", S, "Comportement dynamique des systèmes linéaires", "Analyse fréquentielle", "Fonction de transfert et diagramme de Bode", 2,
      "Écrire la fonction de transfert d'un premier ordre ; calculer gain en dB et phase ; tracer le diagramme asymptotique ; pulsation de coupure",
      "H(jω) = K/(1 + jωτ) ; G_dB = 20 log|H| ; ω_c = 1/τ ; −20 dB/décade", ["S-DY-01", "M-NC-04"]),
    n("S-DY-07", S, "Comportement dynamique des systèmes linéaires", "Systèmes asservis", "Stabilité et correction des systèmes asservis", 2,
      "Fonction de transfert en boucle fermée ; erreur statique ; marge de phase ; effet d'un correcteur P ou PI",
      "H_BF = H_BO/(1 + H_BO) ; ε_s = 1/(1 + K) ; marge de phase = 180° + φ(ω₀ dB)", ["S-DY-06", "S-PR-07"]),
    n("S-CH-04", S, "Énergie et chimie", "Corrosion", "Corrosion des métaux et protections", 2,
      "Interpréter la corrosion comme une oxydation ; corrosion galvanique entre deux métaux ; protections : peinture, galvanisation, anode sacrificielle, courant imposé",
      "Fe → Fe²⁺ + 2e⁻ ; le métal le plus réducteur est corrodé", ["S-CH-01"]),
]

# Notion déjà inventoriée hors programme, présente dans le programme de l'établissement.
PROMOTE = {"M-FV-X1": 2}


def main():
    data = json.loads(NOTIONS.read_text(encoding="utf-8"))
    rows = data["notions"]
    ids = {r["id"] for r in rows}
    for r in rows:
        if r["id"] in PROMOTE and r["status"] == "Hors programme":
            r["status"] = "Non développé"
            r["year"] = PROMOTE[r["id"]]
            r["reference"] = REF
            r["remark"] = "Réintégré : figure au programme de l'établissement"
    added = 0
    for new in NEW:
        if new["id"] in ids:
            continue
        # Insère après la dernière notion du même domaine (ou en fin de matière).
        pos = max((i for i, r in enumerate(rows) if r["domain"] == new["domain"]), default=None)
        if pos is None:
            pos = max(i for i, r in enumerate(rows) if r["subject"] == new["subject"])
        rows.insert(pos + 1, new)
        added += 1
    NOTIONS.write_text(json.dumps(data, ensure_ascii=False, indent=1), encoding="utf-8")

    p = json.loads(PARCOURS.read_text(encoding="utf-8"))
    p["note"] = ("Répartition par défaut des notions sans année officielle, alignée sur le programme de l'établissement "
                 "(1re : électricité, réseaux, transitoires, mécanique, thermique, rayonnement ; 2e : convertisseurs, "
                 "machines, systèmes linéaires, qualité de l'énergie, batteries, corrosion). Modifiable dans Réglages > Répartition.")
    p["defaults"]["Énergie et chimie"] = 2
    p["defaults"]["Énergie et électricité / Régimes transitoires"] = 1
    PARCOURS.write_text(json.dumps(p, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"{added} notion(s) ajoutée(s), {len(rows)} au total")


if __name__ == "__main__":
    main()
