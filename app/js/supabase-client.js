import { createClient } from 'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2/+esm';
import {
  SUPABASE_URL,
  SUPABASE_PUBLISHABLE_KEY,
  ADMIN_EMAIL,
  STORAGE_BUCKET,
  MAX_FILE_BYTES,
  ALLOWED_MIME_TYPES,
} from './config.js';

export const supabase = createClient(SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY, {
  auth: {
    persistSession: true,
    autoRefreshToken: true,
  },
});

// ---------------------------------------------------------------------------
// API Entreprises (api.gouv.fr) — auto-complétion SIREN / SIRET publique
// ---------------------------------------------------------------------------
export async function lookupSirenApiGouv(query) {
  const clean = String(query || '').replace(/\D/g, '');
  if (clean.length !== 9 && clean.length !== 14) return null;
  const siren = clean.slice(0, 9);
  try {
    const resp = await fetch(`https://recherche-entreprises.api.gouv.fr/search?q=${encodeURIComponent(siren)}&per_page=3`);
    if (!resp.ok) return null;
    const json = await resp.json();
    const match = (json.results || []).find((r) => r.siren === siren) || (json.results || [])[0];
    if (!match) return null;
    const siege = match.siege || {};
    return {
      siren: match.siren,
      siret: clean.length === 14 ? clean : siege.siret || '',
      nom: match.nom_complet || match.nom_raison_sociale || '',
      commune: siege.libelle_commune || '',
    };
  } catch {
    return null;
  }
}

// ---------------------------------------------------------------------------
// RPC Portail Association
// ---------------------------------------------------------------------------
export async function authByCode(sirenOrSiret, code) {
  const { data, error } = await supabase.rpc('demandesub2027_auth_by_code', {
    p_siren: sirenOrSiret,
    p_code: code,
  });
  if (error) throw new Error(error.message);
  return data;
}

export async function registerNewAsso({ siren, siret, nom, email, commune, parcours }) {
  const { data, error } = await supabase.rpc('demandesub2027_register_new_asso', {
    p_siren: siren || '',
    p_siret: siret || '',
    p_nom: nom,
    p_email: email,
    p_commune: commune || null,
    p_parcours: parcours || 'en_ligne',
  });
  if (error) throw new Error(error.message);
  return data;
}

export async function getDossier(token) {
  const { data, error } = await supabase.rpc('demandesub2027_get_dossier', {
    p_token: token,
  });
  if (error) throw new Error(error.message);
  return data;
}

export async function saveDossier(token, payload) {
  const { data, error } = await supabase.rpc('demandesub2027_save_dossier', {
    p_token: token,
    p_payload: payload,
  });
  if (error) throw new Error(error.message);
  return data;
}

export async function submitDossier(token, payload) {
  const { data, error } = await supabase.rpc('demandesub2027_submit_dossier', {
    p_token: token,
    p_payload: payload || null,
  });
  if (error) throw new Error(error.message);
  return data;
}

function sanitizeFileName(name) {
  return String(name || 'document')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/[^a-zA-Z0-9._-]/g, '_')
    .slice(0, 80);
}

export async function uploadDocument(token, dossierId, docType, file, options = {}) {
  if (!file) throw new Error('Aucun fichier sélectionné.');
  if (!ALLOWED_MIME_TYPES.includes(file.type)) {
    throw new Error('Format non accepté. Utilisez uniquement un fichier PDF, JPG ou PNG.');
  }
  if (file.size <= 0 || file.size > MAX_FILE_BYTES) {
    throw new Error('La taille du fichier dépasse la limite autorisée (3 Mo maximum).');
  }

  const prefix = options.fileNamePrefix || '';
  const displayFileName = prefix && !file.name.toUpperCase().startsWith(prefix.toUpperCase())
    ? `${prefix}${file.name}`
    : file.name;
  const storagePrefix = options.storagePrefix || docType;
  const safeName = sanitizeFileName(file.name);
  const storagePath = `${token}/${dossierId}/${storagePrefix}_${Date.now()}_${safeName}`;

  const { error: upErr } = await supabase.storage
    .from(STORAGE_BUCKET)
    .upload(storagePath, file, {
      upsert: false,
      contentType: file.type,
    });
  if (upErr) throw new Error(`Échec de l'envoi du fichier : ${upErr.message}`);

  const { data, error: regErr } = await supabase.rpc('demandesub2027_register_document', {
    p_token: token,
    p_doc_type: docType,
    p_storage_path: storagePath,
    p_file_name: displayFileName,
    p_mime_type: file.type,
    p_size_bytes: file.size,
  });
  if (regErr) throw new Error(regErr.message);
  return data;
}

// ---------------------------------------------------------------------------
// Auth & Opérations Espace Contrôleur de Gestion (admin@ccmvr.fr)
// ---------------------------------------------------------------------------
export async function signInAdmin(email, password) {
  if (String(email || '').trim().toLowerCase() !== ADMIN_EMAIL) {
    throw new Error(`Seul le compte administrateur officiel (${ADMIN_EMAIL}) est autorisé.`);
  }
  const { data, error } = await supabase.auth.signInWithPassword({
    email: ADMIN_EMAIL,
    password,
  });
  if (error) throw new Error(error.message);
  return data;
}

export async function signOutAdmin() {
  await supabase.auth.signOut();
}

export async function getAdminSession() {
  const { data } = await supabase.auth.getSession();
  const user = data?.session?.user;
  if (user && String(user.email || '').toLowerCase() === ADMIN_EMAIL) {
    return data.session;
  }
  return null;
}

export async function adminFetchAllData() {
  const [assos, dossiers, services, charges, recettes, bilans, docs, histo] = await Promise.all([
    supabase.from('demandesub2027_associations').select('*').order('nom'),
    supabase.from('demandesub2027_dossiers').select('*').eq('annee_campagne', 2027),
    supabase.from('demandesub2027_services').select('*').order('ordre'),
    supabase.from('demandesub2027_charges').select('*'),
    supabase.from('demandesub2027_recettes').select('*'),
    supabase.from('demandesub2027_bilan').select('*'),
    supabase.from('demandesub2027_documents').select('*').order('uploaded_at', { ascending: false }),
    supabase.from('demandesub2027_historique_modifs').select('*').order('created_at', { ascending: false }),
  ]);

  for (const res of [assos, dossiers, services, charges, recettes, bilans, docs, histo]) {
    if (res.error) throw new Error(res.error.message);
  }

  return {
    associations: assos.data || [],
    dossiers: dossiers.data || [],
    services: services.data || [],
    charges: charges.data || [],
    recettes: recettes.data || [],
    bilans: bilans.data || [],
    documents: docs.data || [],
    historique_modifs: histo.data || [],
  };
}

export async function adminUpdateDossier(dossierId, patch) {
  const { data, error } = await supabase
    .from('demandesub2027_dossiers')
    .update(patch)
    .eq('id', dossierId)
    .select()
    .single();
  if (error) throw new Error(error.message);
  return data;
}

export async function adminUpdateAssociation(assoId, patch) {
  const { data, error } = await supabase
    .from('demandesub2027_associations')
    .update(patch)
    .eq('id', assoId)
    .select()
    .single();
  if (error) throw new Error(error.message);
  return data;
}

export async function adminCreateAssociation({ siren, siret_siege, nom, commune, email_contact, parcours }) {
  const cleanSiren = String(siren || '').replace(/\D/g, '').slice(0, 9);
  if (!/^[0-9]{9}$/.test(cleanSiren)) throw new Error('SIREN invalide (9 chiffres requis).');

  const { data: asso, error: errA } = await supabase
    .from('demandesub2027_associations')
    .insert({
      siren: cleanSiren,
      siret_siege: siret_siege ? String(siret_siege).replace(/\D/g, '') : null,
      nom: String(nom || '').trim(),
      commune: commune ? String(commune).trim() : null,
      email_contact: email_contact ? String(email_contact).trim().toLowerCase() : null,
      created_by_self: false,
      is_verified: true,
    })
    .select()
    .single();
  if (errA) throw new Error(errA.message);

  const { error: errD } = await supabase
    .from('demandesub2027_dossiers')
    .insert({
      association_id: asso.id,
      annee_campagne: 2027,
      parcours: parcours || 'en_ligne',
      statut: 'non_commence',
    });
  if (errD) throw new Error(errD.message);
  return asso;
}

export async function adminDeleteAssociation(assoId) {
  const { data, error } = await supabase.rpc('demandesub2027_delete_association_admin', {
    p_association_id: assoId,
  });
  if (error) throw new Error(error.message);
  const paths = Array.isArray(data?.storage_paths) ? data.storage_paths : [];
  if (paths.length > 0) {
    await supabase.storage.from(STORAGE_BUCKET).remove(paths);
  }
  return data;
}

export async function adminGetSignedDocUrl(storagePath) {
  const { data, error } = await supabase.storage
    .from(STORAGE_BUCKET)
    .createSignedUrl(storagePath, 180);
  if (error) throw new Error(error.message);
  return data.signedUrl;
}
