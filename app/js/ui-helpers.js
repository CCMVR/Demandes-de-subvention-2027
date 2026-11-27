import { fmtEuro } from './calcul-compta.js';
import { SERVICE_TYPES, STATUT_LABELS } from './config.js';

export function esc(val) {
  return String(val ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

export function showToast(msg, type = 'info') {
  const cont = document.getElementById('toast-container');
  if (!cont) return;
  const el = document.createElement('div');
  el.className = `toast ${type === 'ok' ? 'toast-ok' : type === 'err' ? 'toast-err' : ''}`;
  el.textContent = msg;
  cont.appendChild(el);
  setTimeout(() => {
    el.remove();
  }, 4200);
}

export function openModal({ title, htmlContent }) {
  const backdrop = document.getElementById('modal-backdrop');
  const titleEl = document.getElementById('modal-title');
  const bodyEl = document.getElementById('modal-body');
  if (!backdrop || !titleEl || !bodyEl) return;
  titleEl.textContent = title;
  bodyEl.innerHTML = htmlContent;
  backdrop.classList.remove('hidden');
}

export function closeModal() {
  const backdrop = document.getElementById('modal-backdrop');
  if (backdrop) backdrop.classList.add('hidden');
}

export function promptHistoCorrectionModal(onConfirm) {
  openModal({
    title: "Corriger l'historique pré-rempli (2024 / 2025)",
    htmlContent: `
      <div class="banner banner-yellow">
        Les colonnes grises <strong>2025</strong> et <strong>2024</strong> reprennent vos déclarations précédentes.
        Si vous constatez une erreur (ex. comptes provisoires corrigés par votre expert-comptable),
        indiquez le motif ci-dessous. Chaque modification sera enregistrée dans le journal d'audit pour le contrôleur de gestion.
      </div>
      <div class="form-group">
        <label for="histo-motif-input">Motif de la correction *</label>
        <textarea id="histo-motif-input" class="xl-textarea" placeholder="Ex : Mise à jour suite au bilan définitif certifié du cabinet comptable..."></textarea>
      </div>
      <div class="flex-between mt-2">
        <button type="button" class="btn btn-outline" id="btn-cancel-histo">Annuler</button>
        <button type="button" class="btn btn-warn" id="btn-confirm-histo">Déverrouiller les colonnes 2024 / 2025</button>
      </div>
    `,
  });
  document.getElementById('btn-cancel-histo').onclick = closeModal;
  document.getElementById('btn-confirm-histo').onclick = () => {
    const motif = document.getElementById('histo-motif-input').value.trim();
    if (motif.length < 4) {
      showToast('Veuillez préciser un motif (minimum 4 caractères).', 'err');
      return;
    }
    closeModal();
    onConfirm(motif);
  };
}

export function renderPrintReceipt(data) {
  const container = document.getElementById('print-receipt-area');
  if (!container || !data) return;
  const a = data.association || {};
  const d = data.dossier || {};
  const srvs = data.services || [];
  const docs = data.documents || [];
  const submittedStr = d.submitted_at
    ? new Date(d.submitted_at).toLocaleString('fr-FR')
    : new Date().toLocaleString('fr-FR');

  const srvRows = srvs.map((s) => {
    const meta = SERVICE_TYPES.find((t) => t.type === s.type_service);
    return `
      <tr>
        <td>${esc(s.libelle)}</td>
        <td>${esc(meta ? meta.titre : s.type_service)}</td>
        <td class="text-right">${fmtEuro(Number(s.subvention_demandee) || 0)}</td>
      </tr>
    `;
  }).join('');

  container.innerHTML = `
    <div class="receipt-header">
      <div style="display:flex;align-items:center;gap:12px;">
        <img src="./assets/logo.png" alt="Logo CCMVR">
        <div>
          <strong style="font-size:15px;color:#3D3566;">Communauté de Communes Marches du Velay Rochebaron</strong><br>
          <span>Récépissé de demande de subvention de fonctionnement — Campagne 2027</span>
        </div>
      </div>
      <div style="text-align:right;">
        <strong>Statut :</strong> ${esc(STATUT_LABELS[d.statut] || d.statut)}<br>
        <strong>Horodatage :</strong> ${esc(submittedStr)}
      </div>
    </div>

    <div class="receipt-section">
      <h3>1. Identification de l'association</h3>
      <table class="receipt-table">
        <tr><th>Nom de l'association</th><td>${esc(a.nom)}</td><th>SIREN</th><td>${esc(a.siren)}</td></tr>
        <tr><th>SIRET siège</th><td>${esc(a.siret_siege || '—')}</td><th>Commune</th><td>${esc(a.commune || '—')}</td></tr>
        <tr><th>Email de contact</th><td>${esc(a.email_contact)}</td><th>Déclarant</th><td>${esc(d.declarant_nom)}</td></tr>
        <tr><th>Parcours</th><td>${d.parcours === 'cerfa' ? 'Dépôt CERFA' : 'Formulaire complet en ligne'}</td><th>Total demandé 2027</th><td><strong>${fmtEuro(Number(d.subvention_demandee_total) || 0)}</strong></td></tr>
      </table>
    </div>

    ${srvs.length > 0 ? `
      <div class="receipt-section">
        <h3>2. Services déclarés pour 2027</h3>
        <table class="receipt-table">
          <thead><tr><th>Service</th><th>Catégorie</th><th class="text-right">Subvention demandée 2027</th></tr></thead>
          <tbody>${srvRows}</tbody>
        </table>
      </div>
    ` : ''}

    <div class="receipt-section">
      <h3>3. Pièces justificatives & Déclaration</h3>
      <table class="receipt-table">
        <tr><th>Documents déposés</th><td>${docs.length > 0 ? docs.map((doc) => esc(`${doc.doc_type.toUpperCase()} : ${doc.file_name}`)).join('<br>') : 'Aucun fichier téléversé'}</td></tr>
        <tr><th>Envoi RIB par mail</th><td>${d.declaration?.rib_par_mail ? 'Oui (envoi par mail déclaré)' : 'Non'}</td></tr>
        <tr><th>Fait le / À</th><td>${esc(d.declaration?.fait_le || '—')} à ${esc(d.declaration?.fait_a || '—')}</td></tr>
      </table>
    </div>
  `;
}
