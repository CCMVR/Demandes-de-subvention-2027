import { getDossier, saveDossier, submitDossier } from './supabase-client.js';

export const state = {
  token: null,
  data: null, // { association, dossier, services, charges, recettes, bilan, documents, historique_modifs }
  activeTab: 'notice',
  activeChargesSubtab: 'global',
  activeRecettesSubtab: 'global',
  editHistoUnlocked: false,
  pendingHistoTraces: [],
  saveStatus: 'idle', // 'idle' | 'saving' | 'saved' | 'error'
  dirty: false,
};

let saveTimer = null;
const listeners = new Set();

export function subscribe(fn) {
  listeners.add(fn);
  return () => listeners.delete(fn);
}

export function notify(reason = 'update') {
  for (const fn of listeners) fn(state, reason);
}

export function isReadOnly() {
  const st = state.data?.dossier?.statut;
  return st === 'soumis' || st === 'valide';
}

export async function loadByToken(token) {
  state.token = token;
  state.data = await getDossier(token);
  state.editHistoUnlocked = false;
  state.pendingHistoTraces = [];
  state.dirty = false;
  state.saveStatus = 'idle';
  notify('loaded');
}

export function clearSession() {
  if (saveTimer) clearTimeout(saveTimer);
  state.token = null;
  state.data = null;
  state.dirty = false;
  state.saveStatus = 'idle';
  notify('cleared');
}

export function recomputeSubventionTotal() {
  if (!state.data) return;
  if (state.data.dossier.parcours === 'cerfa' && state.data.services.length === 0) return;
  const total = (state.data.services || []).reduce(
    (acc, s) => acc + (Number(s.subvention_demandee) || 0),
    0
  );
  state.data.dossier.subvention_demandee_total = Math.round(total * 100) / 100;
}

export function getOrCreateRow(collectionKey, annee, serviceClientKey = null) {
  const arr = state.data[collectionKey];
  let row = arr.find(
    (r) =>
      Number(r.annee) === Number(annee) &&
      (collectionKey === 'bilan' || (r.service_client_key || null) === (serviceClientKey || null))
  );
  if (!row) {
    row = { annee: Number(annee) };
    if (collectionKey !== 'bilan') {
      row.service_client_key = serviceClientKey || null;
    }
    arr.push(row);
  }
  return row;
}

export function recordHistoricalChange({ tableCible, annee, champ, serviceLibelle, oldVal, newVal, motif }) {
  if (Number(annee) !== 2024 && Number(annee) !== 2025) return;
  if (String(oldVal ?? '') === String(newVal ?? '')) return;
  state.pendingHistoTraces.push({
    table_cible: tableCible,
    annee: Number(annee),
    champ,
    service_libelle: serviceLibelle || null,
    ancienne_valeur: oldVal === null || oldVal === undefined ? null : String(oldVal),
    nouvelle_valeur: newVal === null || newVal === undefined ? null : String(newVal),
    motif: motif || 'Correction saisie par l’association',
  });
}

export function buildSavePayload() {
  const d = state.data;
  return {
    association: {
      siret_siege: d.association.siret_siege,
      nom: d.association.nom,
      commune: d.association.commune,
      email_contact: d.association.email_contact,
    },
    dossier: {
      parcours: d.dossier.parcours,
      declarant_nom: d.dossier.declarant_nom,
      nb_min_ca_statuts: d.dossier.nb_min_ca_statuts,
      nb_adherents: d.dossier.nb_adherents,
      membres_ca: d.dossier.membres_ca || [],
      membres_bureau: d.dossier.membres_bureau || [],
      subv_ccmvr_histo: d.dossier.subv_ccmvr_histo || {},
      subvention_demandee_total: d.dossier.subvention_demandee_total || 0,
      motivation_globale: d.dossier.motivation_globale,
      projet_asso_2026: d.dossier.projet_asso_2026,
      projet_asso_2027: d.dossier.projet_asso_2027,
      rh_globales: d.dossier.rh_globales || {},
      commentaire_charges: d.dossier.commentaire_charges,
      commentaire_recettes: d.dossier.commentaire_recettes,
      no_cr_n1: Boolean(d.dossier.no_cr_n1),
      no_bilan_n1: Boolean(d.dossier.no_bilan_n1),
      declaration: d.dossier.declaration || {},
    },
    services: d.services || [],
    charges: d.charges || [],
    recettes: d.recettes || [],
    bilan: d.bilan || [],
    historique_modifs_nouveaux: state.pendingHistoTraces,
  };
}

export function scheduleAutoSave() {
  if (isReadOnly() || !state.token || !state.data) return;
  state.dirty = true;
  state.saveStatus = 'saving';
  notify('save_status');
  if (saveTimer) clearTimeout(saveTimer);
  saveTimer = setTimeout(() => {
    flushSave().catch(() => {});
  }, 1600);
}

export async function flushSave() {
  if (isReadOnly() || !state.token || !state.data) return;
  if (saveTimer) {
    clearTimeout(saveTimer);
    saveTimer = null;
  }
  state.saveStatus = 'saving';
  notify('save_status');
  try {
    const payload = buildSavePayload();
    const fresh = await saveDossier(state.token, payload);
    state.data = fresh;
    state.pendingHistoTraces = [];
    state.dirty = false;
    state.saveStatus = 'saved';
    notify('save_status');
  } catch (err) {
    state.saveStatus = 'error';
    notify('save_status');
    throw err;
  }
}

export async function submitFinalDossier() {
  if (!state.token || !state.data) throw new Error('Aucun dossier chargé.');
  if (saveTimer) {
    clearTimeout(saveTimer);
    saveTimer = null;
  }
  const payload = buildSavePayload();
  const fresh = await submitDossier(state.token, payload);
  state.data = fresh;
  state.pendingHistoTraces = [];
  state.dirty = false;
  state.saveStatus = 'saved';
  notify('submitted');
  return fresh;
}
