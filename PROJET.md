# Portail Subventions 2027 — CCMVR

Espace de travail structuré pour la refonte du processus annuel de demande de subvention de fonctionnement de la **Communauté de Communes Marches du Velay Rochebaron (CCMVR)** — Pôle Enfance, Jeunesse & Solidarités — en application des nouveaux référentiels 2027.

---

## 1. Objectif du projet

Remplacer les classeurs Excel annuels (source d'incompatibilités de formules Excel 365, de saisies éclatées multi-fichiers et d'erreurs comptables) par une **application web unique, fidèle visuellement au modèle Excel existant**, hébergée sur **GitHub Pages** et adossée à une base **Supabase (serveur Europe)** :

1. **Côté Associations** : accès en 1 clic via un lien personnalisé sécurisé (ou `SIREN + code d'accès court`), pré-remplissage automatique des exercices historiques (`2024`, `2025`, identité, CA/Bureau), déclaration **multi-services dans un seul dossier par SIREN**, calculateurs intégrés (heures d'ouverture, créneaux Ados, équilibre Actif/Passif, ventilation charges par `%` optionnelle), parcours alternatif de dépôt **CERFA** pour les associations non conventionnées CAF, dépôt sécurisé du **RIB** et génération d'un récépissé PDF horodaté.
2. **Côté Contrôleur de Gestion (Admin `admin@ccmvr.fr`)** : tableau de bord temps réel, génération/export des liens de publipostage, journal de traces sur les modifications de l'historique `2024/2025`, suppression de comptes auto-créés non légitimes, **Ratios & contrôle** (dont formule officielle de trésorerie en jours de charges), **Simulateur interne des barèmes 2027** (invisible aux associations) et **Export Excel `.xlsx`** automatique (par association selon l'arborescence CCMVR + consolidé global).

---

## 2. Règles d'or & Sécurité (À RESPECTER IMPÉRATIVEMENT)

| Règle | Exigence stricte |
|---|---|
| **Repo GitHub Public** | Le code source destiné à GitHub Pages étant public, **AUCUNE clé secrète (`sb_secret_...` / `service_role`) ni aucun mot de passe** ne doit jamais être écrit dans le code JS/HTML, la documentation ou un fichier commité sur Git. |
| **Clé Supabase en front** | Seules l'URL du projet (`https://bnloivgpihtsxydjkgyc.supabase.co`) et la clé publique (`sb_publishable_...`) peuvent figurer dans le front-end. |
| **Isolation des données** | **100 % des tables** portent le préfixe `demandesub2027_` et ont le **Row Level Security (RLS)** activé. Aucune table existante de la base Supabase ne doit être supprimée, modifiée ou altérée. |
| **Accès Associations** | Les associations n'ont pas de compte Supabase Auth : elles accèdent exclusivement à leur propre dossier via des fonctions PostgreSQL `SECURITY DEFINER` contrôlant leur jeton secret (`access_token`) ou `SIREN + code_acces`. Elles ne voient **jamais** les autres associations ni les paramètres/calculs internes CCMVR. |
| **Accès Admin** | L'espace Contrôleur de Gestion est strictement réservé à l'utilisateur authentifié `admin@ccmvr.fr` via Supabase Auth (`demandesub2027_is_admin()`). |
| **Usage clé secrète (Import)** | Utilisée uniquement en local via un fichier `.env` ignoré par Git (`.gitignore`) pour le script Python d'import des dossiers 2026. Il est fortement recommandé de régénérer cette clé secrète dans Supabase après l'import initial. |
| **Données de référence intactes** | Ne jamais modifier ni écraser les fichiers originaux de `Modèles/`, `Subventions 2026/`, `logo.png` et les PDF de méthode 2027. |

---

## 3. Cartographie du projet

### Documents de cadrage et base de données (Étape 2 — Disponibles)
- [PROJET.md](PROJET.md) : document pivot, règles de sécurité, suivi d'avancement.
- [docs/01-CAHIER-DES-CHARGES.md](docs/01-CAHIER-DES-CHARGES.md) : spécifications fonctionnelles complètes (charte Excel, 8 onglets, calculateurs horaires/Ados, ventilation `%`, contrôles, espace Admin, simulateur 2027, exports).
- [docs/02-ARCHITECTURE-TECHNIQUE.md](docs/02-ARCHITECTURE-TECHNIQUE.md) : architecture GitHub Pages + Supabase, sécurité RLS/RPC/Storage, modèle de données, API publique SIREN.
- [docs/03-PLAN-REALISATION.md](docs/03-PLAN-REALISATION.md) : feuille de route étape par étape et liste des anomalies 2026 à assainir à l'import.
- [sql/01-schema-demandesub2027.sql](sql/01-schema-demandesub2027.sql) : script SQL complet et non destructif à exécuter dans Supabase (tables, index, RLS, RPC, bucket Storage privé).

### Dossiers de référence existants (Lecture seule)
- `Modèles/` : classeurs Excel 2026 (`Ouvert` et `Public`).
- `Subventions 2026/` : dossiers historiques par association (`Enfance jeunesse/`, `Solidarités/`, `récap subventions 2017-2026.xlsx`).
- `Méthode Territoriale de Financement des Services Associatifs _ Référentiel Opposable 2027 (1).pdf` : barèmes 2027 Crèches PSU / PAJE & ALSH.
- `Note associations conventionnée CAF sans fonctionnement à lheure (1).pdf` : méthode 2027 (`55 % PS + 100 % Bonus CTG`).
- `logo.png` : logo officiel CCMVR à intégrer dans l'en-tête et les exports.

### Futurs répertoires (Étapes 3 à 6)
- `scripts/` *(ignoré par Git)* : scripts Python locaux d'import (`import_2026.py`), d'archive complète avec graphiques & pièces jointes (`export_campagne_2027.py`, `Lancer_Export_2027.bat`) et `.env.example`.
- `app/` et racine `index.html` : application web statique (HTML/CSS/JS ES Modules) déployée sur GitHub Pages.

---

## 4. Suivi d'avancement des étapes

| Étape | Périmètre | Statut |
|---|---|---|
| **Étape 1** | Audit des modèles/dossiers 2026, analyse des référentiels 2027, cadrage fonctionnel & sécurité | **Terminée** |
| **Étape 2** | Rédaction des `.md` de référence et du schéma SQL complet (`demandesub2027_*`) | **Terminée** |
| **Étape 3** | Création et exécution du script Python d'import et de nettoyage des données 2026 vers Supabase | **Terminée** |
| **Étape 4** | Développement du Portail Association (8 onglets fidèles à l'Excel, calculateurs, CERFA, RIB, PDF) | **Terminée** |
| **Étape 5** | Développement de l'Espace Admin (`admin@ccmvr.fr`), Ratios officiels, Simulateur 2027 et Exports `.xlsx` | **Terminée** |
| **Étape 6** | Tests bout en bout, publication sur GitHub Pages, génération du fichier de publipostage et outil d'archive locale | **Déployée** |

---

## 5. Publication sur GitHub Pages & Prochaine action

1. Initialisez un dépôt GitHub **public** et poussez l'ensemble du projet (le fichier `.gitignore` protège automatiquement `scripts/.env`, `scripts/publipostage_2027.csv` et `scripts/preview_import_2026.json`).
2. Dans **GitHub → Settings → Pages**, activez GitHub Pages sur la branche principale à la racine (`/`) : le fichier `index.html` redirige automatiquement vers `./app/` en conservant le paramètre `?t=<token>`.
3. Connectez-vous sur `#admin` avec `admin@ccmvr.fr` pour générer à tout moment le CSV de publipostage contenant la vraie URL GitHub Pages définitive (`Export Publipostage CSV`), et testez les exports `.xlsx`.
4. Par bonne pratique de sécurité, pensez à régénérer votre clé secrète (`sb_secret_...`) dans Supabase si vous n'avez plus besoin de relancer `scripts/import_2026.py`.
