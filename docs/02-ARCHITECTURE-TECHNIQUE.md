# 02 — Architecture Technique & Sécurité

## 1. Vue d'ensemble de la stack

| Couche | Choix technique | Justification |
|---|---|---|
| **Hébergement Front-End** | **GitHub Pages** (dépôt public gratuit) | 100 % gratuit, disponible en HTTPS natif, aucun serveur applicatif à administrer. |
| **Front-End** | **HTML5 + CSS3 + JavaScript ES Modules** (Vanilla JS structuré par modules) | Zéro build Node/Webpack obligatoire pour modifier un libellé ou une couleur ; très réactif, maintenable directement et 100 % compatible GitHub Pages. |
| **Librairies front (CDN ESM/UMD épinglés)** | `@supabase/supabase-js@2` + `ExcelJS` | Client officiel Supabase + génération d'exports `.xlsx` stylés avec couleurs, formules et onglets multiples côté navigateur. |
| **Impression / Récépissé PDF** | CSS `@media print` dédié | Génère instantanément un récapitulatif horodaté propre imprimable/enregistrable en PDF sans dépendance lourde. |
| **Base de données & Auth Admin** | **Supabase PostgreSQL (UE)** — projet `bnloivgpihtsxydjkgyc` | Tables isolées sous préfixe `demandesub2027_*`, RLS strict, RPC `SECURITY DEFINER`, Auth réservé à `admin@ccmvr.fr`. |
| **Stockage pièces jointes** | **Supabase Storage** — bucket privé `demandesub2027_docs` | Dépôt sécurisé des RIB / CERFA (max 3 Mo/fichier, PDF/JPG/PNG). |
| **Enrichissement SIREN** | API publique `https://recherche-entreprises.api.gouv.fr/search` | Gratuite, sans clé API, utilisée pour l'auto-complétion des nouvelles associations. |
| **Script d'import historique** | **Python 3** (`openpyxl` + `requests` / `supabase`) | Exécuté uniquement en local depuis le poste du contrôleur de gestion pour migrer `Subventions 2026/`. |

---

## 2. Sécurité (Dépôt Public + Base Existante)

### 2.1 Gestion stricte des clés API
- **Front-end public (`app/js/config.js`)** : ne contient **QUE** :
  - `SUPABASE_URL = "https://bnloivgpihtsxydjkgyc.supabase.co"`
  - `SUPABASE_PUBLISHABLE_KEY = "sb_publishable_fbKnhaRTGyEX-5efiKHpuQ_PngXFvvt"`
- **Interdiction absolue** : la clé secrète (`sb_secret_...`) ne doit **jamais** être écrite dans un fichier HTML, JS, SQL ou Markdown poussé sur GitHub.
- **Usage local uniquement** : le script Python d'import lit `SUPABASE_SECRET_KEY` depuis un fichier `.env` local exclu par `.gitignore` (et il est recommandé de régénérer cette clé secrète dans le tableau de bord Supabase après l'import initial).

### 2.2 Isolation sur une base Supabase déjà existante
- Toutes les tables, fonctions, index, triggers, politiques RLS et le bucket de stockage portent exclusivement le préfixe **`demandesub2027_`** (`demandesub2027_docs` pour le bucket).
- Le script [sql/01-schema-demandesub2027.sql](../sql/01-schema-demandesub2027.sql) n'exécute **aucun `DROP TABLE`** ni **`ALTER TABLE`** sur aucune table existante.

### 2.3 Protection par Row Level Security (RLS) & Fonctions RPC
- **100 % des 8 tables `demandesub2027_*`** ont `ALTER TABLE ... ENABLE ROW LEVEL SECURITY`.
- **Aucune politique `SELECT`/`INSERT`/`UPDATE`/`DELETE` directe n'est accordée au rôle `anon`** sur les tables. Si quelqu'un interroge l'API REST Supabase directement avec la clé publique, il reçoit `0` ligne.
- **Accès Admin (`admin@ccmvr.fr`)** :
  - Helper SQL :
    ```sql
    auth.role() = 'authenticated'
    AND lower(coalesce(auth.jwt() ->> 'email', '')) = 'admin@ccmvr.fr'
    ```
  - L'utilisateur `admin@ccmvr.fr` connecté via Supabase Auth dispose d'un accès complet aux 8 tables `demandesub2027_*` et à la suppression d'associations.
- **Accès Associations (via RPC `SECURITY DEFINER`)** :
  - Les associations ne créent pas de compte Supabase Auth : elles s'authentifient soit par leur **jeton URL unique** (`access_token` aléatoire de 48 caractères hexadécimaux généré par `gen_random_bytes(24)`), soit par couple **`SIREN + code_acces`**.
  - Toutes les fonctions RPC utilisent `SECURITY DEFINER` + `SET search_path = public, pg_temp`.
  - La fonction `demandesub2027_get_dossier(p_token)` **exclut explicitement** les colonnes internes `admin_notes` et `admin_simulation_params`.
  - Les fonctions d'écriture (`save_dossier`, `submit_dossier`, `register_document`) refusent toute modification dès que `statut IN ('soumis', 'valide')`.

### 2.4 Stratégie Storage Privé (`demandesub2027_docs`)
- Bucket créé en mode **`public = false`**, taille max **`3145728` octets (3 Mo)**, MIME autorisés : `application/pdf`, `image/jpeg`, `image/png`.
- Convention de chemin imposée par RLS : `<access_token>/<dossier_id>/<doc_type>_<timestamp>_<nom_fichier_sanitise>`.
- **Politiques Storage (`storage.objects`)** :
  - `demandesub2027_storage_anon_insert` : autorise `INSERT` au rôle `anon` **uniquement** si `bucket_id = 'demandesub2027_docs'` et si le 1er segment du chemin (`(storage.foldername(name))[1]`) correspond à un `access_token` valide d'un dossier encore modifiable (`demandesub2027_is_valid_upload_token(token)`). Aucun listing ni lecture possible par un tiers !
  - `demandesub2027_storage_admin_select` & `demandesub2027_storage_admin_delete` : réservés exclusivement à `demandesub2027_is_admin()` (`admin@ccmvr.fr`). L'Admin télécharge les pièces via `supabase.storage.from('demandesub2027_docs').createSignedUrl(path, 120)`.

---

## 3. Modèle de Données Relationnel (8 Tables)

```
demandesub2027_associations (1) ──< (N) demandesub2027_dossiers (1 par SIREN & campagne 2027)
                                           │
                                           ├──< (N) demandesub2027_services (client_key stable, type, details_2026/2027, cle_%)
                                           │         │
                                           │         ├──< (N) demandesub2027_charges (service_id nullable)
                                           │         └──< (N) demandesub2027_recettes (service_id nullable)
                                           │
                                           ├──< (N) demandesub2027_bilan (années 2024, 2025, 2026)
                                           ├──< (N) demandesub2027_historique_modifs (traces sur 2024/2025)
                                           └──< (N) demandesub2027_documents (métadonnées Storage RIB/CERFA/PJ)
```

### Détail des choix de modélisation
- **Charges & Recettes (`service_id NULL` vs `NOT NULL`)** :
  - `service_id IS NULL` représente les montants **Global Association (bleu foncé)** pour l'année `2024`, `2025`, `2026` ou `2027`.
  - `service_id = <uuid>` représente les montants propres à un **Service (bleu clair)**.
  - Deux index uniques partiels (`WHERE service_id IS NULL` et `WHERE service_id IS NOT NULL`) garantissent l'unicité stricte sans ambiguïté sur `NULL` en SQL.
- **Mapping stable `client_key` sur `demandesub2027_services`** :
  - Lorsqu'une association coche un nouveau service et remplit immédiatement ses `Charges` ou `Recettes` avant d'enregistrer, le front attribue un `client_key` unique (ex. UUID côté client).
  - La RPC `demandesub2027_save_dossier` résout ou crée les `services` avec leur `client_key`, puis associe automatiquement chaque ligne `charges`/`recettes` au `service_id` correspondant dans une transaction PostgreSQL atomique.
- **Indicateurs de `Détails` en JSONB structuré (`details_2026` / `details_2027`)** :
  - Permet de stocker proprement les champs spécifiques à chaque catégorie (créneaux Ados hétérogènes en tableau JSON, horaires Matin/Midi/Soir, PS/CTG CAF, handicap, navette, ETP) sans multiplier les colonnes `NULL` sur les autres catégories.

---

## 4. Catalogue des Fonctions RPC SQL

| Fonction | Rôle appelant | Rôle fonctionnel |
|---|---|---|
| `demandesub2027_is_admin()` | Interne / RLS | Vérifie `authenticated` + email exact `admin@ccmvr.fr`. |
| `demandesub2027_is_valid_upload_token(p_token)` | Interne / Storage RLS | Vérifie qu'un token correspond à un dossier 2027 non verrouillé (`statut IN ('non_commence','brouillon','a_corriger')`). |
| `demandesub2027_auth_by_code(p_siren, p_code)` | `anon, authenticated` | Nettoie le SIREN (9 chiffres), vérifie `code_acces` (insensible à la casse/tirets) et retourne `{access_token, nom, siren}` ou erreur générique. |
| `demandesub2027_register_new_asso(p_siren, p_siret, p_nom, p_email, p_commune, p_parcours)` | `anon, authenticated` | Crée une nouvelle association (`created_by_self=true, is_verified=false`) + dossier 2027 si le SIREN n'existe pas encore ; rejette si déjà existant. Retourne `{access_token, code_acces, dossier_id}`. |
| `demandesub2027_get_dossier(p_token)` | `anon, authenticated` | Retourne le JSON complet du dossier (association, dossier hors champs admin, services, charges, recettes, bilan, documents, historique_modifs). |
| `demandesub2027_save_dossier(p_token, p_payload)` | `anon, authenticated` | Sauvegarde atomique complète (identité asso, dossier, sync services par `client_key`, upsert charges/recettes/bilan, insertion des `historique_modifs` sur 2024/2025). Refuse si verrouillé. Passe `non_commence` → `brouillon`. |
| `demandesub2027_submit_dossier(p_token, p_payload)` | `anon, authenticated` | Appelle `save_dossier` puis passe le statut à `soumis` avec `submitted_at = now()` après vérifications serveur minimales (nom, SIREN, email, déclarant, au moins 1 service ou CERFA). |
| `demandesub2027_register_document(p_token, p_doc_type, p_storage_path, p_file_name, p_mime_type, p_size_bytes)` | `anon, authenticated` | Enregistre les métadonnées d'un fichier fraîchement uploadé dans `demandesub2027_docs/<token>/...`. |
| `demandesub2027_delete_association_admin(p_association_id)` | `authenticated` (`admin@ccmvr.fr`) | Vérifie `demandesub2027_is_admin()`, renvoie les `storage_path` associés et supprime l'association (cascade sur dossier, services, chiffres, documents). |

---

## 5. Arborescence Cible du Code Applicatif (Étapes 3 à 6)

```text
Support subvention 2027/
├── PROJET.md
├── docs/
│   ├── 01-CAHIER-DES-CHARGES.md
│   ├── 02-ARCHITECTURE-TECHNIQUE.md
│   └── 03-PLAN-REALISATION.md
├── sql/
│   └── 01-schema-demandesub2027.sql
├── scripts/                          # (Étape 3 - local uniquement)
│   ├── .env.example
│   ├── import_2026.py
│   └── rapport_anomalies_2026.md
└── app/                              # (Étapes 4-6 - publié sur GitHub Pages)
    ├── index.html                    # Portail Association + entrée Admin
    ├── assets/
    │   └── logo.png                  # Copie de logo.png
    ├── css/
    │   ├── theme-excel.css           # Charte fidèle Excel + identité CCMVR
    │   └── print.css                 # Mise en page récépissé PDF
    └── js/
        ├── config.js                 # URL Supabase + clé publishable uniquement
        ├── supabase-client.js        # Appels RPC & Auth Admin
        ├── state.js                  # État réactif du dossier + auto-save
        ├── calcul-heures.js          # Calculateurs horaires + Ados multi-créneaux
        ├── calcul-compta.js          # Totaux, évolutions %, clé %, équilibre bilan
        ├── validation.js             # Règles bloquantes vs alertes orange
        ├── tabs/
        │   ├── notice.js
        │   ├── identite.js
        │   ├── services.js
        │   ├── details.js
        │   ├── charges.js
        │   ├── recettes.js
        │   ├── bilan.js
        │   └── declaration.js
        └── admin/
            ├── admin-dashboard.js    # Suivi, publipostage, réouverture, suppression
            ├── ratios-officiels.js   # Formule officielle trésorerie & ratios
            ├── simulateur-2027.js    # Barèmes 2027 (Crèches, ALSH, CAF sans heure)
            └── export-excel.js       # Export ExcelJS individuel & consolidé
```
