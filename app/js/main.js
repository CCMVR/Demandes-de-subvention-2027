import { renderAdminRoot } from './admin/admin-dashboard.js';
import { STATUT_LABELS } from './config.js';
import {
  clearSession,
  flushSave,
  isReadOnly,
  loadByToken,
  state,
  subscribe,
} from './state.js';
import { authByCode, lookupSirenApiGouv, registerNewAsso } from './supabase-client.js';
import { renderBilanTab } from './tabs/bilan.js';
import { renderCerfaFlow } from './tabs/cerfa-flow.js';
import { renderChargesTab } from './tabs/charges.js';
import { renderDeclarationTab } from './tabs/declaration.js';
import { renderDetailsTab } from './tabs/details.js';
import { renderIdentiteTab } from './tabs/identite.js';
import { renderNoticeTab } from './tabs/notice.js';
import { renderRecettesTab } from './tabs/recettes.js';
import { renderServicesTab } from './tabs/services.js';
import { applyCompletionStyling, closeModal, esc, openModal, showToast, updateFieldCompletionStyle } from './ui-helpers.js';
import { validateDossier } from './validation.js';

const TABS = [
  { id: 'notice', label: '1. Notice', render: renderNoticeTab, isNotice: true },
  { id: 'identite', label: '2. Fiche identité', render: renderIdentiteTab },
  { id: 'services', label: '3. Services', render: renderServicesTab },
  { id: 'details', label: '4. Détails', render: renderDetailsTab },
  { id: 'charges', label: '5. Charges', render: renderChargesTab },
  { id: 'recettes', label: '6. Recettes', render: renderRecettesTab },
  { id: 'bilan', label: '7. Bilan comptable', render: renderBilanTab },
  { id: 'declaration', label: '8. Déclaration & Pièces', render: renderDeclarationTab },
];

const viewLanding = document.getElementById('view-landing');
const viewAsso = document.getElementById('view-association');
const viewAdmin = document.getElementById('view-admin');
const headerAssoStatus = document.getElementById('header-asso-status');

function showView(which) {
  viewLanding.classList.toggle('hidden', which !== 'landing');
  viewAsso.classList.toggle('hidden', which !== 'association');
  viewAdmin.classList.toggle('hidden', which !== 'admin');
  headerAssoStatus.classList.toggle('hidden', which !== 'association');
}

function updateHeaderStatus() {
  if (!state.data) return;
  const a = state.data.association;
  const d = state.data.dossier;
  document.getElementById('hdr-asso-nom').textContent = `${a.nom} (${a.siren})`;
  const badge = document.getElementById('hdr-statut-badge');
  badge.className = `badge badge-${d.statut}`;
  badge.textContent = STATUT_LABELS[d.statut] || d.statut;

  const saveEl = document.getElementById('hdr-save-status');
  saveEl.className = `save-indicator ${state.saveStatus}`;
  if (state.saveStatus === 'saving') saveEl.textContent = 'Enregistrement...';
  else if (state.saveStatus === 'saved') saveEl.textContent = 'Enregistré ✓';
  else if (state.saveStatus === 'error') saveEl.textContent = 'Erreur de sauvegarde';
  else saveEl.textContent = isReadOnly() ? 'Verrouillé (lecture seule)' : 'Prêt';

  const manualBtn = document.getElementById('btn-manual-save');
  if (manualBtn) manualBtn.classList.toggle('hidden', isReadOnly());
}

function renderAssociationWorkspace() {
  if (!state.data) return;
  showView('association');
  updateHeaderStatus();

  const onlineWrap = document.getElementById('asso-online-wrapper');
  const cerfaWrap = document.getElementById('asso-cerfa-wrapper');

  if (state.data.dossier.parcours === 'cerfa') {
    onlineWrap.classList.add('hidden');
    cerfaWrap.classList.remove('hidden');
    renderCerfaFlow(cerfaWrap);
    applyCompletionStyling(viewAsso);
    return;
  }

  onlineWrap.classList.remove('hidden');
  cerfaWrap.classList.add('hidden');

  const checkRes = validateDossier(state);
  const tabsBar = document.getElementById('excel-tabs-bar');
  tabsBar.innerHTML = TABS.map((t) => {
    const hasErr = checkRes.blocking.some((b) => b.tab === t.id);
    const hasWarn = checkRes.warnings.some((w) => w.tab === t.id);
    return `
      <button type="button"
              class="excel-tab-btn ${t.isNotice ? 'tab-notice' : ''} ${state.activeTab === t.id ? 'active' : ''}"
              data-tab="${t.id}">
        <span>${t.label}</span>
        ${hasErr ? '<span class="tab-dot-err" title="Champs obligatoires à compléter"></span>' : (hasWarn ? '<span class="tab-dot-warn" title="Point d’attention"></span>' : '')}
      </button>
    `;
  }).join('');

  tabsBar.querySelectorAll('.excel-tab-btn').forEach((btn) => {
    btn.onclick = () => {
      state.activeTab = btn.dataset.tab;
      renderAssociationWorkspace();
      window.scrollTo({ top: 0, behavior: 'smooth' });
    };
  });

  const panel = document.getElementById('excel-sheet-panel');
  const active = TABS.find((t) => t.id === state.activeTab) || TABS[0];
  active.render(panel);
  applyCompletionStyling(viewAsso);
}

subscribe((_st, reason) => {
  if (reason === 'save_status') {
    updateHeaderStatus();
    return;
  }
  if (reason === 'loaded' || reason === 'tab' || reason === 'submitted') {
    renderAssociationWorkspace();
    window.scrollTo({ top: 0, behavior: 'smooth' });
  }
});

async function openToken(token, pushUrl = true) {
  try {
    await loadByToken(token);
    if (pushUrl) {
      const u = new URL(window.location.href);
      u.searchParams.set('t', token);
      u.hash = '';
      window.history.replaceState({}, '', u.toString());
    }
  } catch (err) {
    showToast(err.message, 'err');
    showView('landing');
  }
}

function goHome() {
  clearSession();
  const u = new URL(window.location.href);
  u.searchParams.delete('t');
  u.hash = '';
  window.history.replaceState({}, '', u.toString());
  showView('landing');
}

function openAdminView() {
  showView('admin');
  window.history.replaceState({}, '', `${window.location.pathname}#admin`);
  renderAdminRoot(viewAdmin, goHome);
}

// ---------------------------------------------------------------------------
// Événements globaux & formulaires d'accueil
// ---------------------------------------------------------------------------
document.getElementById('modal-close-btn').onclick = closeModal;
document.getElementById('modal-backdrop').addEventListener('click', (e) => {
  if (e.target.id === 'modal-backdrop') closeModal();
});

document.getElementById('btn-open-admin').onclick = openAdminView;
document.getElementById('btn-exit-dossier').onclick = goHome;

// Suivi en direct orange clair (vide) -> vert clair (rempli, y compris 0)
viewAsso.addEventListener('input', (e) => updateFieldCompletionStyle(e.target, viewAsso));
viewAsso.addEventListener('change', (e) => updateFieldCompletionStyle(e.target, viewAsso));
const completionObserver = new MutationObserver(() => applyCompletionStyling(viewAsso));
completionObserver.observe(viewAsso, { childList: true, subtree: true });
document.getElementById('btn-manual-save').onclick = async () => {
  try {
    await flushSave();
    showToast('Brouillon enregistré.', 'ok');
  } catch (err) {
    showToast(`Erreur d'enregistrement : ${err.message}`, 'err');
  }
};

// Connexion SIREN + Code
document.getElementById('form-login-code').onsubmit = async (e) => {
  e.preventDefault();
  const siren = document.getElementById('login-siren').value;
  const code = document.getElementById('login-code').value;
  const btn = document.getElementById('btn-login-code');
  try {
    btn.disabled = true;
    const res = await authByCode(siren, code);
    await openToken(res.access_token, true);
    showToast(`Bienvenue ${res.nom}`, 'ok');
  } catch (err) {
    showToast(err.message, 'err');
  } finally {
    btn.disabled = false;
  }
};

// Recherche auto SIREN (api.gouv.fr)
document.getElementById('btn-lookup-siren').onclick = async () => {
  const val = document.getElementById('reg-siren').value;
  const res = await lookupSirenApiGouv(val);
  if (!res) {
    showToast("Aucune association trouvée dans l'annuaire pour ce SIREN/SIRET.", 'err');
    return;
  }
  document.getElementById('reg-nom').value = res.nom;
  document.getElementById('reg-commune').value = res.commune;
  showToast('Données récupérées depuis l’annuaire officiel !', 'ok');
};

// Sélection parcours visuel
document.querySelectorAll('input[name="reg-parcours"]').forEach((rad) => {
  rad.addEventListener('change', () => {
    document.getElementById('box-parcours-enligne').classList.toggle('selected', rad.value === 'en_ligne' && rad.checked);
    document.getElementById('box-parcours-cerfa').classList.toggle('selected', rad.value === 'cerfa' && rad.checked);
  });
});

// Auto-inscription nouvelle association
document.getElementById('form-register-new').onsubmit = async (e) => {
  e.preventDefault();
  const rawId = document.getElementById('reg-siren').value.replace(/\D/g, '');
  const siren = rawId.slice(0, 9);
  const siret = rawId.length === 14 ? rawId : '';
  const nom = document.getElementById('reg-nom').value;
  const commune = document.getElementById('reg-commune').value;
  const email = document.getElementById('reg-email').value;
  const parcours = document.querySelector('input[name="reg-parcours"]:checked')?.value || 'en_ligne';
  const btn = document.getElementById('btn-register-new');

  try {
    btn.disabled = true;
    const res = await registerNewAsso({ siren, siret, nom, email, commune, parcours });
    const directUrl = `${window.location.origin}${window.location.pathname}?t=${res.access_token}`;
    openModal({
      title: 'Dossier 2027 créé avec succès !',
      htmlContent: `
        <div class="banner banner-ok">
          <strong>Notez précieusement vos identifiants d'accès</strong> pour pouvoir reprendre votre dossier plus tard :
        </div>
        <p><strong>SIREN :</strong> <code>${esc(res.siren)}</code></p>
        <p><strong>Code d'accès personnel :</strong> <code style="font-size:16px;padding:2px 8px;background:#FFF2CC;border:1px solid #F4B084;">${esc(res.code_acces)}</code></p>
        <p><strong>Lien direct :</strong><br><input type="text" class="form-control form-control-neutral" value="${esc(directUrl)}" readonly onclick="this.select()"></p>
        <div class="flex-between mt-2">
          <button type="button" class="btn btn-outline" id="btn-copy-new-link">Copier le lien</button>
          <button type="button" class="btn btn-green" id="btn-enter-new-dossier">Accéder à mon dossier →</button>
        </div>
      `,
    });
    document.getElementById('btn-copy-new-link').onclick = async () => {
      await navigator.clipboard.writeText(directUrl);
      showToast('Lien copié !', 'ok');
    };
    document.getElementById('btn-enter-new-dossier').onclick = async () => {
      closeModal();
      await openToken(res.access_token, true);
    };
  } catch (err) {
    showToast(err.message, 'err');
  } finally {
    btn.disabled = false;
  }
};

// Initialisation au chargement
(async function init() {
  const params = new URLSearchParams(window.location.search);
  const token = params.get('t');
  if (token) {
    await openToken(token, false);
  } else if (window.location.hash === '#admin') {
    openAdminView();
  } else {
    showView('landing');
  }
})();
