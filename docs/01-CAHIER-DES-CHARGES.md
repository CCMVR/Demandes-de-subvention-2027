# 01 — Cahier des Charges Fonctionnel (Campagne Subventions 2027 — CCMVR)

## 1. Contexte & Objectifs

La **Communauté de Communes Marches du Velay Rochebaron (CCMVR)** instruit chaque année les demandes de subvention de fonctionnement des associations des secteurs **Enfance, Jeunesse et Solidarités** (environ 25 à 35 dossiers principaux, dont plusieurs associations multi-services).

Le présent cahier des charges définit le remplacement des classeurs Excel annuels par une application web unique :
- **Zéro problème de compatibilité** (fin des formules Excel 365 `FILTER` / `XLOOKUP` incompatibles avec d'anciennes versions d'Excel ou LibreOffice).
- **Un seul dossier unique par SIREN** regroupant tous les services de l'association, supprimant les doublons de comptes globaux et les erreurs de somme.
- **Pré-remplissage maximal** de l'identité, des instances (CA/Bureau) et des données financières `2024` et `2025`.
- **Fidélité visuelle immédiate** à l'Excel existant pour rassurer les bénévoles et directions associatives.
- **Intégration native des données nécessaires aux référentiels 2027** sans jamais exposer les formules ni les montants calculés côté association.

---

## 2. Charte Visuelle & Ergonomie (Fidélité Excel + Identité CCMVR)

L'interface reproduit exactement la grammaire visuelle du classeur Excel 2026, enrichie d'une ergonomie web fluide (sauvegarde automatique en brouillon, infobulles, barre d'onglets séquentielle) :

| Élément visuel | Code couleur | Usage exact dans l'application |
|---|---|---|
| **En-tête institutionnel** | Blanc + `#3D3566` (Violet/Bleu CCMVR), `#A9B617`, `#DF8207`, `#D61F47` | Bannière sobre intégrant `logo.png` en haut à gauche + rappel du dossier actif (`Nom asso • SIREN • Statut`). |
| **Cellules saisissables (vide → rempli)** | **Orange clair** `#FCE4D6` → **Vert clair** `#E2EFDA` (bordure `#A9D08E`, en-tête `#C6E0B4`) | Toute case à remplir apparaît en **orange clair** tant qu'elle est vide, puis bascule automatiquement en **vert clair** dès qu'elle est complétée (y compris avec la valeur `0`). |
| **Lignes Global Association** | **Bleu foncé / moyen** `#8EA9DB` / `#4472C4` (texte foncé ou blanc selon contraste) | Postes `Tous services` (périmètre global de toute la structure associative) dans `Charges` et `Recettes`, et sous-totaux globaux. |
| **Lignes & sous-onglets Service** | **Bleu clair** `#D9E1F2` (bordure `#8EA9DB`) | Sous-onglets dédiés à chaque service coché + colonnes d'en-tête et lignes analytiques par service. |
| **Historique pré-rempli & Calculs** | **Gris** `#EDEDED` / `#D9D9D9` | Colonnes historiques `2025` et `2024` (pré-remplies, modifiables uniquement via action explicite tracée), colonnes `Évolution %` et totaux calculés automatiquement (`Autres`, `Sous-total`, `Résultat`). |
| **Alertes & Passif Bilan** | **Jaune pâle** `#FFF2CC` (bordure `#F4B084`) | Bandeaux de consigne ou d'alerte non bloquante + colonne verticale `PASSIF` du Bilan comptable. |
| **Onglet `Notice`** | Bleu vif `#00B0F0` (repère d'accueil) | Premier onglet de la barre, suivi des 7 onglets vert pâle. |

---

## 3. Accès, Authentification & Parcours d'Entrée

### 3.1 Principe d'unicité par SIREN
- **1 dossier unique par personne morale (SIREN à 9 chiffres)** par campagne annuelle (`2027`).
- Les associations multi-établissements ou multi-interlocuteurs partageant le même SIREN (ex. Familles Rurales Bas-en-Basset : *Arc en jeux* + *RPE La Farandole*) partagent le même dossier global (identité, bilan, charges/recettes globales) et saisissent chacun leurs services dans un même espace.

### 3.2 Trois modes d'entrée sur la page d'accueil
1. **Lien personnalisé direct (`?t=<jeton_unique>`)** envoyé par mail par la CCMVR : ouverture directe et immédiate sur l'onglet `Notice` avec l'ensemble des données historiques pré-remplies.
2. **Connexion manuelle par code** : saisie du **SIREN (9 chiffres)** + **Code d'accès court** (ex. 8 caractères alphanumériques type `K7P9-M2XQ`), utile si le lien a été perdu ou transféré entre membres du bureau.
3. **Nouvelle association (`Première demande / Je n'ai pas de code`)** :
   - Saisie du **SIREN (9 chiffres)** ou **SIRET (14 chiffres)**.
   - Vérification immédiate en base : **si le SIREN existe déjà**, la création est **refusée** avec un message invitant à saisir son code d'accès ou contacter `mjacquiot@marchesduvelayrochebaron.fr` (protection anti-usurpation).
   - Interrogation automatique de l'API officielle gratuite `https://recherche-entreprises.api.gouv.fr/search?q=<siren>` pour pré-remplir le nom officiel et la commune (avec saisie manuelle possible si API indisponible).
   - Choix du **parcours** (voir § 3.3), création du dossier marqué `created_by_self = true, is_verified = false`, et affichage unique du **lien direct + code d'accès** à noter/copier.
   - Côté Admin (`admin@ccmvr.fr`), toute fiche auto-créée est signalée par un badge **"À vérifier"** et peut être **supprimée en 1 clic** s'il s'agit d'une création abusive ou non légitime.

### 3.3 Choix de parcours dès l'accueil (Associations non conventionnées CAF)
Une bannière claire propose deux options aux associations hors conventionnement CAF :
- **Parcours 1 — Formulaire en ligne CCMVR** *(par défaut pour toutes les associations courantes / conventionnées CAF)* : les 8 onglets complets ci-dessous.
- **Parcours 2 — Dépôt CERFA 12156\*06 (Associations non conventionnées CAF)** : écran simplifié permettant de saisir l'identité minimale (`Nom`, `SIREN`, `Email`, `Déclarant`, `Montant demandé`), de déposer le **CERFA PDF** et le **RIB** (ou d'indiquer l'envoi par mail), et de valider la soumission.

---

## 4. Spécification Détaillée des 8 Onglets (Portail Association)

La barre d'onglets respecte strictement l'ordre du classeur 2026 :
`1. Notice` → `2. Fiche identité` → `3. Services` → `4. Détails` → `5. Charges` → `6. Recettes` → `7. Bilan comptable` → `8. Déclaration & Pièces`

La sauvegarde en brouillon s'effectue automatiquement (debounce ~1,5 s + bouton `Enregistrer le brouillon`) tant que le statut du dossier est `non_commence`, `brouillon` ou `a_corriger`. Une fois soumis (`soumis` ou `valide`), le dossier passe en **lecture seule** jusqu'à réouverture éventuelle par l'administrateur.

### Onglet 1 — `Notice`
- Reproduction fidèle des étapes numérotées (`1 à 7`), incluant l'explication visuelle du code couleur :
  - **Orange clair → Vert clair** = cases à remplir pour la campagne 2027 (`BP 2027` et `CR 2026` / `Bilan 2026`) : orange tant que la case est vide, vert dès qu'une valeur (même `0`) est saisie.
  - **Gris** = historique `2025` et `2024` déjà pré-rempli (modifiable uniquement via le bouton *"Signaler / corriger une erreur 2024-2025"* avec motif tracé).
  - **Bleu foncé** = total global de toute l'association.
  - **Bleu clair** = détail propre à chaque service subventionné.
- Bouton principal vert `Commencer / Continuer ma demande →`.
- Rappels pratiques : sauvegarde automatique, possibilité de remplir à plusieurs via le même lien (en évitant les modifications simultanées), contact support `mjacquiot@marchesduvelayrochebaron.fr`.

### Onglet 2 — `Fiche identité`
- **Bloc gauche (Identité & Demande)** :
  - `Année de la demande de subvention` : **`2027`** (verrouillé).
  - `Nom de l'association` *(pré-rempli)*.
  - `SIREN (9 chiffres)` *(verrouillé après création)* et `SIRET du siège (14 chiffres)` *(pré-rempli)*.
  - `Commune` *(pré-remplie)*.
  - `Mail et Téléphone de contact de l'association` *(mail pré-rempli, validation format email)*.
  - `Mail et Téléphone de contact de la présidence` *(enregistrés dans `declaration.contacts`)*.
  - `Nombre de membres minimum dans le Conseil d'Administration d'après les statuts`.
  - `Nombre total d'adhérents de l'association`.
  - `Nom et Prénom du déclarant`.
  - `Subvention demandée à la collectivité en 2027` : **calculé automatiquement** (= somme des subventions demandées par service renseignées dans `Détails`).
- **Bloc historique subventions CCMVR** (`Subvention de fonctionnement reçue de la CCMVR, attribuée en avril, hors AJC ou autres dispositifs`) :
  - `BP 2027` *(auto = total demandé 2027)* | `2026` *(vert ou pré-rempli si connu)* | `2025` *(gris pré-rempli)* | `2024` *(gris pré-rempli)*.
- **Bloc droite (Instances associatives)** *(pré-rempli depuis 2026, lignes dynamiques avec `+ Ajouter` / supprimer)* :
  - `Membres du Conseil d'Administration` : liste des noms/prénoms.
  - `Membres du bureau` & `Rôle` : Président(e), Trésorier(ère), Secrétaire, Vice-président(e), etc.

### Onglet 3 — `Services` (remplace `Axes`)
Contrairement à 2026 (1 seule case autorisée), l'association coche **tous les services concernés par sa demande 2027** dans un seul dossier.
De plus, certaines associations (notamment en **Solidarités / Autre accueil CAF**, ex. *ACIJA* avec *PAEJ*, *CLAS*, *PIJ*) gèrent plusieurs services distincts au sein d'une même catégorie : un bouton **`+ Ajouter un autre service dans cette catégorie`** permet de déclarer plusieurs services distincts et de leur donner un nom explicite. En règle générale, une association ne déclare jamais deux fois le même service physique.

**Les 7 catégories disponibles :**
1. **Crèche / Micro-crèche (Accueil 0–6 ans)**
   - Précision obligatoire du régime tarifaire : `Crèche PSU (barème national CNAF)` **ou** `Micro-crèche PAJE` (et si PAJE : case *"Conventionnée / partenaire CAF"* Oui/Non).
2. **Accueil de loisirs Périscolaire — Matin / Midi / Soir**
   - Cases à cocher précisant les créneaux assurés : `[ ] Matin`, `[ ] Midi`, `[ ] Soir`.
3. **Accueil de loisirs Périscolaire du Mercredi**
4. **Accueil de loisirs Extrascolaire (Vacances 3–10 ans / primaire)**
5. **Accueil de loisirs Ados (à partir du collège)**
6. **Autre accueil conventionné CAF sans fonctionnement à l'heure** *(ex. RPE, Ludothèque, PAEJ, CLAS...)* — possibilité d'ajouter plusieurs services distincts.
7. **Demande classique / exceptionnelle / Solidarités (non conventionné CAF)** — possibilité d'ajouter plusieurs actions/services distincts (et choix possible du dépôt CERFA pour ce volet si l'association n'a pas d'autre service conventionné).

### Onglet 4 — `Détails`
Structuré en **1 bloc global Association** suivi d'**1 carte/bloc dédié pour chaque service sélectionné** dans l'onglet `Services`. Chaque tableau numérique comporte 2 colonnes : **`Prévisionnel 2027`** et **`Réalisé 2026`** (vert pâle).

#### 4.1 Bloc Global Association
- **Motivation globale de la demande** *(texte libre)* : pourquoi la subvention est demandée, besoins de la structure, répartition globale prévue.
- **Projet associatif** : axes principaux pour **2026** et pour **2027**.
- **Évolution RH globale de la structure** *(pour 2026 réalisé et 2027 prévisionnel)* :
  - `Nombre de nouvelles embauches sur l'année`
  - `Nombre de ruptures conventionnelles sur l'année`

#### 4.2 Blocs par Service (selon la catégorie)
**Tronc commun à chaque service :**
- `Intitulé du service` *(pré-rempli par défaut, modifiable si plusieurs services dans la même catégorie)*.
- `Subvention demandée à la CCMVR en 2027 pour ce service (€)` *(obligatoire, alimente automatiquement le total en Fiche identité et Déclaration)*.
- `Utilisation prévisionnelle et motivation spécifique pour ce service` *(texte libre)*.
- `Ressources humaines du service` (`2026` et `Prev 2027`) :
  - `ETP total du service`
  - `ETP en présence d'enfants / public`
  - `ETP administratif`
  - `ETP de gestion de structure / direction`
  - `Nombre de salariés permanents (personnes physiques)`
  - `Nombre de journées réalisées par des emplois non permanents`
- `Axe(s) spécifique(s) du projet associatif sur ce service / Remarques`.

**Champs spécifiques selon le type de service :**
- **Crèche / Micro-crèche** :
  - `Nombre de places en crèche` (pour Crèche) / `Nombre maximum d'enfants accueillis en même temps` (pour les autres structures)
  - `Jours de navettes avec chauffeur obligatoires école-structure dans l'année` *(si applicable)*
  - `Nombre d'enfants différents accueillis`
  - `Nombre d'heures de présence enfant facturées`
  - `Taux d'occupation (%)`
  - `Type de local` : `Mis à disposition gratuitement (EPCI / Commune)` **ou** `Locaux privés (loyer/charges assumés par l'association)` *(sans demander le nombre d'heures en locaux privés)*
  - `Inclusion handicap (heures-enfants)` : heures avec **diagnostic avéré** + heures avec **diagnostic en cours**
  - `Jours réels de navette` *(si applicable)*
  - **Calculateur d'heures d'ouverture annuelles** : Heure d'ouverture + Heure de fermeture + Jours ouverts/semaine (défaut `5`) + Semaines de fermeture/an (sur 52) → **Total heures d'ouverture/an calculé automatiquement**.
- **Périscolaire Matin / Midi / Soir** *(⚠️ pas de question "site scolaire ouvert ou fermé", pas de sorties autocar)* :
  - `Capacité agréée / Jauge (places)`
  - `Nombre d'enfants différents accueillis`
  - `Heures de présence enfant réalisées` : détail par créneau coché (`Matin`, `Midi`, `Soir`) + **Total heures Périscolaire MMS calculé**.
  - `Type de local` (`Mis à disposition EPCI/Commune` vs `Locaux privés`)
  - `Inclusion handicap` (heures diagnostic avéré / en cours)
  - `Jours réels de navette école-centre`
  - **Calculateur d'heures d'ouverture annuelles** : pour chaque créneau coché (Matin, Midi, Soir), saisie `Heure début` / `Heure fin` + `Jours scolaires/semaine` (défaut `4`) + `Semaines de fermeture` sur les 36 semaines scolaires (défaut `0`) → **Total heures d'ouverture/an calculé automatiquement**.
- **Périscolaire Mercredi** :
  - `Capacité agréée / Jauge (places)`
  - `Nombre d'enfants différents accueillis`
  - `Heures de présence enfant réalisées (Mercredis)`
  - `Type de local` (`Mis à disposition EPCI/Commune` vs `Locaux privés`)
  - `Inclusion handicap` (heures diagnostic avéré / en cours)
  - `Jours réels de navette`
  - **Calculateur d'heures d'ouverture annuelles** : `Heure ouverture` / `Heure fermeture` du mercredi + `Nombre de mercredis fermés` sur 36 semaines (défaut `0`) → **Total heures d'ouverture/an calculé automatiquement**.
- **Extrascolaire (Vacances 3–10 ans)** *(⚠️ pas de question sur le nombre de sorties autocar)* :
  - `Capacité agréée / Jauge (places)`
  - `Nombre d'enfants différents accueillis`
  - `Heures de présence enfant réalisées (Extrascolaire)`
  - `Rémunération moyenne des animateurs en CEE` (`€/jour` ou `€/heure` brut)
  - `Type de local` (`Mis à disposition EPCI/Commune` vs `Locaux privés`)
  - `Inclusion handicap` (heures diagnostic avéré / en cours)
  - `Jours réels de navette`
  - **Calculateur d'heures d'ouverture annuelles** : `Heure ouverture` / `Heure fermeture` + `Jours/semaine` (défaut `5`) + `Semaines de fermeture` sur les 16 semaines de vacances scolaires (ou semaines ouvertes, ex. `13`) → **Total heures d'ouverture/an calculé automatiquement**.
- **Accueil Ados (Collège+)** :
  - `Capacité agréée / Jauge (places)`
  - `Nombre de jeunes différents accueillis`
  - `Heures de présence jeune réalisées` (vacances et éventuels accueils réguliers)
  - `Rémunération moyenne des animateurs en CEE` (`€/jour` ou `€/heure` brut)
  - `Type de local` (`Mis à disposition EPCI/Commune` vs `Locaux privés`)
  - `Inclusion handicap` (heures diagnostic avéré / en cours)
  - `Jours réels de navette`
  - **Calculateur spécial Multi-créneaux Ados (2026 & Prévisionnel 2027)** : tableau dynamique permettant d'ajouter autant de types de créneaux que nécessaire pour refléter la réalité du Club Ados :
    - *Type de créneau* (liste : `Journée vacances`, `Demi-journée`, `Soirée`, `Mercredi / Samedi`, `Autre créneau`) + libellé optionnel (ex. *"1 vendredi soir sur 2"*).
    - *Nombre de séances (ou semaines) sur l'année* × *Durée d'une séance (heures)* (ou Heure début / Heure fin) → **Sous-total heures du créneau** et **Total annuel d'heures d'ouverture au public** calculés automatiquement.
- **Autre accueil conventionné CAF sans fonctionnement à l'heure** *(RPE, Ludothèque, PAEJ, CLAS...)* :
  - `Montant Prestation de Service (PS) CAF (€)` (`Réalisé 2026` et `Prévisionnel 2027`)
  - `Montant Bonus CTG CAF (€)` (`Réalisé 2026` et `Prévisionnel 2027`)
  - `Nombre d'enfants / familles / usagers différents accueillis`
  - `Type de local` (`Mis à disposition EPCI/Commune` vs `Locaux privés`)
  - **Calculateur d'heures d'ouverture au public** : ouverture/fermeture, jours/semaine, semaines de fermeture (sur 52) + case optionnelle d'ajustement si accueil sur créneaux irréguliers.
- **Demande classique / exceptionnelle / Solidarités (hors convention CAF)** :
  - `Nombre d'adhérents ou usagers concernés`
  - `Heures d'ouverture au public / d'intervention dans l'année` (avec calculateur simple ouverture/fermeture/semaines de fermeture ou saisie directe).

> **Important :** Aucun résultat financier de subvention théorique (barèmes 2027, règles 33 % / 43,5 %, 55 % PS + 100 % CTG) n'est jamais calculé ni affiché dans l'espace Association.

### Onglet 5 — `Charges`
- **Présentation (Option 1 retenue)** :
  - Barre de sous-onglets juste sous le titre : **`[Global Association (bleu foncé)]`** | **`[Service 1 (bleu clair)]`** | **`[Service 2 (bleu clair)]`** ...
  - **4 colonnes d'années** : `BP 2027` (vert) | `CR 31/12/2026` (vert) | `CR 31/12/2025` (gris pré-rempli) | `CR 31/12/2024` (gris pré-rempli) + **3 colonnes grises automatiques** `Évolution 2026/2027`, `Évolution 2025/2026`, `Évolution 2024/2025`.
- **Nomenclature Global Association (bleu foncé)** — identique au modèle 2026 :
  - `60, 61 et 62 — Achats / services extérieurs / autres : TOTAL` (saisi)
    - `60212` Fournitures d'atelier ou d'activité
    - `60214` Alimentation, boissons
    - `60635` Petit équipement
    - `611` Prestation extérieure pour activité
    - `6135` Loyer et charges locatives
    - `6135` Location de matériel
    - `6156` Maintenance informatique
    - `621` Personnel extérieur à la structure (facturé et hors activité)
    - `622` Honoraires (hors activité)
    - `624` Transport de biens et de personnes (en collectif pour activités)
    - `Autres` *(calculé automatiquement = Total 60-61-62 − somme des 10 sous-comptes)*
  - `63 — Impôts et taxes : TOTAL (TOUS SERVICES)`
  - `64 — Charges de personnel : TOTAL (TOUS SERVICES)`
  - `65 — Autres charges de gestion courante : TOTAL (TOUS SERVICES)`
  - `66 — Charges financières : TOTAL (TOUS SERVICES)`
  - `67 — Charges exceptionnelles : TOTAL (TOUS SERVICES)`
  - `68 — Dot. aux amortis et aux provis. : TOTAL (TOUS SERVICES)`
  - **`SOUS-TOTAL DES CHARGES (1)`** *(calculé = 60-62 + 63 + 64 + 65 + 66 + 67 + 68)*
  - `86 — Contributions volontaires en nature` *(calculé = Heures bénévolat × 20 €/h)* + `Nombre d'heures de bénévolat`
  - **`TOTAL GÉNÉRAL DES CHARGES (1) + (2)`**
  - `Commentaire(s) éventuel(s) sur les charges (refacturation, évolution...)`.
- **Nomenclature par Service (sous-onglets bleu clair)** :
  - Les **10 sous-comptes 60/61/62** + `Autres 60-62 affectés au service`
  - `64 — Charges de personnel du service`
  - `Autres charges affectées au service (part 63, 65, 66, 67, 68)`
  - **`SOUS-TOTAL CHARGES DU SERVICE (1)`**
  - `Nombre d'heures de bénévolat du service` → `86 — Bénévolat (20 €/h)`
  - **`TOTAL GÉNÉRAL CHARGES DU SERVICE (1) + (2)`**.
- **Assistant optionnel de ventilation par `%` (Charges uniquement)** :
  - Un panneau dépliable permet aux associations qui n'ont pas encore de comptabilité analytique par service de saisir un **`%` par service** (avec total vérifié ≤ 100 % et reste *"Autres activités non subventionnées"* calculé) et de cliquer sur **`Appliquer la clé % aux charges des services`**.
  - Chaque ligne reste ensuite **modifiable manuellement** (ex. ajuster uniquement les salaires `64` ou l'alimentation `60214` au réel).
  - Un marqueur invisible à l'association (`mode_ventilation` : `analytique_reel`, `cle_pourcentage` ou `mixte` + `%`) est enregistré pour l'analyse Contrôle de Gestion.
- **Modification de l'historique gris (`2024` / `2025`)** :
  - Par défaut, les colonnes `2025` et `2024` sont en fond gris verrouillé.
  - Un bouton **`Corriger l'historique 2024/2025`** déverrouille ces colonnes et ouvre un champ **Motif de correction obligatoire** ; chaque modification est horodatée dans la table `demandesub2027_historique_modifs`.
- **Indicateur temps réel de cohérence** : badge comparant la `Somme des services` au `Total Global Association` (alerte orange si dépassement, calcul automatique de la part *Hors services subventionnés*).

### Onglet 6 — `Recettes`
- **Présentation identique (Option 1)** : sous-onglet **`[Global Association]`** (bleu foncé) + sous-onglets **`[Par service]`** (bleu clair), mêmes colonnes (`BP 2027 | CR 2026 | CR 2025 | CR 2024` + 3 évolutions %). *(Pas de ventilation par % sur les recettes : elles sont connues directement par service).*
- **Nomenclature Global Association** :
  - `70 à 73 — Produits des services : TOTAL`
    - `70` Participation des familles
    - `70 ou 73` Prestation de service CAF
    - `70 ou 73` Bonus CTG CAF
    - `70 ou 75` Cotisations, Adhésions
    - `Autres` *(calculé)*
  - `74 — Subventions d'exploitation : TOTAL`
    - `74` Subvention Marches du Velay Rochebaron *(Subvention annuelle de fonctionnement)*
    - `74` Subvention AJC (CCMVR)
    - `Autres` *(calculé)*
  - `76 — Produits financiers : TOTAL`
  - `77 — Produits exceptionnels : TOTAL`
  - `78 — Reprise sur Amortis. et provisions : TOTAL`
  - `79 — Transfert de charges : TOTAL`
  - `75 — Autres produits : TOTAL`
  - **`SOUS-TOTAL DES RECETTES (1)`**
  - `86 — Contributions volontaires en nature` & `Heures de bénévolat` *(repris automatiquement de `Charges`)*
  - **`TOTAL GÉNÉRAL DES RECETTES (1) + (2)`**
  - **`RÉSULTAT GLOBAL`** (`Sous-total Recettes (1) − Sous-total Charges (1)`)
  - `Commentaire(s) éventuel(s) sur les recettes`.
- **Nomenclature par Service (bleu clair)** :
  - `70` Participation des familles du service
  - `70 ou 73` Prestation de service CAF du service
  - `70 ou 73` Bonus CTG CAF du service
  - `74` Subvention CCMVR du service
  - `74` Subvention AJC du service
  - `Autres recettes affectées au service` (cotisations, autres subventions/produits propres au service)
  - **`SOUS-TOTAL RECETTES DU SERVICE (1)`** + Bénévolat + **`RÉSULTAT DU SERVICE`** (`Recettes service (1) − Charges service (1)`).

### Onglet 7 — `Bilan comptable`
- Périmètre **Global Association uniquement**, 3 colonnes : **`2026`** (vert) | **`2025`** (gris pré-rempli) | **`2024`** (gris pré-rempli) + **2 évolutions %**.
- **ACTIF** : `2 - TOTAL ACTIF IMMOBILISÉ`, `4 et 5 - TOTAL ACTIF CIRCULANT` (`Créances clients, usagers et comptes rattachés`, `Disponibilités`, `Stock`, `Valeur mobilière de placement`, `Charges constatées d'avance`, `Autres` calculé), `TOTAL GÉNÉRAL ACTIF`.
- **PASSIF** (bloc gauche jaune `#FFF2CC`) : `10 à 13 - TOTAL FONDS PROPRES` (`Fonds associatifs sans droit de reprise`, `Réserves`, `Report à nouveau`, `Résultat de l'exercice`, `Subventions d'investissement`, `Autres` calculé), `TOTAL FONDS DÉDIÉS`, `15 - TOTAL PROVISIONS`, `4 et 5 - TOTAL DETTES` (`Dettes à plus d'un an`, `Dettes à moins d'un an`, `Dettes fournisseurs, fiscales et sociales`, `Produits constatés d'avance`, `Autres` calculé), `TOTAL GÉNÉRAL PASSIF`.
- **Contrôle automatique** : `DIFFÉRENCE ACTIF − PASSIF` + badge **`OK`** si `|diff| < 10 € et Actif > 0`, sinon **`Déséquilibre`**.
- **Infobulles pédagogiques `?`** reprises intégralement de l'Excel 2026 sur : *Fonds associatifs*, *Réserves*, *Report à nouveau*, *Résultat de l'exercice*, *Fonds dédiés*, *Provisions*.
- Case dérogatoire pour petites/nouvelles associations : `[ ] Association dispensée / pas de bilan comptable N-1`.

### Onglet 8 — `Déclaration & Pièces jointes`
- **Reprise automatique** : `Je soussigné : <Déclarant>`, `Représentant de l'association : <Nom>`, `demander une subvention de <Total demandé 2027> €`.
- **7 engagements réglementaires (`Oui` / `Non`)** identiques à l'Excel 2026 (obligations fiscales/sociales, Contrat d'Engagement Républicain loi 2000-321, sincérité des informations, Charte des engagements réciproques 2014, montant demandé, téléversement LeCompteAsso, versement sur compte bancaire avec RIB).
- Champs `Fait le :` (date) et `À :` (commune).
- **Dépôt des pièces jointes (Supabase Storage privé `demandesub2027_docs`, max 3 Mo par fichier, PDF/JPG/PNG)** :
  - **RIB** *(obligatoire ou case alternative : "Je transmets le RIB par mail à mjacquiot@marchesduvelayrochebaron.fr" pour ne jamais bloquer en cas de souci technique)*.
  - **Plaquette comptable (Bilan & Compte de résultat)** *(optionnelle — si l'association dispose d'une plaquette ≤ 3 Mo ; au-delà, transmission par mail)*. Compatible sans surcoût avec le quota gratuit Supabase (1 Go de stockage).
  - **CERFA 12156\*06** *(obligatoire uniquement si Parcours 2 CERFA)*.
  - **Pièces complémentaires optionnelles** (justificatif handicap / navette, bail...).

#### Règles de contrôle avant soumission finale
- **Bloquants (empêchent la validation définitive)** :
  1. `Fiche identité` : Nom, SIREN valide (9 chiffres), Email valide, Nom/Prénom du déclarant, Subvention demandée > 0 € (sur au moins 1 service).
  2. `Services` : Au moins 1 service coché (ou Parcours CERFA actif).
  3. `Détails` : Motivation renseignée + indicateurs clés des services actifs saisis (jauge & heures pour Crèche/ALSH, PS & CTG pour CAF sans heure).
  4. `Charges & Recettes` : Colonnes `BP 2027` et `CR 2026` globaux non vides *(sauf case cochée "Association créée en 2026/2027 — pas de CR N-1")* **ET ventilation analytique obligatoire de chaque service coché** (`BP 2027 > 0` et `CR 2026` saisi ou `0 €` si création en 2027 — en saisie directe ou via l'assistant `%`).
  5. `Bilan comptable 2026` : `Actif = Passif` à `± 10 €` *(sauf case cochée "Dispensée / pas de bilan N-1")*.
  6. `Déclaration` : Les 7 engagements cochés (`Oui` requis sur les engagements conformes), `Fait le`, `À`, et RIB déposé (ou case "envoi par mail" cochée).
- **Non bloquants (alertes orange de relecture)** :
  - Membres du CA / Bureau non renseignés.
  - Somme des charges ou recettes des services supérieure au Total Global Association.
  - Écart > 20 % entre `CR 2026` et `BP 2027`.
  - Valeur `Autres` négative dans les tableaux 60-62 / 70-73 / 74 / Actif circulant / Fonds propres / Dettes.
- **Validation finale** : passage du statut à `soumis`, verrouillage en lecture seule, et génération immédiate d'un **Récapitulatif PDF horodaté** téléchargeable par l'association. *(Aucun email automatique n'est envoyé.)*

---

## 5. Spécification de l'Espace Contrôleur de Gestion (Admin `admin@ccmvr.fr`)

Accessible via un bouton discret `Espace Administration (CCMVR)` protégé par **Supabase Auth** (email `admin@ccmvr.fr` + mot de passe).

1. **Tableau de bord de suivi** :
   - Vue consolidée de toutes les associations : Commune, Nom, SIREN, Parcours, Services cochés, Statut (`non_commence`, `brouillon`, `soumis`, `a_corriger`, `valide`), Date de dépôt, Total demandé 2027, Badge `À vérifier` (si auto-créée) et Badge `Ventilation %` vs `Analytique réel`.
   - Filtres par statut, service/pôle, recherche par nom/SIREN.
2. **Gestion des accès & liens** :
   - Copie en 1 clic du lien direct personnalisé ou du code d'accès.
   - **Export CSV/Excel de publipostage** (`Nom`, `Email`, `SIREN`, `Code_Acces`, `Lien_Direct`) pour vos campagnes d'envoi.
   - **Création manuelle** d'une nouvelle association.
   - **Réouverture d'un dossier soumis** (statut → `a_corriger`) pour permettre à l'association de rectifier ses chiffres.
   - **Suppression d'un compte non légitime** (notamment auto-créé avec un email inconnu), avec suppression en cascade des données et fichiers Storage liés.
   - **Consultation du journal des modifications** sur l'historique `2024/2025` (avant / après / motif / horodatage) et téléchargement des **RIB / CERFA / PJ** via URL signée temporaire.
3. **Onglet `Ratios & contrôle` (par association)** :
   - Calcul automatique sur `2024`, `2025`, `2026`, `BP 2027` + seuils Min/Max et score de risque :
     - **Trésorerie en nombre de jours de charges (Formule officielle)** :
       $$\text{Jours de trésorerie} = \frac{\text{Disponibilités} + \text{VMP}}{\text{Sous-total Charges (1)} - \text{Dotations (68)}} \times 365$$
       *(Alerte tension si < 90 jours ; alerte trésorerie excédentaire si > 150 jours — seuil de régulation 2027).*
     - Indépendance financière (`Fonds propres / Total Passif`), Résultat / Produits, Dépendance CCMVR (`Subv. CCMVR / Produits`), Dépendance Subventions (`74 / Produits`), Poids masse salariale (`64 / Charges (1)`), Coût de l'heure, Coût horaire hors masse salariale, Ressource horaire hors CCMVR, Salaire moyen brut/an, Fonds de roulement et BFR.
4. **Simulateur Interne des Barèmes 2027** *(100 % côté Admin)* :
   - Applique les 2 référentiels officiels aux données saisies par l'association :
     - **Référentiel Opposable 2027 (Crèches & ALSH)** :
       - Détermination automatique du `1er service` vs `service rattaché` au sein du même SIREN (pour SF-3 Logiciel `500 € + 15 €/pl.`, SF-4 Assurances `2 000 € + 400 €`, SF-5 CAC si subventions publiques > 153 k€ `5 500 € + 1 100 €`, SF-6 Petit équipement `500/1 000/1 500 €` et `70 %` rattaché).
       - Calcul complet `SF-1` (Direction + RSAI / Adjoints), `SF-2` (Encadrement hors-taux × 1,08), `PV-1` (Encadrement au taux réel + 8 %), `PV-2` (Budget pédagogique), `PV-3` (Intervenants extérieurs `25 €/place`), `PV-4` (Forfait autocar `600 € × 0 / 1 / 13`), `PV-5` (Enveloppe handicap `10 000 €` au prorata territorial + Navette `70 €/j` + Locaux privés `0,50 €/h`), et **Régulations** (`-0,5 %/jour` au-delà de 150 jours de trésorerie, décote `-35 %` micro-crèche PAJE non partenaire CAF).
       - Saisie possible de paramètres d'arbitrage Admin par dossier (ex. nombre de jours de navette retenus, valeur territoriale `/h` handicap calculée sur la campagne, exclusion éventuelle d'un site périscolaire fermé).
     - **Note CAF sans fonctionnement à l'heure** : calcul automatique `55 % × PS CAF + 100 % × Bonus CTG CAF`.
   - Comparaison immédiate : `Demandé par l'association` vs `Calcul théorique 2027` vs `Subvention versée 2026`.
5. **Exports Excel `.xlsx` automatiques & Archivage local complet** :
   - **Export individuel par association (navigateur Admin)** : génère un fichier `.xlsx` reprenant la structure à onglets du modèle *Ouvert* (`Fiche identité`, `Services`, `Détails`, `Charges` avec colonnes côte à côte `Global | Service 1 | Service 2...`, `Recettes` idem, `Bilan comptable`, `Déclaration`, `Ratios et contrôle`, et un onglet supplémentaire `Simulation 2027`).
   - **Export consolidé global (navigateur Admin)** : classeur multi-associations regroupé par type d'activité avec comparaison Demandé / Théorique 2027 / Historique.
   - **Script local d'archive et d'analyse complète (`scripts/export_campagne_2027.py`)** : génère dans `Export_Subventions_2027/` un dossier classé par association (`Demande_Subvention_2027_*.xlsx` avec graphiques Excel natifs + `Fiche_Analyse_*.html` avec diagnostic automatique, ratios et graphiques SVG + sous-dossier `Pieces_Jointes/` contenant RIB, plaquettes et CERFA téléchargés) ainsi qu'une synthèse consolidée (`00_RECAP_CONSOLIDE_2027.xlsx` et `00_SYNTHESE_ANALYSE_2027.html`).
