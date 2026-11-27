-- ============================================================================
-- PORTAIL SUBVENTIONS 2027 — CCMVR (Marches du Velay Rochebaron)
-- Script SQL complet, idempotent et STRICTEMENT NON DESTRUCTIF.
--
-- Règles respectées :
--   1. Aucune table/fonction/policy existante hors préfixe demandesub2027_
--      n'est supprimée ou modifiée.
--   2. Tous les objets créés portent le préfixe demandesub2027_.
--   3. RLS activé sur 100 % des tables. Accès direct interdit au rôle anon.
--   4. Associations : accès isolé par SIREN via RPC SECURITY DEFINER.
--   5. Administration : exclusivement réservée à admin@ccmvr.fr (Supabase Auth).
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ----------------------------------------------------------------------------
-- 1. FONCTIONS UTILITAIRES DE BASE (Admin, Triggers, Générateur de code)
-- ----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.demandesub2027_is_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
  SELECT auth.role() = 'authenticated'
     AND lower(coalesce(auth.jwt() ->> 'email', '')) = 'admin@ccmvr.fr';
$$;

CREATE OR REPLACE FUNCTION public.demandesub2027_set_updated_at()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.demandesub2027_gen_code_acces()
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_alphabet constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  v_len constant int := length(v_alphabet);
  v_bytes bytea := gen_random_bytes(8);
  v_res text := '';
  v_i int;
BEGIN
  FOR v_i IN 0..7 LOOP
    v_res := v_res || substr(v_alphabet, (get_byte(v_bytes, v_i) % v_len) + 1, 1);
  END LOOP;
  RETURN v_res;
END;
$$;

-- ----------------------------------------------------------------------------
-- 2. TABLES (Préfixe obligatoire demandesub2027_)
-- ----------------------------------------------------------------------------

-- 2.1 Associations (1 fiche unique par SIREN à 9 chiffres)
CREATE TABLE IF NOT EXISTS public.demandesub2027_associations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  siren text NOT NULL UNIQUE,
  siret_siege text,
  nom text NOT NULL,
  commune text,
  email_contact text,
  access_token text NOT NULL UNIQUE DEFAULT encode(gen_random_bytes(24), 'hex'),
  code_acces text NOT NULL DEFAULT public.demandesub2027_gen_code_acces(),
  created_by_self boolean NOT NULL DEFAULT false,
  is_verified boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT demandesub2027_asso_siren_chk CHECK (siren ~ '^[0-9]{9}$')
);

CREATE INDEX IF NOT EXISTS demandesub2027_idx_asso_siren
  ON public.demandesub2027_associations(siren);
CREATE INDEX IF NOT EXISTS demandesub2027_idx_asso_token
  ON public.demandesub2027_associations(access_token);

-- 2.2 Dossiers annuels (1 dossier par association et par campagne)
CREATE TABLE IF NOT EXISTS public.demandesub2027_dossiers (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  association_id uuid NOT NULL REFERENCES public.demandesub2027_associations(id) ON DELETE CASCADE,
  annee_campagne integer NOT NULL DEFAULT 2027,
  parcours text NOT NULL DEFAULT 'en_ligne',
  statut text NOT NULL DEFAULT 'non_commence',
  declarant_nom text,
  nb_min_ca_statuts integer,
  nb_adherents integer,
  membres_ca jsonb NOT NULL DEFAULT '[]'::jsonb,
  membres_bureau jsonb NOT NULL DEFAULT '[]'::jsonb,
  subv_ccmvr_histo jsonb NOT NULL DEFAULT '{}'::jsonb,
  subvention_demandee_total numeric(12,2) NOT NULL DEFAULT 0,
  motivation_globale text,
  projet_asso_2026 text,
  projet_asso_2027 text,
  rh_globales jsonb NOT NULL DEFAULT '{}'::jsonb,
  commentaire_charges text,
  commentaire_recettes text,
  no_cr_n1 boolean NOT NULL DEFAULT false,
  no_bilan_n1 boolean NOT NULL DEFAULT false,
  declaration jsonb NOT NULL DEFAULT '{}'::jsonb,
  submitted_at timestamptz,
  validated_at timestamptz,
  admin_notes text,
  admin_simulation_params jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT demandesub2027_dossier_uniq UNIQUE (association_id, annee_campagne),
  CONSTRAINT demandesub2027_dossier_parcours_chk CHECK (parcours IN ('en_ligne', 'cerfa')),
  CONSTRAINT demandesub2027_dossier_statut_chk CHECK (statut IN ('non_commence', 'brouillon', 'soumis', 'a_corriger', 'valide'))
);

CREATE INDEX IF NOT EXISTS demandesub2027_idx_dossiers_asso
  ON public.demandesub2027_dossiers(association_id);
CREATE INDEX IF NOT EXISTS demandesub2027_idx_dossiers_statut
  ON public.demandesub2027_dossiers(statut);

-- 2.3 Services déclarés dans le dossier (multi-services par SIREN)
CREATE TABLE IF NOT EXISTS public.demandesub2027_services (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  dossier_id uuid NOT NULL REFERENCES public.demandesub2027_dossiers(id) ON DELETE CASCADE,
  client_key text NOT NULL,
  ordre integer NOT NULL DEFAULT 0,
  type_service text NOT NULL,
  libelle text NOT NULL,
  sous_options jsonb NOT NULL DEFAULT '{}'::jsonb,
  subvention_demandee numeric(12,2) NOT NULL DEFAULT 0,
  motivation text,
  details_2026 jsonb NOT NULL DEFAULT '{}'::jsonb,
  details_2027 jsonb NOT NULL DEFAULT '{}'::jsonb,
  mode_ventilation text NOT NULL DEFAULT 'analytique_reel',
  pourcentage_cle numeric(5,2),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT demandesub2027_services_uniq_key UNIQUE (dossier_id, client_key),
  CONSTRAINT demandesub2027_services_type_chk CHECK (
    type_service IN (
      'creche',
      'periscolaire_mms',
      'periscolaire_mercredi',
      'extrascolaire',
      'ados',
      'autre_caf',
      'classique'
    )
  ),
  CONSTRAINT demandesub2027_services_vent_chk CHECK (
    mode_ventilation IN ('analytique_reel', 'cle_pourcentage', 'mixte')
  )
);

CREATE INDEX IF NOT EXISTS demandesub2027_idx_services_dossier
  ON public.demandesub2027_services(dossier_id);

-- 2.4 Charges (Global Asso si service_id IS NULL, sinon par Service)
CREATE TABLE IF NOT EXISTS public.demandesub2027_charges (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  dossier_id uuid NOT NULL REFERENCES public.demandesub2027_dossiers(id) ON DELETE CASCADE,
  service_id uuid REFERENCES public.demandesub2027_services(id) ON DELETE CASCADE,
  annee integer NOT NULL,
  total_60_61_62 numeric(12,2),
  c60212_fournitures numeric(12,2),
  c60214_alimentation numeric(12,2),
  c60635_petit_equip numeric(12,2),
  c611_prestations numeric(12,2),
  c6132_loyer numeric(12,2),
  c6135_loc_materiel numeric(12,2),
  c6156_maintenance numeric(12,2),
  c621_personnel_ext numeric(12,2),
  c622_honoraires numeric(12,2),
  c624_transport numeric(12,2),
  autres_60_61_62_saisi numeric(12,2),
  c63_impots numeric(12,2),
  c64_personnel numeric(12,2),
  c65_autres_gestion numeric(12,2),
  c66_financieres numeric(12,2),
  c67_exceptionnelles numeric(12,2),
  c68_dotations numeric(12,2),
  autres_charges_service numeric(12,2),
  heures_benevolat numeric(12,2),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT demandesub2027_charges_annee_chk CHECK (annee BETWEEN 2020 AND 2035)
);

CREATE UNIQUE INDEX IF NOT EXISTS demandesub2027_uidx_charges_global
  ON public.demandesub2027_charges(dossier_id, annee)
  WHERE service_id IS NULL;

CREATE UNIQUE INDEX IF NOT EXISTS demandesub2027_uidx_charges_service
  ON public.demandesub2027_charges(dossier_id, service_id, annee)
  WHERE service_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS demandesub2027_idx_charges_dossier
  ON public.demandesub2027_charges(dossier_id);

-- 2.5 Recettes (Global Asso si service_id IS NULL, sinon par Service)
CREATE TABLE IF NOT EXISTS public.demandesub2027_recettes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  dossier_id uuid NOT NULL REFERENCES public.demandesub2027_dossiers(id) ON DELETE CASCADE,
  service_id uuid REFERENCES public.demandesub2027_services(id) ON DELETE CASCADE,
  annee integer NOT NULL,
  total_70_73 numeric(12,2),
  r70_familles numeric(12,2),
  r70_73_ps_caf numeric(12,2),
  r70_73_ctg_caf numeric(12,2),
  r70_75_cotisations numeric(12,2),
  total_74 numeric(12,2),
  r74_ccmvr numeric(12,2),
  r74_ajc numeric(12,2),
  r76_financiers numeric(12,2),
  r77_exceptionnels numeric(12,2),
  r78_reprises numeric(12,2),
  r79_transferts numeric(12,2),
  r75_autres numeric(12,2),
  autres_recettes_service numeric(12,2),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT demandesub2027_recettes_annee_chk CHECK (annee BETWEEN 2020 AND 2035)
);

CREATE UNIQUE INDEX IF NOT EXISTS demandesub2027_uidx_recettes_global
  ON public.demandesub2027_recettes(dossier_id, annee)
  WHERE service_id IS NULL;

CREATE UNIQUE INDEX IF NOT EXISTS demandesub2027_uidx_recettes_service
  ON public.demandesub2027_recettes(dossier_id, service_id, annee)
  WHERE service_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS demandesub2027_idx_recettes_dossier
  ON public.demandesub2027_recettes(dossier_id);

-- 2.6 Bilan comptable (Global Association uniquement : 2024, 2025, 2026)
CREATE TABLE IF NOT EXISTS public.demandesub2027_bilan (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  dossier_id uuid NOT NULL REFERENCES public.demandesub2027_dossiers(id) ON DELETE CASCADE,
  annee integer NOT NULL,
  actif_immobilise numeric(12,2),
  actif_circulant_total numeric(12,2),
  creances_clients numeric(12,2),
  disponibilites numeric(12,2),
  stock numeric(12,2),
  vmp numeric(12,2),
  charges_constatees_avance numeric(12,2),
  total_actif numeric(12,2),
  fonds_propres_total numeric(12,2),
  fonds_associatifs numeric(12,2),
  reserves numeric(12,2),
  report_a_nouveau numeric(12,2),
  resultat_exercice numeric(12,2),
  subventions_investissement numeric(12,2),
  fonds_dedies numeric(12,2),
  provisions numeric(12,2),
  dettes_total numeric(12,2),
  dettes_plus_1an numeric(12,2),
  dettes_moins_1an numeric(12,2),
  dettes_fournisseurs_fisc_soc numeric(12,2),
  produits_constates_avance numeric(12,2),
  total_passif numeric(12,2),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT demandesub2027_bilan_uniq UNIQUE (dossier_id, annee),
  CONSTRAINT demandesub2027_bilan_annee_chk CHECK (annee BETWEEN 2020 AND 2035)
);

CREATE INDEX IF NOT EXISTS demandesub2027_idx_bilan_dossier
  ON public.demandesub2027_bilan(dossier_id);

-- 2.7 Journal des modifications sur l'historique gris (2024 / 2025)
CREATE TABLE IF NOT EXISTS public.demandesub2027_historique_modifs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  dossier_id uuid NOT NULL REFERENCES public.demandesub2027_dossiers(id) ON DELETE CASCADE,
  table_cible text NOT NULL,
  annee integer NOT NULL,
  champ text NOT NULL,
  service_libelle text,
  ancienne_valeur text,
  nouvelle_valeur text,
  motif text NOT NULL,
  auteur text NOT NULL DEFAULT 'association',
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS demandesub2027_idx_histo_dossier
  ON public.demandesub2027_historique_modifs(dossier_id);

-- 2.8 Métadonnées des documents déposés (RIB, CERFA, justificatifs)
CREATE TABLE IF NOT EXISTS public.demandesub2027_documents (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  dossier_id uuid NOT NULL REFERENCES public.demandesub2027_dossiers(id) ON DELETE CASCADE,
  doc_type text NOT NULL,
  storage_path text NOT NULL UNIQUE,
  file_name text NOT NULL,
  mime_type text NOT NULL,
  size_bytes bigint NOT NULL,
  uploaded_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT demandesub2027_docs_type_chk CHECK (doc_type IN ('rib', 'cerfa', 'autre')),
  CONSTRAINT demandesub2027_docs_size_chk CHECK (size_bytes > 0 AND size_bytes <= 3145728)
);

CREATE INDEX IF NOT EXISTS demandesub2027_idx_docs_dossier
  ON public.demandesub2027_documents(dossier_id);

-- ----------------------------------------------------------------------------
-- 3. TRIGGERS updated_at
-- ----------------------------------------------------------------------------

DROP TRIGGER IF EXISTS demandesub2027_trg_asso_updated_at ON public.demandesub2027_associations;
CREATE TRIGGER demandesub2027_trg_asso_updated_at
  BEFORE UPDATE ON public.demandesub2027_associations
  FOR EACH ROW EXECUTE FUNCTION public.demandesub2027_set_updated_at();

DROP TRIGGER IF EXISTS demandesub2027_trg_dossiers_updated_at ON public.demandesub2027_dossiers;
CREATE TRIGGER demandesub2027_trg_dossiers_updated_at
  BEFORE UPDATE ON public.demandesub2027_dossiers
  FOR EACH ROW EXECUTE FUNCTION public.demandesub2027_set_updated_at();

DROP TRIGGER IF EXISTS demandesub2027_trg_services_updated_at ON public.demandesub2027_services;
CREATE TRIGGER demandesub2027_trg_services_updated_at
  BEFORE UPDATE ON public.demandesub2027_services
  FOR EACH ROW EXECUTE FUNCTION public.demandesub2027_set_updated_at();

DROP TRIGGER IF EXISTS demandesub2027_trg_charges_updated_at ON public.demandesub2027_charges;
CREATE TRIGGER demandesub2027_trg_charges_updated_at
  BEFORE UPDATE ON public.demandesub2027_charges
  FOR EACH ROW EXECUTE FUNCTION public.demandesub2027_set_updated_at();

DROP TRIGGER IF EXISTS demandesub2027_trg_recettes_updated_at ON public.demandesub2027_recettes;
CREATE TRIGGER demandesub2027_trg_recettes_updated_at
  BEFORE UPDATE ON public.demandesub2027_recettes
  FOR EACH ROW EXECUTE FUNCTION public.demandesub2027_set_updated_at();

DROP TRIGGER IF EXISTS demandesub2027_trg_bilan_updated_at ON public.demandesub2027_bilan;
CREATE TRIGGER demandesub2027_trg_bilan_updated_at
  BEFORE UPDATE ON public.demandesub2027_bilan
  FOR EACH ROW EXECUTE FUNCTION public.demandesub2027_set_updated_at();

-- ----------------------------------------------------------------------------
-- 4. ROW LEVEL SECURITY (RLS) — Zéro accès direct anon, accès total admin@ccmvr.fr
-- ----------------------------------------------------------------------------

ALTER TABLE public.demandesub2027_associations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.demandesub2027_dossiers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.demandesub2027_services ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.demandesub2027_charges ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.demandesub2027_recettes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.demandesub2027_bilan ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.demandesub2027_historique_modifs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.demandesub2027_documents ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS demandesub2027_admin_all_asso ON public.demandesub2027_associations;
CREATE POLICY demandesub2027_admin_all_asso ON public.demandesub2027_associations
  FOR ALL TO authenticated
  USING (public.demandesub2027_is_admin())
  WITH CHECK (public.demandesub2027_is_admin());

DROP POLICY IF EXISTS demandesub2027_admin_all_dossiers ON public.demandesub2027_dossiers;
CREATE POLICY demandesub2027_admin_all_dossiers ON public.demandesub2027_dossiers
  FOR ALL TO authenticated
  USING (public.demandesub2027_is_admin())
  WITH CHECK (public.demandesub2027_is_admin());

DROP POLICY IF EXISTS demandesub2027_admin_all_services ON public.demandesub2027_services;
CREATE POLICY demandesub2027_admin_all_services ON public.demandesub2027_services
  FOR ALL TO authenticated
  USING (public.demandesub2027_is_admin())
  WITH CHECK (public.demandesub2027_is_admin());

DROP POLICY IF EXISTS demandesub2027_admin_all_charges ON public.demandesub2027_charges;
CREATE POLICY demandesub2027_admin_all_charges ON public.demandesub2027_charges
  FOR ALL TO authenticated
  USING (public.demandesub2027_is_admin())
  WITH CHECK (public.demandesub2027_is_admin());

DROP POLICY IF EXISTS demandesub2027_admin_all_recettes ON public.demandesub2027_recettes;
CREATE POLICY demandesub2027_admin_all_recettes ON public.demandesub2027_recettes
  FOR ALL TO authenticated
  USING (public.demandesub2027_is_admin())
  WITH CHECK (public.demandesub2027_is_admin());

DROP POLICY IF EXISTS demandesub2027_admin_all_bilan ON public.demandesub2027_bilan;
CREATE POLICY demandesub2027_admin_all_bilan ON public.demandesub2027_bilan
  FOR ALL TO authenticated
  USING (public.demandesub2027_is_admin())
  WITH CHECK (public.demandesub2027_is_admin());

DROP POLICY IF EXISTS demandesub2027_admin_all_histo ON public.demandesub2027_historique_modifs;
CREATE POLICY demandesub2027_admin_all_histo ON public.demandesub2027_historique_modifs
  FOR ALL TO authenticated
  USING (public.demandesub2027_is_admin())
  WITH CHECK (public.demandesub2027_is_admin());

DROP POLICY IF EXISTS demandesub2027_admin_all_docs ON public.demandesub2027_documents;
CREATE POLICY demandesub2027_admin_all_docs ON public.demandesub2027_documents
  FOR ALL TO authenticated
  USING (public.demandesub2027_is_admin())
  WITH CHECK (public.demandesub2027_is_admin());

-- ----------------------------------------------------------------------------
-- 5. FONCTIONS RPC SÉCURISÉES (Portail Association + Suppression Admin)
-- ----------------------------------------------------------------------------

-- 5.1 Vérification token pour upload Storage privé
CREATE OR REPLACE FUNCTION public.demandesub2027_is_valid_upload_token(p_token text)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.demandesub2027_associations a
    JOIN public.demandesub2027_dossiers d
      ON d.association_id = a.id AND d.annee_campagne = 2027
    WHERE a.access_token = coalesce(p_token, '')
      AND d.statut IN ('non_commence', 'brouillon', 'a_corriger')
  );
$$;

-- 5.2 Authentification manuelle par SIREN (ou SIRET) + Code d'accès court
CREATE OR REPLACE FUNCTION public.demandesub2027_auth_by_code(p_siren text, p_code text)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_digits text := regexp_replace(coalesce(p_siren, ''), '\D', '', 'g');
  v_siren text;
  v_code text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
  v_asso record;
BEGIN
  IF length(v_digits) = 14 THEN
    v_siren := left(v_digits, 9);
  ELSE
    v_siren := v_digits;
  END IF;

  IF v_siren !~ '^[0-9]{9}$' OR length(v_code) < 4 THEN
    RAISE EXCEPTION 'SIREN ou code d''accès invalide.';
  END IF;

  SELECT a.access_token, a.nom, a.siren
  INTO v_asso
  FROM public.demandesub2027_associations a
  WHERE a.siren = v_siren
    AND upper(regexp_replace(a.code_acces, '[^A-Za-z0-9]', '', 'g')) = v_code;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SIREN ou code d''accès invalide.';
  END IF;

  RETURN jsonb_build_object(
    'access_token', v_asso.access_token,
    'nom', v_asso.nom,
    'siren', v_asso.siren
  );
END;
$$;

-- 5.3 Auto-inscription d'une nouvelle association (bloquée si SIREN déjà existant)
CREATE OR REPLACE FUNCTION public.demandesub2027_register_new_asso(
  p_siren text,
  p_siret text,
  p_nom text,
  p_email text,
  p_commune text DEFAULT NULL,
  p_parcours text DEFAULT 'en_ligne'
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_digits_siren text := regexp_replace(coalesce(p_siren, ''), '\D', '', 'g');
  v_digits_siret text := regexp_replace(coalesce(p_siret, ''), '\D', '', 'g');
  v_siren text;
  v_siret text;
  v_nom text := trim(coalesce(p_nom, ''));
  v_email text := lower(trim(coalesce(p_email, '')));
  v_parcours text := coalesce(p_parcours, 'en_ligne');
  v_asso public.demandesub2027_associations%ROWTYPE;
  v_dossier_id uuid;
BEGIN
  IF length(v_digits_siren) = 9 THEN
    v_siren := v_digits_siren;
  ELSIF length(v_digits_siret) = 14 THEN
    v_siren := left(v_digits_siret, 9);
  ELSE
    RAISE EXCEPTION 'Veuillez saisir un numéro SIREN valide (9 chiffres) ou SIRET valide (14 chiffres).';
  END IF;

  IF length(v_digits_siret) = 14 THEN
    IF left(v_digits_siret, 9) <> v_siren THEN
      RAISE EXCEPTION 'Le SIRET saisi ne correspond pas au SIREN indiqué.';
    END IF;
    v_siret := v_digits_siret;
  ELSE
    v_siret := NULLIF(v_digits_siret, '');
  END IF;

  IF length(v_nom) < 2 THEN
    RAISE EXCEPTION 'Le nom de l''association est obligatoire.';
  END IF;

  IF v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' THEN
    RAISE EXCEPTION 'Veuillez saisir une adresse email de contact valide.';
  END IF;

  IF v_parcours NOT IN ('en_ligne', 'cerfa') THEN
    v_parcours := 'en_ligne';
  END IF;

  IF EXISTS (SELECT 1 FROM public.demandesub2027_associations WHERE siren = v_siren) THEN
    RAISE EXCEPTION 'Une fiche existe déjà pour le SIREN %. Utilisez votre lien personnalisé ou votre code d''accès (contact : mjacquiot@marchesduvelayrochebaron.fr).', v_siren;
  END IF;

  INSERT INTO public.demandesub2027_associations (
    siren, siret_siege, nom, commune, email_contact, created_by_self, is_verified
  )
  VALUES (
    v_siren, v_siret, v_nom, NULLIF(trim(coalesce(p_commune, '')), ''), v_email, true, false
  )
  RETURNING * INTO v_asso;

  INSERT INTO public.demandesub2027_dossiers (
    association_id, annee_campagne, parcours, statut
  )
  VALUES (
    v_asso.id, 2027, v_parcours, 'brouillon'
  )
  RETURNING id INTO v_dossier_id;

  RETURN jsonb_build_object(
    'association_id', v_asso.id,
    'dossier_id', v_dossier_id,
    'siren', v_asso.siren,
    'nom', v_asso.nom,
    'access_token', v_asso.access_token,
    'code_acces', v_asso.code_acces
  );
END;
$$;

-- 5.4 Lecture complète du dossier côté Association (exclut strictement les champs Admin)
CREATE OR REPLACE FUNCTION public.demandesub2027_get_dossier(p_token text)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_asso public.demandesub2027_associations%ROWTYPE;
  v_dossier public.demandesub2027_dossiers%ROWTYPE;
BEGIN
  SELECT * INTO v_asso
  FROM public.demandesub2027_associations
  WHERE access_token = coalesce(p_token, '');

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Lien ou jeton d''accès invalide.';
  END IF;

  SELECT * INTO v_dossier
  FROM public.demandesub2027_dossiers
  WHERE association_id = v_asso.id
    AND annee_campagne = 2027;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Aucun dossier 2027 trouvé pour cette association.';
  END IF;

  RETURN jsonb_build_object(
    'association', jsonb_build_object(
      'id', v_asso.id,
      'siren', v_asso.siren,
      'siret_siege', v_asso.siret_siege,
      'nom', v_asso.nom,
      'commune', v_asso.commune,
      'email_contact', v_asso.email_contact,
      'created_by_self', v_asso.created_by_self,
      'is_verified', v_asso.is_verified
    ),
    'dossier', jsonb_build_object(
      'id', v_dossier.id,
      'annee_campagne', v_dossier.annee_campagne,
      'parcours', v_dossier.parcours,
      'statut', v_dossier.statut,
      'declarant_nom', v_dossier.declarant_nom,
      'nb_min_ca_statuts', v_dossier.nb_min_ca_statuts,
      'nb_adherents', v_dossier.nb_adherents,
      'membres_ca', v_dossier.membres_ca,
      'membres_bureau', v_dossier.membres_bureau,
      'subv_ccmvr_histo', v_dossier.subv_ccmvr_histo,
      'subvention_demandee_total', v_dossier.subvention_demandee_total,
      'motivation_globale', v_dossier.motivation_globale,
      'projet_asso_2026', v_dossier.projet_asso_2026,
      'projet_asso_2027', v_dossier.projet_asso_2027,
      'rh_globales', v_dossier.rh_globales,
      'commentaire_charges', v_dossier.commentaire_charges,
      'commentaire_recettes', v_dossier.commentaire_recettes,
      'no_cr_n1', v_dossier.no_cr_n1,
      'no_bilan_n1', v_dossier.no_bilan_n1,
      'declaration', v_dossier.declaration,
      'submitted_at', v_dossier.submitted_at,
      'validated_at', v_dossier.validated_at,
      'updated_at', v_dossier.updated_at
    ),
    'services', COALESCE((
      SELECT jsonb_agg(to_jsonb(s) ORDER BY s.ordre, s.created_at)
      FROM public.demandesub2027_services s
      WHERE s.dossier_id = v_dossier.id
    ), '[]'::jsonb),
    'charges', COALESCE((
      SELECT jsonb_agg(
        to_jsonb(c) || jsonb_build_object('service_client_key', s.client_key)
        ORDER BY c.service_id NULLS FIRST, c.annee DESC
      )
      FROM public.demandesub2027_charges c
      LEFT JOIN public.demandesub2027_services s ON s.id = c.service_id
      WHERE c.dossier_id = v_dossier.id
    ), '[]'::jsonb),
    'recettes', COALESCE((
      SELECT jsonb_agg(
        to_jsonb(r) || jsonb_build_object('service_client_key', s.client_key)
        ORDER BY r.service_id NULLS FIRST, r.annee DESC
      )
      FROM public.demandesub2027_recettes r
      LEFT JOIN public.demandesub2027_services s ON s.id = r.service_id
      WHERE r.dossier_id = v_dossier.id
    ), '[]'::jsonb),
    'bilan', COALESCE((
      SELECT jsonb_agg(to_jsonb(b) ORDER BY b.annee DESC)
      FROM public.demandesub2027_bilan b
      WHERE b.dossier_id = v_dossier.id
    ), '[]'::jsonb),
    'documents', COALESCE((
      SELECT jsonb_agg(
        jsonb_build_object(
          'id', doc.id,
          'doc_type', doc.doc_type,
          'file_name', doc.file_name,
          'mime_type', doc.mime_type,
          'size_bytes', doc.size_bytes,
          'uploaded_at', doc.uploaded_at
        )
        ORDER BY doc.uploaded_at DESC
      )
      FROM public.demandesub2027_documents doc
      WHERE doc.dossier_id = v_dossier.id
    ), '[]'::jsonb),
    'historique_modifs', COALESCE((
      SELECT jsonb_agg(to_jsonb(h) ORDER BY h.created_at DESC)
      FROM public.demandesub2027_historique_modifs h
      WHERE h.dossier_id = v_dossier.id
    ), '[]'::jsonb)
  );
END;
$$;

-- 5.5 Sauvegarde atomique complète du dossier côté Association
CREATE OR REPLACE FUNCTION public.demandesub2027_save_dossier(p_token text, p_payload jsonb)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_asso public.demandesub2027_associations%ROWTYPE;
  v_dossier public.demandesub2027_dossiers%ROWTYPE;
  v_asso_json jsonb := coalesce(p_payload->'association', '{}'::jsonb);
  v_dos_json jsonb := coalesce(p_payload->'dossier', '{}'::jsonb);
  v_parcours text;
  v_item jsonb;
  v_keys text[] := ARRAY[]::text[];
  v_service_id uuid;
  v_client_key text;
  v_annee integer;
  v_subv_total numeric(12,2);
  v_service_count integer;
BEGIN
  SELECT * INTO v_asso
  FROM public.demandesub2027_associations
  WHERE access_token = coalesce(p_token, '');

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Lien ou jeton d''accès invalide.';
  END IF;

  SELECT * INTO v_dossier
  FROM public.demandesub2027_dossiers
  WHERE association_id = v_asso.id
    AND annee_campagne = 2027
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Aucun dossier 2027 trouvé pour cette association.';
  END IF;

  IF v_dossier.statut NOT IN ('non_commence', 'brouillon', 'a_corriger') THEN
    RAISE EXCEPTION 'Ce dossier est verrouillé (statut : %) et ne peut plus être modifié.', v_dossier.statut;
  END IF;

  -- 1) Mise à jour identité association (SIREN, access_token, code_acces non modifiables)
  IF p_payload ? 'association' THEN
    UPDATE public.demandesub2027_associations
    SET
      siret_siege = CASE
        WHEN v_asso_json ? 'siret_siege' THEN NULLIF(regexp_replace(coalesce(v_asso_json->>'siret_siege', ''), '\D', '', 'g'), '')
        ELSE siret_siege
      END,
      nom = CASE
        WHEN v_asso_json ? 'nom' AND length(trim(coalesce(v_asso_json->>'nom', ''))) > 0 THEN trim(v_asso_json->>'nom')
        ELSE nom
      END,
      commune = CASE
        WHEN v_asso_json ? 'commune' THEN NULLIF(trim(coalesce(v_asso_json->>'commune', '')), '')
        ELSE commune
      END,
      email_contact = CASE
        WHEN v_asso_json ? 'email_contact' THEN NULLIF(lower(trim(coalesce(v_asso_json->>'email_contact', ''))), '')
        ELSE email_contact
      END
    WHERE id = v_asso.id;
  END IF;

  -- 2) Mise à jour des champs du dossier
  v_parcours := coalesce(NULLIF(v_dos_json->>'parcours', ''), v_dossier.parcours);
  IF v_parcours NOT IN ('en_ligne', 'cerfa') THEN
    v_parcours := v_dossier.parcours;
  END IF;

  UPDATE public.demandesub2027_dossiers
  SET
    parcours = v_parcours,
    statut = CASE WHEN statut = 'non_commence' THEN 'brouillon' ELSE statut END,
    declarant_nom = CASE WHEN v_dos_json ? 'declarant_nom' THEN NULLIF(trim(coalesce(v_dos_json->>'declarant_nom', '')), '') ELSE declarant_nom END,
    nb_min_ca_statuts = CASE WHEN v_dos_json ? 'nb_min_ca_statuts' THEN NULLIF(v_dos_json->>'nb_min_ca_statuts', '')::integer ELSE nb_min_ca_statuts END,
    nb_adherents = CASE WHEN v_dos_json ? 'nb_adherents' THEN NULLIF(v_dos_json->>'nb_adherents', '')::integer ELSE nb_adherents END,
    membres_ca = CASE WHEN v_dos_json ? 'membres_ca' THEN coalesce(v_dos_json->'membres_ca', '[]'::jsonb) ELSE membres_ca END,
    membres_bureau = CASE WHEN v_dos_json ? 'membres_bureau' THEN coalesce(v_dos_json->'membres_bureau', '[]'::jsonb) ELSE membres_bureau END,
    subv_ccmvr_histo = CASE WHEN v_dos_json ? 'subv_ccmvr_histo' THEN coalesce(v_dos_json->'subv_ccmvr_histo', '{}'::jsonb) ELSE subv_ccmvr_histo END,
    subvention_demandee_total = CASE WHEN v_dos_json ? 'subvention_demandee_total' THEN coalesce(NULLIF(v_dos_json->>'subvention_demandee_total', '')::numeric(12,2), 0) ELSE subvention_demandee_total END,
    motivation_globale = CASE WHEN v_dos_json ? 'motivation_globale' THEN v_dos_json->>'motivation_globale' ELSE motivation_globale END,
    projet_asso_2026 = CASE WHEN v_dos_json ? 'projet_asso_2026' THEN v_dos_json->>'projet_asso_2026' ELSE projet_asso_2026 END,
    projet_asso_2027 = CASE WHEN v_dos_json ? 'projet_asso_2027' THEN v_dos_json->>'projet_asso_2027' ELSE projet_asso_2027 END,
    rh_globales = CASE WHEN v_dos_json ? 'rh_globales' THEN coalesce(v_dos_json->'rh_globales', '{}'::jsonb) ELSE rh_globales END,
    commentaire_charges = CASE WHEN v_dos_json ? 'commentaire_charges' THEN v_dos_json->>'commentaire_charges' ELSE commentaire_charges END,
    commentaire_recettes = CASE WHEN v_dos_json ? 'commentaire_recettes' THEN v_dos_json->>'commentaire_recettes' ELSE commentaire_recettes END,
    no_cr_n1 = CASE WHEN v_dos_json ? 'no_cr_n1' THEN coalesce((v_dos_json->>'no_cr_n1')::boolean, false) ELSE no_cr_n1 END,
    no_bilan_n1 = CASE WHEN v_dos_json ? 'no_bilan_n1' THEN coalesce((v_dos_json->>'no_bilan_n1')::boolean, false) ELSE no_bilan_n1 END,
    declaration = CASE WHEN v_dos_json ? 'declaration' THEN coalesce(v_dos_json->'declaration', '{}'::jsonb) ELSE declaration END
  WHERE id = v_dossier.id;

  -- 3) Synchronisation des services (par client_key)
  IF p_payload ? 'services' THEN
    FOR v_item IN SELECT value FROM jsonb_array_elements(coalesce(p_payload->'services', '[]'::jsonb))
    LOOP
      v_client_key := NULLIF(trim(coalesce(v_item->>'client_key', '')), '');
      IF v_client_key IS NULL THEN
        RAISE EXCEPTION 'Chaque service doit posséder un identifiant client_key.';
      END IF;
      v_keys := array_append(v_keys, v_client_key);

      INSERT INTO public.demandesub2027_services (
        dossier_id, client_key, ordre, type_service, libelle, sous_options,
        subvention_demandee, motivation, details_2026, details_2027,
        mode_ventilation, pourcentage_cle
      )
      VALUES (
        v_dossier.id,
        v_client_key,
        coalesce(NULLIF(v_item->>'ordre', '')::integer, 0),
        v_item->>'type_service',
        coalesce(NULLIF(trim(coalesce(v_item->>'libelle', '')), ''), v_item->>'type_service'),
        coalesce(v_item->'sous_options', '{}'::jsonb),
        coalesce(NULLIF(v_item->>'subvention_demandee', '')::numeric(12,2), 0),
        v_item->>'motivation',
        coalesce(v_item->'details_2026', '{}'::jsonb),
        coalesce(v_item->'details_2027', '{}'::jsonb),
        coalesce(NULLIF(v_item->>'mode_ventilation', ''), 'analytique_reel'),
        NULLIF(v_item->>'pourcentage_cle', '')::numeric(5,2)
      )
      ON CONFLICT (dossier_id, client_key) DO UPDATE SET
        ordre = EXCLUDED.ordre,
        type_service = EXCLUDED.type_service,
        libelle = EXCLUDED.libelle,
        sous_options = EXCLUDED.sous_options,
        subvention_demandee = EXCLUDED.subvention_demandee,
        motivation = EXCLUDED.motivation,
        details_2026 = EXCLUDED.details_2026,
        details_2027 = EXCLUDED.details_2027,
        mode_ventilation = EXCLUDED.mode_ventilation,
        pourcentage_cle = EXCLUDED.pourcentage_cle;
    END LOOP;

    DELETE FROM public.demandesub2027_services
    WHERE dossier_id = v_dossier.id
      AND NOT (client_key = ANY(v_keys));

    SELECT count(*), coalesce(sum(subvention_demandee), 0)
    INTO v_service_count, v_subv_total
    FROM public.demandesub2027_services
    WHERE dossier_id = v_dossier.id;

    IF v_service_count > 0 THEN
      UPDATE public.demandesub2027_dossiers
      SET subvention_demandee_total = v_subv_total
      WHERE id = v_dossier.id;
    END IF;
  END IF;

  -- 4) Synchronisation des Charges
  IF p_payload ? 'charges' THEN
    FOR v_item IN SELECT value FROM jsonb_array_elements(coalesce(p_payload->'charges', '[]'::jsonb))
    LOOP
      v_annee := (v_item->>'annee')::integer;
      v_client_key := NULLIF(trim(coalesce(v_item->>'service_client_key', '')), '');
      v_service_id := NULL;

      IF v_client_key IS NOT NULL THEN
        SELECT id INTO v_service_id
        FROM public.demandesub2027_services
        WHERE dossier_id = v_dossier.id AND client_key = v_client_key;

        IF v_service_id IS NULL THEN
          CONTINUE;
        END IF;
      END IF;

      IF v_service_id IS NULL THEN
        INSERT INTO public.demandesub2027_charges (
          dossier_id, service_id, annee,
          total_60_61_62, c60212_fournitures, c60214_alimentation, c60635_petit_equip,
          c611_prestations, c6132_loyer, c6135_loc_materiel, c6156_maintenance,
          c621_personnel_ext, c622_honoraires, c624_transport, autres_60_61_62_saisi,
          c63_impots, c64_personnel, c65_autres_gestion, c66_financieres,
          c67_exceptionnelles, c68_dotations, autres_charges_service, heures_benevolat
        )
        VALUES (
          v_dossier.id, NULL, v_annee,
          NULLIF(v_item->>'total_60_61_62', '')::numeric(12,2),
          NULLIF(v_item->>'c60212_fournitures', '')::numeric(12,2),
          NULLIF(v_item->>'c60214_alimentation', '')::numeric(12,2),
          NULLIF(v_item->>'c60635_petit_equip', '')::numeric(12,2),
          NULLIF(v_item->>'c611_prestations', '')::numeric(12,2),
          NULLIF(v_item->>'c6132_loyer', '')::numeric(12,2),
          NULLIF(v_item->>'c6135_loc_materiel', '')::numeric(12,2),
          NULLIF(v_item->>'c6156_maintenance', '')::numeric(12,2),
          NULLIF(v_item->>'c621_personnel_ext', '')::numeric(12,2),
          NULLIF(v_item->>'c622_honoraires', '')::numeric(12,2),
          NULLIF(v_item->>'c624_transport', '')::numeric(12,2),
          NULLIF(v_item->>'autres_60_61_62_saisi', '')::numeric(12,2),
          NULLIF(v_item->>'c63_impots', '')::numeric(12,2),
          NULLIF(v_item->>'c64_personnel', '')::numeric(12,2),
          NULLIF(v_item->>'c65_autres_gestion', '')::numeric(12,2),
          NULLIF(v_item->>'c66_financieres', '')::numeric(12,2),
          NULLIF(v_item->>'c67_exceptionnelles', '')::numeric(12,2),
          NULLIF(v_item->>'c68_dotations', '')::numeric(12,2),
          NULLIF(v_item->>'autres_charges_service', '')::numeric(12,2),
          NULLIF(v_item->>'heures_benevolat', '')::numeric(12,2)
        )
        ON CONFLICT (dossier_id, annee) WHERE service_id IS NULL DO UPDATE SET
          total_60_61_62 = EXCLUDED.total_60_61_62,
          c60212_fournitures = EXCLUDED.c60212_fournitures,
          c60214_alimentation = EXCLUDED.c60214_alimentation,
          c60635_petit_equip = EXCLUDED.c60635_petit_equip,
          c611_prestations = EXCLUDED.c611_prestations,
          c6132_loyer = EXCLUDED.c6132_loyer,
          c6135_loc_materiel = EXCLUDED.c6135_loc_materiel,
          c6156_maintenance = EXCLUDED.c6156_maintenance,
          c621_personnel_ext = EXCLUDED.c621_personnel_ext,
          c622_honoraires = EXCLUDED.c622_honoraires,
          c624_transport = EXCLUDED.c624_transport,
          autres_60_61_62_saisi = EXCLUDED.autres_60_61_62_saisi,
          c63_impots = EXCLUDED.c63_impots,
          c64_personnel = EXCLUDED.c64_personnel,
          c65_autres_gestion = EXCLUDED.c65_autres_gestion,
          c66_financieres = EXCLUDED.c66_financieres,
          c67_exceptionnelles = EXCLUDED.c67_exceptionnelles,
          c68_dotations = EXCLUDED.c68_dotations,
          autres_charges_service = EXCLUDED.autres_charges_service,
          heures_benevolat = EXCLUDED.heures_benevolat;
      ELSE
        INSERT INTO public.demandesub2027_charges (
          dossier_id, service_id, annee,
          total_60_61_62, c60212_fournitures, c60214_alimentation, c60635_petit_equip,
          c611_prestations, c6132_loyer, c6135_loc_materiel, c6156_maintenance,
          c621_personnel_ext, c622_honoraires, c624_transport, autres_60_61_62_saisi,
          c63_impots, c64_personnel, c65_autres_gestion, c66_financieres,
          c67_exceptionnelles, c68_dotations, autres_charges_service, heures_benevolat
        )
        VALUES (
          v_dossier.id, v_service_id, v_annee,
          NULLIF(v_item->>'total_60_61_62', '')::numeric(12,2),
          NULLIF(v_item->>'c60212_fournitures', '')::numeric(12,2),
          NULLIF(v_item->>'c60214_alimentation', '')::numeric(12,2),
          NULLIF(v_item->>'c60635_petit_equip', '')::numeric(12,2),
          NULLIF(v_item->>'c611_prestations', '')::numeric(12,2),
          NULLIF(v_item->>'c6132_loyer', '')::numeric(12,2),
          NULLIF(v_item->>'c6135_loc_materiel', '')::numeric(12,2),
          NULLIF(v_item->>'c6156_maintenance', '')::numeric(12,2),
          NULLIF(v_item->>'c621_personnel_ext', '')::numeric(12,2),
          NULLIF(v_item->>'c622_honoraires', '')::numeric(12,2),
          NULLIF(v_item->>'c624_transport', '')::numeric(12,2),
          NULLIF(v_item->>'autres_60_61_62_saisi', '')::numeric(12,2),
          NULLIF(v_item->>'c63_impots', '')::numeric(12,2),
          NULLIF(v_item->>'c64_personnel', '')::numeric(12,2),
          NULLIF(v_item->>'c65_autres_gestion', '')::numeric(12,2),
          NULLIF(v_item->>'c66_financieres', '')::numeric(12,2),
          NULLIF(v_item->>'c67_exceptionnelles', '')::numeric(12,2),
          NULLIF(v_item->>'c68_dotations', '')::numeric(12,2),
          NULLIF(v_item->>'autres_charges_service', '')::numeric(12,2),
          NULLIF(v_item->>'heures_benevolat', '')::numeric(12,2)
        )
        ON CONFLICT (dossier_id, service_id, annee) WHERE service_id IS NOT NULL DO UPDATE SET
          total_60_61_62 = EXCLUDED.total_60_61_62,
          c60212_fournitures = EXCLUDED.c60212_fournitures,
          c60214_alimentation = EXCLUDED.c60214_alimentation,
          c60635_petit_equip = EXCLUDED.c60635_petit_equip,
          c611_prestations = EXCLUDED.c611_prestations,
          c6132_loyer = EXCLUDED.c6132_loyer,
          c6135_loc_materiel = EXCLUDED.c6135_loc_materiel,
          c6156_maintenance = EXCLUDED.c6156_maintenance,
          c621_personnel_ext = EXCLUDED.c621_personnel_ext,
          c622_honoraires = EXCLUDED.c622_honoraires,
          c624_transport = EXCLUDED.c624_transport,
          autres_60_61_62_saisi = EXCLUDED.autres_60_61_62_saisi,
          c63_impots = EXCLUDED.c63_impots,
          c64_personnel = EXCLUDED.c64_personnel,
          c65_autres_gestion = EXCLUDED.c65_autres_gestion,
          c66_financieres = EXCLUDED.c66_financieres,
          c67_exceptionnelles = EXCLUDED.c67_exceptionnelles,
          c68_dotations = EXCLUDED.c68_dotations,
          autres_charges_service = EXCLUDED.autres_charges_service,
          heures_benevolat = EXCLUDED.heures_benevolat;
      END IF;
    END LOOP;
  END IF;

  -- 5) Synchronisation des Recettes
  IF p_payload ? 'recettes' THEN
    FOR v_item IN SELECT value FROM jsonb_array_elements(coalesce(p_payload->'recettes', '[]'::jsonb))
    LOOP
      v_annee := (v_item->>'annee')::integer;
      v_client_key := NULLIF(trim(coalesce(v_item->>'service_client_key', '')), '');
      v_service_id := NULL;

      IF v_client_key IS NOT NULL THEN
        SELECT id INTO v_service_id
        FROM public.demandesub2027_services
        WHERE dossier_id = v_dossier.id AND client_key = v_client_key;

        IF v_service_id IS NULL THEN
          CONTINUE;
        END IF;
      END IF;

      IF v_service_id IS NULL THEN
        INSERT INTO public.demandesub2027_recettes (
          dossier_id, service_id, annee,
          total_70_73, r70_familles, r70_73_ps_caf, r70_73_ctg_caf, r70_75_cotisations,
          total_74, r74_ccmvr, r74_ajc, r76_financiers, r77_exceptionnels,
          r78_reprises, r79_transferts, r75_autres, autres_recettes_service
        )
        VALUES (
          v_dossier.id, NULL, v_annee,
          NULLIF(v_item->>'total_70_73', '')::numeric(12,2),
          NULLIF(v_item->>'r70_familles', '')::numeric(12,2),
          NULLIF(v_item->>'r70_73_ps_caf', '')::numeric(12,2),
          NULLIF(v_item->>'r70_73_ctg_caf', '')::numeric(12,2),
          NULLIF(v_item->>'r70_75_cotisations', '')::numeric(12,2),
          NULLIF(v_item->>'total_74', '')::numeric(12,2),
          NULLIF(v_item->>'r74_ccmvr', '')::numeric(12,2),
          NULLIF(v_item->>'r74_ajc', '')::numeric(12,2),
          NULLIF(v_item->>'r76_financiers', '')::numeric(12,2),
          NULLIF(v_item->>'r77_exceptionnels', '')::numeric(12,2),
          NULLIF(v_item->>'r78_reprises', '')::numeric(12,2),
          NULLIF(v_item->>'r79_transferts', '')::numeric(12,2),
          NULLIF(v_item->>'r75_autres', '')::numeric(12,2),
          NULLIF(v_item->>'autres_recettes_service', '')::numeric(12,2)
        )
        ON CONFLICT (dossier_id, annee) WHERE service_id IS NULL DO UPDATE SET
          total_70_73 = EXCLUDED.total_70_73,
          r70_familles = EXCLUDED.r70_familles,
          r70_73_ps_caf = EXCLUDED.r70_73_ps_caf,
          r70_73_ctg_caf = EXCLUDED.r70_73_ctg_caf,
          r70_75_cotisations = EXCLUDED.r70_75_cotisations,
          total_74 = EXCLUDED.total_74,
          r74_ccmvr = EXCLUDED.r74_ccmvr,
          r74_ajc = EXCLUDED.r74_ajc,
          r76_financiers = EXCLUDED.r76_financiers,
          r77_exceptionnels = EXCLUDED.r77_exceptionnels,
          r78_reprises = EXCLUDED.r78_reprises,
          r79_transferts = EXCLUDED.r79_transferts,
          r75_autres = EXCLUDED.r75_autres,
          autres_recettes_service = EXCLUDED.autres_recettes_service;
      ELSE
        INSERT INTO public.demandesub2027_recettes (
          dossier_id, service_id, annee,
          total_70_73, r70_familles, r70_73_ps_caf, r70_73_ctg_caf, r70_75_cotisations,
          total_74, r74_ccmvr, r74_ajc, r76_financiers, r77_exceptionnels,
          r78_reprises, r79_transferts, r75_autres, autres_recettes_service
        )
        VALUES (
          v_dossier.id, v_service_id, v_annee,
          NULLIF(v_item->>'total_70_73', '')::numeric(12,2),
          NULLIF(v_item->>'r70_familles', '')::numeric(12,2),
          NULLIF(v_item->>'r70_73_ps_caf', '')::numeric(12,2),
          NULLIF(v_item->>'r70_73_ctg_caf', '')::numeric(12,2),
          NULLIF(v_item->>'r70_75_cotisations', '')::numeric(12,2),
          NULLIF(v_item->>'total_74', '')::numeric(12,2),
          NULLIF(v_item->>'r74_ccmvr', '')::numeric(12,2),
          NULLIF(v_item->>'r74_ajc', '')::numeric(12,2),
          NULLIF(v_item->>'r76_financiers', '')::numeric(12,2),
          NULLIF(v_item->>'r77_exceptionnels', '')::numeric(12,2),
          NULLIF(v_item->>'r78_reprises', '')::numeric(12,2),
          NULLIF(v_item->>'r79_transferts', '')::numeric(12,2),
          NULLIF(v_item->>'r75_autres', '')::numeric(12,2),
          NULLIF(v_item->>'autres_recettes_service', '')::numeric(12,2)
        )
        ON CONFLICT (dossier_id, service_id, annee) WHERE service_id IS NOT NULL DO UPDATE SET
          total_70_73 = EXCLUDED.total_70_73,
          r70_familles = EXCLUDED.r70_familles,
          r70_73_ps_caf = EXCLUDED.r70_73_ps_caf,
          r70_73_ctg_caf = EXCLUDED.r70_73_ctg_caf,
          r70_75_cotisations = EXCLUDED.r70_75_cotisations,
          total_74 = EXCLUDED.total_74,
          r74_ccmvr = EXCLUDED.r74_ccmvr,
          r74_ajc = EXCLUDED.r74_ajc,
          r76_financiers = EXCLUDED.r76_financiers,
          r77_exceptionnels = EXCLUDED.r77_exceptionnels,
          r78_reprises = EXCLUDED.r78_reprises,
          r79_transferts = EXCLUDED.r79_transferts,
          r75_autres = EXCLUDED.r75_autres,
          autres_recettes_service = EXCLUDED.autres_recettes_service;
      END IF;
    END LOOP;
  END IF;

  -- 6) Synchronisation du Bilan comptable
  IF p_payload ? 'bilan' THEN
    FOR v_item IN SELECT value FROM jsonb_array_elements(coalesce(p_payload->'bilan', '[]'::jsonb))
    LOOP
      v_annee := (v_item->>'annee')::integer;
      INSERT INTO public.demandesub2027_bilan (
        dossier_id, annee,
        actif_immobilise, actif_circulant_total, creances_clients, disponibilites,
        stock, vmp, charges_constatees_avance, total_actif,
        fonds_propres_total, fonds_associatifs, reserves, report_a_nouveau,
        resultat_exercice, subventions_investissement, fonds_dedies, provisions,
        dettes_total, dettes_plus_1an, dettes_moins_1an,
        dettes_fournisseurs_fisc_soc, produits_constates_avance, total_passif
      )
      VALUES (
        v_dossier.id, v_annee,
        NULLIF(v_item->>'actif_immobilise', '')::numeric(12,2),
        NULLIF(v_item->>'actif_circulant_total', '')::numeric(12,2),
        NULLIF(v_item->>'creances_clients', '')::numeric(12,2),
        NULLIF(v_item->>'disponibilites', '')::numeric(12,2),
        NULLIF(v_item->>'stock', '')::numeric(12,2),
        NULLIF(v_item->>'vmp', '')::numeric(12,2),
        NULLIF(v_item->>'charges_constatees_avance', '')::numeric(12,2),
        NULLIF(v_item->>'total_actif', '')::numeric(12,2),
        NULLIF(v_item->>'fonds_propres_total', '')::numeric(12,2),
        NULLIF(v_item->>'fonds_associatifs', '')::numeric(12,2),
        NULLIF(v_item->>'reserves', '')::numeric(12,2),
        NULLIF(v_item->>'report_a_nouveau', '')::numeric(12,2),
        NULLIF(v_item->>'resultat_exercice', '')::numeric(12,2),
        NULLIF(v_item->>'subventions_investissement', '')::numeric(12,2),
        NULLIF(v_item->>'fonds_dedies', '')::numeric(12,2),
        NULLIF(v_item->>'provisions', '')::numeric(12,2),
        NULLIF(v_item->>'dettes_total', '')::numeric(12,2),
        NULLIF(v_item->>'dettes_plus_1an', '')::numeric(12,2),
        NULLIF(v_item->>'dettes_moins_1an', '')::numeric(12,2),
        NULLIF(v_item->>'dettes_fournisseurs_fisc_soc', '')::numeric(12,2),
        NULLIF(v_item->>'produits_constates_avance', '')::numeric(12,2),
        NULLIF(v_item->>'total_passif', '')::numeric(12,2)
      )
      ON CONFLICT (dossier_id, annee) DO UPDATE SET
        actif_immobilise = EXCLUDED.actif_immobilise,
        actif_circulant_total = EXCLUDED.actif_circulant_total,
        creances_clients = EXCLUDED.creances_clients,
        disponibilites = EXCLUDED.disponibilites,
        stock = EXCLUDED.stock,
        vmp = EXCLUDED.vmp,
        charges_constatees_avance = EXCLUDED.charges_constatees_avance,
        total_actif = EXCLUDED.total_actif,
        fonds_propres_total = EXCLUDED.fonds_propres_total,
        fonds_associatifs = EXCLUDED.fonds_associatifs,
        reserves = EXCLUDED.reserves,
        report_a_nouveau = EXCLUDED.report_a_nouveau,
        resultat_exercice = EXCLUDED.resultat_exercice,
        subventions_investissement = EXCLUDED.subventions_investissement,
        fonds_dedies = EXCLUDED.fonds_dedies,
        provisions = EXCLUDED.provisions,
        dettes_total = EXCLUDED.dettes_total,
        dettes_plus_1an = EXCLUDED.dettes_plus_1an,
        dettes_moins_1an = EXCLUDED.dettes_moins_1an,
        dettes_fournisseurs_fisc_soc = EXCLUDED.dettes_fournisseurs_fisc_soc,
        produits_constates_avance = EXCLUDED.produits_constates_avance,
        total_passif = EXCLUDED.total_passif;
    END LOOP;
  END IF;

  -- 7) Journalisation des modifications effectuées sur les années historiques (2024/2025)
  IF p_payload ? 'historique_modifs_nouveaux' THEN
    FOR v_item IN SELECT value FROM jsonb_array_elements(coalesce(p_payload->'historique_modifs_nouveaux', '[]'::jsonb))
    LOOP
      INSERT INTO public.demandesub2027_historique_modifs (
        dossier_id, table_cible, annee, champ, service_libelle,
        ancienne_valeur, nouvelle_valeur, motif, auteur
      )
      VALUES (
        v_dossier.id,
        coalesce(v_item->>'table_cible', 'inconnu'),
        coalesce((v_item->>'annee')::integer, 2025),
        coalesce(v_item->>'champ', ''),
        v_item->>'service_libelle',
        v_item->>'ancienne_valeur',
        v_item->>'nouvelle_valeur',
        coalesce(NULLIF(trim(coalesce(v_item->>'motif', '')), ''), 'Correction signalée par l''association'),
        'association'
      );
    END LOOP;
  END IF;

  RETURN public.demandesub2027_get_dossier(p_token);
END;
$$;

-- 5.6 Validation & soumission définitive du dossier par l'association
CREATE OR REPLACE FUNCTION public.demandesub2027_submit_dossier(p_token text, p_payload jsonb DEFAULT NULL)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_asso public.demandesub2027_associations%ROWTYPE;
  v_dossier public.demandesub2027_dossiers%ROWTYPE;
  v_service_count integer;
  v_cerfa_count integer;
BEGIN
  IF p_payload IS NOT NULL AND p_payload <> '{}'::jsonb THEN
    PERFORM public.demandesub2027_save_dossier(p_token, p_payload);
  END IF;

  SELECT * INTO v_asso
  FROM public.demandesub2027_associations
  WHERE access_token = coalesce(p_token, '');

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Lien ou jeton d''accès invalide.';
  END IF;

  SELECT * INTO v_dossier
  FROM public.demandesub2027_dossiers
  WHERE association_id = v_asso.id AND annee_campagne = 2027
  FOR UPDATE;

  IF v_dossier.statut NOT IN ('non_commence', 'brouillon', 'a_corriger') THEN
    RAISE EXCEPTION 'Ce dossier a déjà été soumis.';
  END IF;

  IF length(trim(coalesce(v_asso.nom, ''))) = 0
     OR v_asso.email_contact IS NULL
     OR length(trim(coalesce(v_dossier.declarant_nom, ''))) = 0 THEN
    RAISE EXCEPTION 'Identité incomplète (nom, email et déclarant obligatoires).';
  END IF;

  IF coalesce(v_dossier.subvention_demandee_total, 0) <= 0 THEN
    RAISE EXCEPTION 'Le montant total de subvention demandé en 2027 doit être supérieur à 0 €.';
  END IF;

  IF v_dossier.parcours = 'en_ligne' THEN
    SELECT count(*) INTO v_service_count
    FROM public.demandesub2027_services
    WHERE dossier_id = v_dossier.id;

    IF v_service_count = 0 THEN
      RAISE EXCEPTION 'Veuillez sélectionner au moins un service dans l''onglet Services.';
    END IF;
  ELSE
    SELECT count(*) INTO v_cerfa_count
    FROM public.demandesub2027_documents
    WHERE dossier_id = v_dossier.id AND doc_type = 'cerfa';

    IF v_cerfa_count = 0 THEN
      RAISE EXCEPTION 'Veuillez déposer votre formulaire CERFA (PDF) avant de valider.';
    END IF;
  END IF;

  UPDATE public.demandesub2027_dossiers
  SET
    statut = 'soumis',
    submitted_at = now()
  WHERE id = v_dossier.id;

  RETURN public.demandesub2027_get_dossier(p_token);
END;
$$;

-- 5.7 Enregistrement des métadonnées d'une pièce jointe déposée dans Storage
CREATE OR REPLACE FUNCTION public.demandesub2027_register_document(
  p_token text,
  p_doc_type text,
  p_storage_path text,
  p_file_name text,
  p_mime_type text,
  p_size_bytes bigint
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_asso public.demandesub2027_associations%ROWTYPE;
  v_dossier public.demandesub2027_dossiers%ROWTYPE;
  v_doc public.demandesub2027_documents%ROWTYPE;
BEGIN
  SELECT * INTO v_asso
  FROM public.demandesub2027_associations
  WHERE access_token = coalesce(p_token, '');

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Jeton d''accès invalide.';
  END IF;

  SELECT * INTO v_dossier
  FROM public.demandesub2027_dossiers
  WHERE association_id = v_asso.id AND annee_campagne = 2027;

  IF NOT FOUND OR v_dossier.statut NOT IN ('non_commence', 'brouillon', 'a_corriger') THEN
    RAISE EXCEPTION 'Dossier verrouillé : impossible d''ajouter un document.';
  END IF;

  IF p_doc_type NOT IN ('rib', 'cerfa', 'autre') THEN
    RAISE EXCEPTION 'Type de document invalide.';
  END IF;

  IF coalesce(p_storage_path, '') NOT LIKE (p_token || '/%') THEN
    RAISE EXCEPTION 'Chemin de stockage non autorisé.';
  END IF;

  IF p_size_bytes IS NULL OR p_size_bytes <= 0 OR p_size_bytes > 3145728 THEN
    RAISE EXCEPTION 'Taille de fichier invalide (maximum 3 Mo).';
  END IF;

  INSERT INTO public.demandesub2027_documents (
    dossier_id, doc_type, storage_path, file_name, mime_type, size_bytes
  )
  VALUES (
    v_dossier.id, p_doc_type, p_storage_path, p_file_name, p_mime_type, p_size_bytes
  )
  RETURNING * INTO v_doc;

  RETURN jsonb_build_object(
    'id', v_doc.id,
    'doc_type', v_doc.doc_type,
    'file_name', v_doc.file_name,
    'mime_type', v_doc.mime_type,
    'size_bytes', v_doc.size_bytes,
    'uploaded_at', v_doc.uploaded_at
  );
END;
$$;

-- 5.8 Suppression Admin d'une association (notamment compte auto-créé non légitime)
-- Retourne les storage_path à nettoyer via l'API Storage par le client Admin.
CREATE OR REPLACE FUNCTION public.demandesub2027_delete_association_admin(p_association_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_paths jsonb;
BEGIN
  IF NOT public.demandesub2027_is_admin() THEN
    RAISE EXCEPTION 'Action réservée à l''administrateur CCMVR (admin@ccmvr.fr).';
  END IF;

  SELECT coalesce(jsonb_agg(doc.storage_path), '[]'::jsonb)
  INTO v_paths
  FROM public.demandesub2027_documents doc
  JOIN public.demandesub2027_dossiers d ON d.id = doc.dossier_id
  WHERE d.association_id = p_association_id;

  DELETE FROM public.demandesub2027_associations
  WHERE id = p_association_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Association introuvable.';
  END IF;

  RETURN jsonb_build_object(
    'deleted', true,
    'storage_paths', v_paths
  );
END;
$$;

-- Droits d'exécution RPC
GRANT EXECUTE ON FUNCTION public.demandesub2027_is_admin() TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.demandesub2027_is_valid_upload_token(text) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.demandesub2027_auth_by_code(text, text) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.demandesub2027_register_new_asso(text, text, text, text, text, text) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.demandesub2027_get_dossier(text) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.demandesub2027_save_dossier(text, jsonb) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.demandesub2027_submit_dossier(text, jsonb) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.demandesub2027_register_document(text, text, text, text, text, bigint) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.demandesub2027_delete_association_admin(uuid) TO authenticated;

-- ----------------------------------------------------------------------------
-- 6. SUPABASE STORAGE — Bucket privé demandesub2027_docs (RIB / CERFA / PJ)
-- ----------------------------------------------------------------------------

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'demandesub2027_docs',
  'demandesub2027_docs',
  false,
  3145728,
  ARRAY['application/pdf', 'image/jpeg', 'image/png']
)
ON CONFLICT (id) DO UPDATE SET
  public = EXCLUDED.public,
  file_size_limit = EXCLUDED.file_size_limit,
  allowed_mime_types = EXCLUDED.allowed_mime_types;

-- Les associations peuvent uniquement déposer (INSERT avec upsert: false côté JS)
-- dans leur dossier <access_token>/... tant que le dossier n'est pas verrouillé.
DROP POLICY IF EXISTS demandesub2027_storage_anon_insert ON storage.objects;
CREATE POLICY demandesub2027_storage_anon_insert
  ON storage.objects
  FOR INSERT
  TO anon, authenticated
  WITH CHECK (
    bucket_id = 'demandesub2027_docs'
    AND (
      public.demandesub2027_is_admin()
      OR public.demandesub2027_is_valid_upload_token((storage.foldername(name))[1])
    )
  );

-- Lecture et suppression exclusives pour admin@ccmvr.fr
DROP POLICY IF EXISTS demandesub2027_storage_admin_select ON storage.objects;
CREATE POLICY demandesub2027_storage_admin_select
  ON storage.objects
  FOR SELECT
  TO authenticated
  USING (
    bucket_id = 'demandesub2027_docs'
    AND public.demandesub2027_is_admin()
  );

DROP POLICY IF EXISTS demandesub2027_storage_admin_delete ON storage.objects;
CREATE POLICY demandesub2027_storage_admin_delete
  ON storage.objects
  FOR DELETE
  TO authenticated
  USING (
    bucket_id = 'demandesub2027_docs'
    AND public.demandesub2027_is_admin()
  );
