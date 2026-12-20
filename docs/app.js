(() => {
  const AVATAR_COLORS = [
    { id: "red", bg: "#b91c1c", label: "Rouge" },
    { id: "blue", bg: "#1d4ed8", label: "Bleu" },
    { id: "emerald", bg: "#15803d", label: "Vert" },
    { id: "amber", bg: "#b45309", label: "Or" },
    { id: "purple", bg: "#7e22ce", label: "Violet" },
    { id: "slate", bg: "#334155", label: "Ardoise" }
  ];

  const GENRE_FR = {
    "Action": "Action",
    "Adventure": "Aventure",
    "Action & Adventure": "Action & Aventure",
    "Animation": "Animation",
    "Biography": "Biographie",
    "Comedy": "Comédie",
    "Crime": "Policier",
    "Documentary": "Documentaire",
    "Drama": "Drame",
    "Family": "Familial",
    "Fantasy": "Fantastique",
    "History": "Histoire",
    "Horror": "Horreur",
    "Kids": "Enfants",
    "Music": "Musique",
    "Mystery": "Mystère",
    "News": "Actualités",
    "Reality": "Téléréalité",
    "Reality-TV": "Téléréalité",
    "Romance": "Romance",
    "Sci-Fi": "Science-Fiction",
    "Science Fiction": "Science-Fiction",
    "Sci-Fi & Fantasy": "Science-Fiction & Fantastique",
    "Sport": "Sport",
    "Thriller": "Thriller",
    "War": "Guerre",
    "War & Politics": "Guerre & Politique",
    "Western": "Western"
  };

  const STORAGE = {
    profiles: "notflix_pwa_profiles_v1",
    activeId: "notflix_pwa_active_v1",
    favs: "notflix_pwa_favs_v1",
    settings: "notflix_pwa_settings_v1"
  };

  const tmdbCache = new Map();

  const APP_VERSION = "1.7.0";

  const state = {
    profiles: loadJSON(STORAGE.profiles, []),
    activeId: localStorage.getItem(STORAGE.activeId) || null,
    favs: loadJSON(STORAGE.favs, []),
    settings: Object.assign(
      { playIntro: true, introSound: "custom", autoPlayFirst: true, defaultPlayer: "auto", autoRead: true, mode: "speech", rate: 1.0 },
      loadJSON(STORAGE.settings, {})
    ),
    manageMode: false,
    editingProfileId: null,
    selectedColor: AVATAR_COLORS[0].bg,
    manifest: null,
    currentDetail: null,
    currentSubtitles: [],
    selectedSubUrl: null,
    cues: [],
    lastSpokenIdx: -1,
    voiceStActive: true,
    currentStreamUrl: "",
    activeStreams: [],
    activeStreamIdx: 0,
    activeMediaTitle: ""
  };

  function loadJSON(key, fallback) {
    try {
      const raw = localStorage.getItem(key);
      return raw ? JSON.parse(raw) : fallback;
    } catch { return fallback; }
  }

  function saveState() {
    localStorage.setItem(STORAGE.profiles, JSON.stringify(state.profiles));
    if (state.activeId) localStorage.setItem(STORAGE.activeId, state.activeId);
    localStorage.setItem(STORAGE.favs, JSON.stringify(state.favs));
    localStorage.setItem(STORAGE.settings, JSON.stringify(state.settings));
  }

  function baseUrl(manifestUrl) {
    const t = (manifestUrl || "").trim();
    if (t.endsWith("/manifest.json")) return t.slice(0, -"/manifest.json".length);
    return t.replace(/\/+$/, "");
  }

  function activeProfile() {
    return state.profiles.find(p => p.id === state.activeId) || state.profiles[0] || null;
  }

  function translateGenres(genres) {
    return (genres || []).map(g => GENRE_FR[g] || g);
  }

  function smileySvg() {
    return `<svg class="avatar-face" viewBox="0 0 100 100" aria-hidden="true">
      <circle cx="32" cy="38" r="7" fill="rgba(255,255,255,0.92)"/>
      <circle cx="68" cy="38" r="7" fill="rgba(255,255,255,0.92)"/>
      <path d="M 28 62 Q 50 80 74 58" fill="none" stroke="rgba(255,255,255,0.92)" stroke-width="7" stroke-linecap="round"/>
    </svg>`;
  }

  // ==================== ENRICHISSEMENT TMDB FR ====================
  async function enrichMetaFrench(meta) {
    const prof = activeProfile();
    const key = (prof?.tmdbKey || "").trim();
    if (!key || !meta || !meta.id) return meta;

    const cacheKey = `${meta.type}:${meta.id}`;
    if (tmdbCache.has(cacheKey)) {
      return Object.assign({}, meta, tmdbCache.get(cacheKey));
    }

    try {
      let tmdbId = null;
      let imdbId = meta.id.startsWith("tt") ? meta.id : (meta.imdb_id || null);
      const isMovie = meta.type === "movie";

      if (meta.id.startsWith("tmdb:")) {
        tmdbId = meta.id.split(":")[1];
      } else if (imdbId) {
        const find = await fetchJson(`https://api.themoviedb.org/3/find/${encodeURIComponent(imdbId)}?api_key=${encodeURIComponent(key)}&external_source=imdb_id&language=fr-FR`);
        const hit = isMovie ? (find.movie_results || [])[0] : (find.tv_results || [])[0];
        if (hit) tmdbId = hit.id;
      }

      if (!tmdbId) return meta;

      const endpoint = isMovie ? "movie" : "tv";
      const det = await fetchJson(`https://api.themoviedb.org/3/${endpoint}/${tmdbId}?api_key=${encodeURIComponent(key)}&language=fr-FR&append_to_response=external_ids`);
      const resolvedImdb = imdbId || det.external_ids?.imdb_id || det.imdb_id || null;

      const patch = {
        name: det.title || det.name || meta.name,
        description: det.overview || meta.description,
        genres: (det.genres || []).length ? det.genres.map(g => g.name) : translateGenres(meta.genres),
        poster: det.poster_path ? `https://image.tmdb.org/t/p/w500${det.poster_path}` : meta.poster,
        background: det.backdrop_path ? `https://image.tmdb.org/t/p/w1280${det.backdrop_path}` : meta.background,
        releaseInfo: (det.release_date || det.first_air_date || "").slice(0, 4) || meta.releaseInfo,
        streamLookupId: resolvedImdb || meta.id
      };
      tmdbCache.set(cacheKey, patch);
      return Object.assign({}, meta, patch);
    } catch {
      return Object.assign({}, meta, { genres: translateGenres(meta.genres) });
    }
  }

  // ==================== ÉCRAN PROFILS ====================
  const profileScreen = document.getElementById("profile-screen");
  const appShell = document.getElementById("app-shell");
  const profileGrid = document.getElementById("profile-grid");
  const profileTitle = document.getElementById("profile-screen-title");
  const btnToggleManage = document.getElementById("btn-toggle-manage");
  const btnManageBottom = document.getElementById("btn-manage-bottom");

  function renderProfileScreen() {
    profileTitle.textContent = state.manageMode ? "Gérer les profils" : "Qui est-ce ?";
    btnToggleManage.textContent = state.manageMode ? "Terminé" : "Modifier";
    btnToggleManage.setAttribute("aria-pressed", String(state.manageMode));
    btnManageBottom.textContent = state.manageMode ? "Terminé" : "Gérer les profils";

    profileGrid.innerHTML = "";
    state.profiles.forEach(prof => {
      const btn = document.createElement("button");
      btn.type = "button";
      btn.className = "profile-tile";
      btn.setAttribute("role", "listitem");
      btn.setAttribute("aria-label", state.manageMode ? `Modifier le profil ${prof.name}` : `Ouvrir le profil ${prof.name}`);
      btn.innerHTML = `
        <div class="avatar-box" style="background:${prof.color || "#b91c1c"}">
          ${smileySvg()}
          ${state.manageMode ? '<div class="avatar-edit-overlay" aria-hidden="true">✎</div>' : ""}
        </div>
        <span class="profile-name">${escapeHtml(prof.name)}</span>
      `;
      btn.addEventListener("click", () => {
        if (state.manageMode) {
          openProfileModal(prof);
        } else {
          selectProfile(prof.id);
        }
      });
      profileGrid.appendChild(btn);
    });

    const addBtn = document.createElement("button");
    addBtn.type = "button";
    addBtn.className = "profile-tile";
    addBtn.setAttribute("aria-label", "Ajouter un profil");
    addBtn.innerHTML = `
      <div class="avatar-box avatar-add" aria-hidden="true">+</div>
      <span class="profile-name">Ajouter un profil</span>
    `;
    addBtn.addEventListener("click", () => openProfileModal(null));
    profileGrid.appendChild(addBtn);
  }

  function showProfileScreen(manage = false) {
    state.manageMode = manage;
    appShell.classList.add("hidden");
    profileScreen.classList.remove("hidden");
    renderProfileScreen();
  }

  btnToggleManage.addEventListener("click", () => { state.manageMode = !state.manageMode; renderProfileScreen(); });
  btnManageBottom.addEventListener("click", () => { state.manageMode = !state.manageMode; renderProfileScreen(); });

  // ==================== MODAL PROFIL ====================
  const profileModal = document.getElementById("profile-modal");
  const modalTitle = document.getElementById("modal-title");
  const inputProfName = document.getElementById("input-prof-name");
  const inputProfUrl = document.getElementById("input-prof-url");
  const inputProfTmdb = document.getElementById("input-prof-tmdb");
  const colorPicker = document.getElementById("color-picker");
  const btnDeleteProfile = document.getElementById("btn-delete-profile");

  function renderColorPicker() {
    colorPicker.innerHTML = "";
    AVATAR_COLORS.forEach(c => {
      const b = document.createElement("button");
      b.type = "button";
      b.className = "color-swatch" + (state.selectedColor === c.bg ? " selected" : "");
      b.style.background = c.bg;
      b.setAttribute("aria-label", c.label);
      b.addEventListener("click", () => { state.selectedColor = c.bg; renderColorPicker(); });
      colorPicker.appendChild(b);
    });
  }

  function openProfileModal(prof) {
    state.editingProfileId = prof ? prof.id : null;
    modalTitle.textContent = prof ? "Modifier le profil" : "Ajouter un profil";
    inputProfName.value = prof ? prof.name : "";
    inputProfUrl.value = prof ? prof.manifestUrl : "";
    inputProfTmdb.value = prof ? (prof.tmdbKey || "") : "";
    state.selectedColor = prof ? (prof.color || AVATAR_COLORS[0].bg) : AVATAR_COLORS[state.profiles.length % AVATAR_COLORS.length].bg;
    btnDeleteProfile.classList.toggle("hidden", !prof);
    renderColorPicker();
    profileModal.classList.remove("hidden");
    inputProfName.focus();
  }

  document.getElementById("btn-cancel-profile").addEventListener("click", () => profileModal.classList.add("hidden"));

  document.getElementById("btn-save-profile").addEventListener("click", () => {
    const name = inputProfName.value.trim() || "Profil";
    const url = inputProfUrl.value.trim();
    const tmdbKey = inputProfTmdb.value.trim();
    if (!url) {
      alert("Veuillez coller le lien manifest.json de votre profil AIOStreams.");
      return;
    }
    if (state.editingProfileId) {
      const p = state.profiles.find(x => x.id === state.editingProfileId);
      if (p) { p.name = name; p.manifestUrl = url; p.tmdbKey = tmdbKey; p.color = state.selectedColor; }
    } else {
      const id = "prof_" + Date.now();
      state.profiles.push({ id, name, manifestUrl: url, tmdbKey, color: state.selectedColor });
      state.activeId = id;
    }
    saveState();
    profileModal.classList.add("hidden");
    renderProfileScreen();
  });

  btnDeleteProfile.addEventListener("click", () => {
    if (!state.editingProfileId) return;
    state.profiles = state.profiles.filter(x => x.id !== state.editingProfileId);
    if (state.activeId === state.editingProfileId) {
      state.activeId = state.profiles[0] ? state.profiles[0].id : null;
    }
    saveState();
    profileModal.classList.add("hidden");
    renderProfileScreen();
  });

  // ==================== NAVIGATION & CHARGEMENT ====================
  async function selectProfile(id) {
    state.activeId = id;
    saveState();
    profileScreen.classList.add("hidden");
    appShell.classList.remove("hidden");
    updateActiveAvatarBtn();
    switchTab("home");
    if (state.settings.playIntro) {
      // Déclenché directement sur le clic profil => iOS Safari autorise le son MP3 à 100 % !
      runIntro();
    }
    await loadHome();
  }

  function updateActiveAvatarBtn() {
    const p = activeProfile();
    const btn = document.getElementById("btn-switch-profile");
    if (!p) return;
    btn.style.background = p.color || "#b91c1c";
    btn.innerHTML = smileySvg();
    btn.setAttribute("aria-label", `Profil actif : ${p.name}. Appuyer pour changer de profil`);
    const tmdbInfo = p.tmdbKey ? "TMDB FR activé" : "Ajoutez votre clé TMDB dans Modifier le profil pour traduire 100 % des titres et synopsis";
    document.getElementById("settings-profile-info").textContent = `Profil actif : ${p.name} • ${tmdbInfo}`;
  }

  document.getElementById("btn-switch-profile").addEventListener("click", () => showProfileScreen(false));
  document.getElementById("btn-open-profiles").addEventListener("click", () => showProfileScreen(false));

  function switchTab(tab) {
    document.querySelectorAll(".tab-panel").forEach(el => el.classList.add("hidden"));
    document.getElementById("tab-" + tab).classList.remove("hidden");
    document.querySelectorAll(".nav-btn").forEach(b => b.classList.toggle("active", b.dataset.tab === tab));
    if (tab === "mylist") renderMyList();
  }

  document.querySelectorAll(".nav-btn").forEach(btn => btn.addEventListener("click", () => switchTab(btn.dataset.tab)));

  async function fetchJson(url) {
    const r = await fetch(url);
    if (!r.ok) throw new Error(`HTTP ${r.status}`);
    return r.json();
  }

  async function loadHome() {
    const p = activeProfile();
    if (!p) return showProfileScreen(false);
    const rowsEl = document.getElementById("home-rows");
    const heroEl = document.getElementById("home-hero");
    rowsEl.innerHTML = '<div class="status-text">Chargement des catalogues...</div>';
    heroEl.classList.add("hidden");

    try {
      const base = baseUrl(p.manifestUrl);
      const manifest = await fetchJson(`${base}/manifest.json`);
      state.manifest = manifest;
      const cats = (manifest.catalogs || [])
        .filter(c => (c.type === "movie" || c.type === "series" || c.type === "anime") &&
          !(c.extra || []).some(e => e.isRequired))
        .slice(0, 16);

      rowsEl.innerHTML = "";
      let heroSet = false;
      for (const cat of cats) {
        try {
          const data = await fetchJson(`${base}/catalog/${cat.type}/${encodeURIComponent(cat.id)}.json`);
          const metas = (data.metas || []).slice(0, 20);
          if (!metas.length) continue;

          if (!heroSet && metas[0]) {
            heroSet = true;
            const enrichedHero = await enrichMetaFrench(metas[0]);
            renderHero(enrichedHero);
          }
          rowsEl.appendChild(createRowElement(cat.name || cat.id, metas));
        } catch {}
      }
      if (!rowsEl.children.length) {
        rowsEl.innerHTML = '<div class="status-text">Aucun catalogue chargé. Vérifiez votre lien manifest.json.</div>';
      }
    } catch (err) {
      rowsEl.innerHTML = `<div class="status-text">Erreur de chargement du manifeste (${escapeHtml(err.message)}).</div>`;
    }
  }

  function renderHero(item) {
    const heroEl = document.getElementById("home-hero");
    heroEl.style.backgroundImage = `url('${item.background || item.poster || ""}')`;
    heroEl.innerHTML = `
      <div class="hero-inner">
        <h2 class="hero-title">${escapeHtml(item.name)}</h2>
        ${item.description ? `<p class="hero-desc">${escapeHtml(item.description.slice(0, 160))}...</p>` : ""}
        <div class="modal-actions">
          <button class="btn-primary" type="button" id="hero-play-btn">▶ Lancer</button>
          <button class="btn-secondary" type="button" id="hero-open-btn">Plus d'infos & sources</button>
        </div>
      </div>
    `;
    heroEl.classList.remove("hidden");
    document.getElementById("hero-play-btn").addEventListener("click", () => openDetail(item, true));
    document.getElementById("hero-open-btn").addEventListener("click", () => openDetail(item, false));
  }

  function createRowElement(title, items) {
    const block = document.createElement("div");
    block.className = "row-block";
    block.innerHTML = `<h3 class="row-title">${escapeHtml(title)}</h3><div class="row-scroll"></div>`;
    const scroller = block.querySelector(".row-scroll");
    items.forEach(item => scroller.appendChild(createPosterCard(item)));
    return block;
  }

  function createPosterCard(item) {
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = "poster-card";
    const metaLabel = [item.name, item.releaseInfo, item.imdbRating ? `IMDb ${item.imdbRating}` : ""].filter(Boolean).join(", ");
    btn.setAttribute("aria-label", metaLabel);
    btn.innerHTML = `
      <div class="poster-img-wrap">
        ${item.poster ? `<img src="${escapeHtml(item.poster)}" alt="" loading="lazy" />` : ""}
        ${item.imdbRating ? `<span class="poster-badge">IMDb ${escapeHtml(item.imdbRating)}</span>` : ""}
      </div>
      <span class="poster-title">${escapeHtml(item.name)}</span>
    `;
    btn.addEventListener("click", () => openDetail(item, false));
    return btn;
  }

  // ==================== RECHERCHE ====================
  document.getElementById("search-form").addEventListener("submit", async (e) => {
    e.preventDefault();
    const q = document.getElementById("search-input").value.trim();
    const p = activeProfile();
    if (!q || !p) return;

    const status = document.getElementById("search-status");
    const grid = document.getElementById("search-results");
    status.textContent = "Recherche en cours...";
    grid.innerHTML = "";

    const base = baseUrl(p.manifestUrl);
    const seen = new Set();
    const found = [];

    if (/^tt\d+$/i.test(q)) {
      const imdb = q.toLowerCase();
      for (const type of ["movie", "series"]) {
        try {
          const m = await fetchJson(`${base}/meta/${type}/${imdb}.json`);
          if (m && m.meta && !seen.has(`${m.meta.type}:${m.meta.id}`)) {
            seen.add(`${m.meta.type}:${m.meta.id}`);
            found.push(await enrichMetaFrench(m.meta));
          }
        } catch {}
      }
    }

    const searchable = (state.manifest?.catalogs || []).filter(c => {
      const ex = c.extra || [];
      const hasSearch = ex.some(x => x.name.toLowerCase() === "search");
      const otherReq = ex.some(x => x.isRequired && x.name.toLowerCase() !== "search");
      return hasSearch && !otherReq && (c.type === "movie" || c.type === "series" || c.type === "anime");
    });

    for (const cat of searchable) {
      try {
        const res = await fetchJson(`${base}/catalog/${cat.type}/${encodeURIComponent(cat.id)}/search=${encodeURIComponent(q)}.json`);
        for (const item of (res.metas || [])) {
          const k = `${item.type}:${item.id}`;
          if (!seen.has(k)) { seen.add(k); found.push(item); }
        }
      } catch {}
    }

    status.textContent = found.length ? `${found.length} résultat(s)` : "Aucun résultat trouvé.";
    found.forEach(item => grid.appendChild(createPosterCard(item)));
  });

  // ==================== MA LISTE ====================
  function isFav(item) { return state.favs.some(f => f.id === item.id && f.type === item.type); }
  function toggleFav(item) {
    if (isFav(item)) state.favs = state.favs.filter(f => !(f.id === item.id && f.type === item.type));
    else state.favs.unshift(item);
    saveState();
  }
  function renderMyList() {
    const grid = document.getElementById("mylist-grid");
    const empty = document.getElementById("mylist-empty");
    grid.innerHTML = "";
    empty.classList.toggle("hidden", state.favs.length > 0);
    state.favs.forEach(item => grid.appendChild(createPosterCard(item)));
  }

  // ==================== DÉTAIL, AUTO-PLAY & CHOIX DE FLUX ====================
  const detailOverlay = document.getElementById("detail-overlay");
  const detailContent = document.getElementById("detail-content");
  document.getElementById("btn-close-detail").addEventListener("click", () => detailOverlay.classList.add("hidden"));

  async function openDetail(preview, forceAutoPlay = false) {
    const p = activeProfile();
    if (!p) return;
    const base = baseUrl(p.manifestUrl);
    detailOverlay.classList.remove("hidden");
    detailContent.innerHTML = '<div class="status-text" style="padding:32px">Chargement de la fiche en français...</div>';

    let meta = preview;
    try {
      const m = await fetchJson(`${base}/meta/${preview.type}/${encodeURIComponent(preview.id)}.json`);
      if (m && m.meta) meta = m.meta;
    } catch {}
    meta = await enrichMetaFrench(meta);

    state.currentDetail = meta;
    const videos = meta.videos || [];
    let selectedSeason = videos.length ? Math.min(...videos.map(v => v.season || 1)) : 1;
    let targetId = (meta.type === "series" && videos.length) ? videos[0].id : (meta.streamLookupId || meta.id);

    async function renderDetailBody() {
      const favLabel = isFav(preview) ? "✓ Dans Ma liste" : "+ Ma liste";
      const seasons = [...new Set(videos.map(v => v.season || 1))].sort((a, b) => a - b);
      const genresFr = translateGenres(meta.genres);

      detailContent.innerHTML = `
        <div class="detail-backdrop" style="background-image:url('${meta.background || meta.poster || ""}')"></div>
        <div class="detail-body">
          <h2 style="margin:0;font-size:1.6rem">${escapeHtml(meta.name)}</h2>
          <div class="detail-meta">${[meta.releaseInfo, genresFr.slice(0, 3).join(" • "), meta.imdbRating ? `IMDb ${meta.imdbRating}` : ""].filter(Boolean).join(" • ")}</div>
          <div class="modal-actions">
            <button id="btn-quick-play" class="btn-primary hidden" type="button">▶ Lancer la 1re source</button>
            <button id="btn-detail-fav" class="btn-secondary" type="button">${favLabel}</button>
          </div>
          ${meta.description ? `<p class="detail-desc">${escapeHtml(meta.description)}</p>` : ""}
          <div id="sub-section"></div>
          ${seasons.length ? `<div class="pill-row" id="season-pills"></div><div id="episode-list"></div>` : ""}
          <h3 style="margin:8px 0 0">Choisir une source</h3>
          <div id="streams-list"><div class="status-text">Recherche des flux AIOStreams...</div></div>
        </div>
      `;

      document.getElementById("btn-detail-fav").addEventListener("click", () => {
        toggleFav(preview);
        document.getElementById("btn-detail-fav").textContent = isFav(preview) ? "✓ Dans Ma liste" : "+ Ma liste";
      });

      if (seasons.length) {
        const pills = document.getElementById("season-pills");
        seasons.forEach(s => {
          const b = document.createElement("button");
          b.type = "button";
          b.className = "pill-btn" + (s === selectedSeason ? " active" : "");
          b.textContent = `Saison ${s}`;
          b.addEventListener("click", () => {
            selectedSeason = s;
            renderEpisodes();
            pills.querySelectorAll(".pill-btn").forEach(x => x.classList.remove("active"));
            b.classList.add("active");
          });
          pills.appendChild(b);
        });
        renderEpisodes();
      }

      await loadStreamsAndSubs(targetId, forceAutoPlay);
    }

    function renderEpisodes() {
      const el = document.getElementById("episode-list");
      if (!el) return;
      el.innerHTML = "";
      videos.filter(v => (v.season || 1) === selectedSeason)
        .sort((a, b) => (a.episode || 0) - (b.episode || 0))
        .forEach(ep => {
          const b = document.createElement("button");
          b.type = "button";
          b.className = "episode-card";
          const label = `S${String(ep.season || 1).padStart(2, "0")}E${String(ep.episode || 0).padStart(2, "0")} • ${ep.title || ep.name || "Épisode"}`;
          b.innerHTML = `<strong>${escapeHtml(label)}</strong>${ep.overview ? `<small>${escapeHtml(ep.overview.slice(0, 110))}</small>` : ""}`;
          b.addEventListener("click", () => {
            targetId = ep.id;
            loadStreamsAndSubs(targetId, state.settings.autoPlayFirst);
          });
          el.appendChild(b);
        });
    }

    async function loadStreamsAndSubs(id, shouldAutoPlay = false) {
      const listEl = document.getElementById("streams-list");
      const subEl = document.getElementById("sub-section");
      const quickBtn = document.getElementById("btn-quick-play");
      listEl.innerHTML = '<div class="status-text">Recherche des flux AIOStreams...</div>';

      const [stRes, subRes] = await Promise.allSettled([
        fetchJson(`${base}/stream/${meta.type}/${encodeURIComponent(id)}.json`),
        fetchJson(`${base}/subtitles/${meta.type}/${encodeURIComponent(id)}.json`)
      ]);

      const subs = (subRes.status === "fulfilled" ? (subRes.value.subtitles || []) : [])
        .sort((a, b) => (isFrenchLang(b.lang) ? 1 : 0) - (isFrenchLang(a.lang) ? 1 : 0));
      state.currentSubtitles = subs;
      state.selectedSubUrl = (subs.find(s => isFrenchLang(s.lang)) || subs[0])?.url || null;

      subEl.innerHTML = "";
      if (subs.length) {
        const frCount = subs.filter(s => isFrenchLang(s.lang)).length;
        subEl.innerHTML = `<div class="field-label">Sous-titres vocaux (${frCount} FR trouvés)</div><div class="pill-row" id="sub-pills"></div>`;
        const sp = document.getElementById("sub-pills");
        const off = document.createElement("button");
        off.type = "button"; off.className = "pill-btn" + (!state.selectedSubUrl ? " active" : "");
        off.textContent = "Désactivés";
        off.addEventListener("click", () => { state.selectedSubUrl = null; highlightSubPill(sp, off); });
        sp.appendChild(off);

        subs.slice(0, 6).forEach((s, i) => {
          const b = document.createElement("button");
          b.type = "button";
          b.className = "pill-btn" + (state.selectedSubUrl === s.url ? " active" : "");
          b.textContent = `${isFrenchLang(s.lang) ? "Français" : (s.lang || "ST")} #${i + 1}`;
          b.addEventListener("click", () => { state.selectedSubUrl = s.url; highlightSubPill(sp, b); });
          sp.appendChild(b);
        });
      }

      const rawStreams = (stRes.status === "fulfilled" ? (stRes.value.streams || []) : [])
        .filter(s => s.url && /^https?:\/\//i.test(s.url));

      // En mode Web Safari, on privilégie les formats directement lisibles (.mp4/.m4v/.m3u8) tout en gardant tous les autres flux pour le failover
      const isWebFriendly = (s) => /\.(mp4|m4v|m3u8|webm)(\?|$)/i.test(s.url || "") || /\bmp4\b/i.test(s.description || s.title || "");
      const streams = [...rawStreams].sort((a, b) => (isWebFriendly(b) ? 1 : 0) - (isWebFriendly(a) ? 1 : 0));

      listEl.innerHTML = "";
      if (!streams.length) {
        quickBtn.classList.add("hidden");
        listEl.innerHTML = `<div class="status-text">Aucun flux trouvé pour ${escapeHtml(id)}.</div>`;
        return;
      }

      quickBtn.classList.remove("hidden");
      quickBtn.textContent = `▶ Lancer (${(streams[0].name || "1re source").replace(/\n/g, " ")})`;
      quickBtn.onclick = () => openPlayerWithList(streams, 0, meta.name);

      streams.forEach((st, idx) => {
        const b = document.createElement("button");
        b.type = "button";
        b.className = "stream-card";
        const nm = (st.name || "Flux").replace(/\n/g, " ");
        const desc = (st.description || st.title || "").trim();
        const badge = isWebFriendly(st) ? " • Web OK" : "";
        b.innerHTML = `<strong>${escapeHtml(nm)}${badge}</strong>${desc ? `<small>${escapeHtml(desc)}</small>` : ""}`;
        b.addEventListener("click", () => openPlayerWithList(streams, idx, meta.name));
        listEl.appendChild(b);
      });

      if (shouldAutoPlay && streams[0]) {
        openPlayerWithList(streams, 0, meta.name);
      }
    }

    await renderDetailBody();
  }

  function highlightSubPill(container, activeBtn) {
    container.querySelectorAll(".pill-btn").forEach(x => x.classList.remove("active"));
    activeBtn.classList.add("active");
  }

  function isFrenchLang(lang) {
    const l = (lang || "").toLowerCase();
    return l === "fre" || l === "fra" || l === "fr" || l.startsWith("fr-") || l.includes("french") || l.includes("fran");
  }

  // ==================== LECTEUR + SOUS-TITRES VOCAUX ====================
  const playerOverlay = document.getElementById("player-overlay");
  const videoEl = document.getElementById("video-el");
  const mkvNotice = document.getElementById("mkv-notice");
  const subBanner = document.getElementById("subtitle-banner");
  const voLive = document.getElementById("vo-live");
  const btnToggleVoiceSt = document.getElementById("btn-toggle-voice-st");
  const sourceStatusEl = document.getElementById("player-source-status");
  const sourcesDrawer = document.getElementById("player-sources-drawer");
  const sourcesDrawerList = document.getElementById("player-sources-list");
  let playbackCheckTimer = null;
  let triedCount = 0;

  function externalUrls(streamUrl) {
    const enc = encodeURIComponent(streamUrl);
    return {
      vlc: `vlc-x-callback://x-callback-url/stream?url=${enc}`,
      outplayer: `outplayer://${streamUrl.replace(/^https?:\/\//, "")}`,
      infuse: `infuse://x-callback-url/play?url=${enc}`
    };
  }

  function renderPlayerSourcesDrawer() {
    sourcesDrawerList.innerHTML = "";
    state.activeStreams.forEach((st, idx) => {
      const b = document.createElement("button");
      b.type = "button";
      b.className = "stream-card";
      if (idx === state.activeStreamIdx) b.style.border = "2px solid #e50914";
      const nm = (st.name || `Source ${idx + 1}`).replace(/\n/g, " ");
      const desc = (st.description || st.title || "").trim();
      b.innerHTML = `<strong>${idx + 1}. ${escapeHtml(nm)}</strong>${desc ? `<small>${escapeHtml(desc.slice(0, 120))}</small>` : ""}`;
      b.addEventListener("click", () => {
        sourcesDrawer.classList.add("hidden");
        triedCount = 0;
        playStreamAtIndex(idx);
      });
      sourcesDrawerList.appendChild(b);
    });
  }

  async function openPlayerWithList(streams, startIdx, title) {
    state.activeStreams = streams;
    state.activeStreamIdx = startIdx;
    state.activeMediaTitle = title;
    triedCount = 0;

    const firstUrl = streams[startIdx]?.url || "";
    const links = externalUrls(firstUrl);
    if (state.settings.defaultPlayer === "vlc") { window.location.href = links.vlc; return; }
    if (state.settings.defaultPlayer === "outplayer") { window.location.href = links.outplayer; return; }
    if (state.settings.defaultPlayer === "infuse") { window.location.href = links.infuse; return; }

    state.voiceStActive = state.settings.autoRead;
    state.cues = [];
    state.lastSpokenIdx = -1;

    document.getElementById("player-title").textContent = title;
    updateVoiceButton();
    sourcesDrawer.classList.add("hidden");
    subBanner.classList.add("hidden");
    subBanner.textContent = "";
    playerOverlay.classList.remove("hidden");

    playStreamAtIndex(startIdx);

    if (state.selectedSubUrl) {
      try {
        const res = await fetch(state.selectedSubUrl);
        if (res.ok) state.cues = parseSubtitles(await res.text());
      } catch {}
    }
  }

  function playStreamAtIndex(idx) {
    if (!state.activeStreams.length) return;
    const safeIdx = idx % state.activeStreams.length;
    state.activeStreamIdx = safeIdx;
    const st = state.activeStreams[safeIdx];
    const streamUrl = st.url;
    state.currentStreamUrl = streamUrl;
    triedCount += 1;

    const links = externalUrls(streamUrl);
    document.getElementById("link-vlc").href = links.vlc;
    document.getElementById("link-outplayer").href = links.outplayer;
    document.getElementById("link-infuse").href = links.infuse;
    document.getElementById("center-vlc").href = links.vlc;
    document.getElementById("center-outplayer").href = links.outplayer;
    document.getElementById("center-infuse").href = links.infuse;

    const label = (st.name || "Flux").replace(/\n/g, " ");
    sourceStatusEl.textContent = `Source ${safeIdx + 1}/${state.activeStreams.length} • ${label}`;
    renderPlayerSourcesDrawer();

    mkvNotice.classList.add("hidden");
    clearTimeout(playbackCheckTimer);

    const remuxBase = (state.settings.remuxUrl || "").trim().replace(/\/+$/, "");
    const alreadySafari = /\.(mp4|m4v|m3u8)(\?|$)/i.test(streamUrl);
    const playUrl = (remuxBase && !alreadySafari)
      ? `${remuxBase}/remux.mp4?url=${encodeURIComponent(streamUrl)}`
      : streamUrl;

    videoEl.src = playUrl;
    videoEl.play().catch(() => {});

    // Auto-failover : si ce flux ne démarre pas sous 4-8 s, passer automatiquement au suivant !
    playbackCheckTimer = setTimeout(() => {
      if (videoEl.readyState < 2 || videoEl.error) {
        tryNextSourceOrFallback("délai dépassé");
      }
    }, remuxBase ? 8500 : 4200);
  }

  function tryNextSourceOrFallback(reason) {
    clearTimeout(playbackCheckTimer);
    if (playerOverlay.classList.contains("hidden")) return;
    if (triedCount < Math.min(state.activeStreams.length, 8)) {
      const nextIdx = (state.activeStreamIdx + 1) % state.activeStreams.length;
      sourceStatusEl.textContent = `Source ${state.activeStreamIdx + 1} échouée (${reason}) → passage auto à ${nextIdx + 1}/${state.activeStreams.length}...`;
      playStreamAtIndex(nextIdx);
    } else {
      sourceStatusEl.textContent = `Sources testées (${triedCount}/${state.activeStreams.length}) — format MKV non lu par Safari`;
      mkvNotice.classList.remove("hidden");
    }
  }

  videoEl.addEventListener("playing", () => {
    clearTimeout(playbackCheckTimer);
    mkvNotice.classList.add("hidden");
    const st = state.activeStreams[state.activeStreamIdx];
    const label = (st?.name || "Flux").replace(/\n/g, " ");
    sourceStatusEl.textContent = `Lecture • Source ${state.activeStreamIdx + 1}/${state.activeStreams.length} (${label})`;
  });
  videoEl.addEventListener("error", () => {
    tryNextSourceOrFallback("format non supporté");
  });

  document.getElementById("btn-next-source").addEventListener("click", () => {
    if (!state.activeStreams.length) return;
    triedCount = 0;
    playStreamAtIndex((state.activeStreamIdx + 1) % state.activeStreams.length);
  });
  document.getElementById("center-retry-next").addEventListener("click", () => {
    if (!state.activeStreams.length) return;
    triedCount = 0;
    playStreamAtIndex((state.activeStreamIdx + 1) % state.activeStreams.length);
  });
  document.getElementById("btn-toggle-sources").addEventListener("click", () => {
    renderPlayerSourcesDrawer();
    sourcesDrawer.classList.toggle("hidden");
  });
  document.getElementById("btn-close-drawer").addEventListener("click", () => {
    sourcesDrawer.classList.add("hidden");
  });

  function closePlayer() {
    clearTimeout(playbackCheckTimer);
    videoEl.pause();
    videoEl.removeAttribute("src");
    videoEl.load();
    stopSpeech();
    mkvNotice.classList.add("hidden");
    sourcesDrawer.classList.add("hidden");
    playerOverlay.classList.add("hidden");
  }

  document.getElementById("btn-close-player").addEventListener("click", closePlayer);
  document.getElementById("btn-copy-stream").addEventListener("click", () => navigator.clipboard?.writeText(state.currentStreamUrl));

  btnToggleVoiceSt.addEventListener("click", () => {
    state.voiceStActive = !state.voiceStActive;
    if (!state.voiceStActive) stopSpeech();
    updateVoiceButton();
  });

  function updateVoiceButton() {
    btnToggleVoiceSt.textContent = state.voiceStActive ? "Voix ST : ON" : "Voix ST : OFF";
    btnToggleVoiceSt.setAttribute("aria-pressed", String(state.voiceStActive));
  }

  videoEl.addEventListener("pause", stopSpeech);
  videoEl.addEventListener("timeupdate", () => {
    if (!state.cues.length) return;
    const t = videoEl.currentTime;
    const idx = state.cues.findIndex(c => t >= c.start && t <= c.end);
    if (idx === -1) { subBanner.classList.add("hidden"); return; }
    const cue = state.cues[idx];
    subBanner.textContent = cue.text;
    subBanner.classList.remove("hidden");

    if (state.voiceStActive && !videoEl.paused && state.lastSpokenIdx !== idx) {
      state.lastSpokenIdx = idx;
      speakLine(cue.text);
    }
  });

  function speakLine(text) {
    if (state.settings.mode === "voiceover") {
      voLive.textContent = "";
      setTimeout(() => { voLive.textContent = text; }, 20);
      return;
    }
    if (!("speechSynthesis" in window)) return;
    window.speechSynthesis.cancel();
    const u = new SpeechSynthesisUtterance(text);
    u.lang = "fr-FR";
    u.rate = Number(state.settings.rate) || 1.0;
    const voices = window.speechSynthesis.getVoices().filter(v => (v.lang || "").toLowerCase().startsWith("fr"));
    if (voices.length) u.voice = voices[0];
    window.speechSynthesis.speak(u);
  }

  function stopSpeech() {
    if ("speechSynthesis" in window) window.speechSynthesis.cancel();
  }

  function parseSubtitles(raw) {
    const norm = raw.replace(/\uFEFF/g, "").replace(/\r\n/g, "\n").replace(/\r/g, "\n");
    const blocks = norm.split(/\n\n+/);
    const out = [];
    for (const b of blocks) {
      const lines = b.split("\n").map(l => l.trim()).filter(Boolean);
      const tIdx = lines.findIndex(l => l.includes("-->"));
      if (tIdx === -1) continue;
      const parts = lines[tIdx].split("-->");
      const start = parseTime(parts[0]);
      const end = parseTime(parts[1]);
      if (start == null || end == null) continue;
      const text = lines.slice(tIdx + 1).join(" ")
        .replace(/<[^>]+>/g, "")
        .replace(/\{\\[^}]+\}/g, "")
        .replace(/&amp;/g, "&").replace(/&quot;/g, '"').replace(/&#39;/g, "'").replace(/&nbsp;/g, " ")
        .replace(/\s+/g, " ").trim();
      if (text) out.push({ start, end, text });
    }
    return out.sort((a, b) => a.start - b.start);
  }

  function parseTime(s) {
    const tok = (s || "").trim().split(/\s+/)[0].replace(",", ".");
    const p = tok.split(":").map(Number);
    if (p.some(isNaN)) return null;
    if (p.length === 3) return p[0] * 3600 + p[1] * 60 + p[2];
    if (p.length === 2) return p[0] * 60 + p[1];
    return null;
  }

  // ==================== INTRO CINÉMATIQUE & SON TUDUM ====================
  let introTimer = null;

  function playIntroSound() {
    const mode = state.settings.introSound || "custom";
    if (mode === "mute") return;

    if (mode === "custom" || mode === "krabs") {
      try {
        const audioEl = document.getElementById("intro-audio-el");
        if (audioEl) {
          audioEl.currentTime = 0;
          audioEl.volume = 1.0;
          audioEl.play().catch(() => {});
        }
      } catch {}
      return;
    }

    // Mode "Tu-dum Cinéma" (sub-basse profonde + double impact + accord cinéma)
    try {
      const AudioCtx = window.AudioContext || window.webkitAudioContext;
      if (!AudioCtx) return;
      const ctx = new AudioCtx();
      const now = ctx.currentTime;

      const hit = (start, freqStart, freqEnd, dur, gainPeak, type = "triangle") => {
        const osc = ctx.createOscillator();
        const gain = ctx.createGain();
        osc.type = type;
        osc.frequency.setValueAtTime(freqStart, start);
        osc.frequency.exponentialRampToValueAtTime(freqEnd, start + dur);
        gain.gain.setValueAtTime(0.0001, start);
        gain.gain.exponentialRampToValueAtTime(gainPeak, start + 0.025);
        gain.gain.exponentialRampToValueAtTime(0.0001, start + dur);
        osc.connect(gain);
        gain.connect(ctx.destination);
        osc.start(start);
        osc.stop(start + dur + 0.05);
      };

      // "Tu" percussif grave
      hit(now + 0.06, 125, 55, 0.28, 0.55, "triangle");
      hit(now + 0.06, 62, 42, 0.25, 0.45, "sine");
      // "DUM" profond cinéma + nappe harmonique grave
      hit(now + 0.36, 98, 44, 1.35, 0.75, "sine");
      hit(now + 0.36, 146.8, 138.6, 1.45, 0.22, "triangle");
      hit(now + 0.38, 220, 207.6, 1.5, 0.14, "sine");
    } catch {}
  }

  function runIntro(onDone) {
    clearTimeout(introTimer);
    const currentOverlay = document.getElementById("intro-overlay");
    if (!currentOverlay) return;
    const clone = currentOverlay.cloneNode(true);
    currentOverlay.parentNode.replaceChild(clone, currentOverlay);
    clone.classList.remove("hidden");
    playIntroSound();

    const finish = () => {
      clearTimeout(introTimer);
      clone.classList.add("hidden");
      if (onDone) onDone();
    };
    const skipBtn = clone.querySelector("#btn-skip-intro");
    if (skipBtn) skipBtn.addEventListener("click", finish);
    introTimer = setTimeout(finish, 2650);
  }

  // ==================== VÉRIFICATION & MISE À JOUR INTÉGRÉE ====================
  async function checkForAppUpdate(autoReloadIfNew = false) {
    const statusEl = document.getElementById("update-status");
    statusEl.textContent = `Version actuelle : v${APP_VERSION} — Vérification en cours...`;
    try {
      const remote = await fetchJson(`./version.json?ts=${Date.now()}`);
      if (remote.version && remote.version !== APP_VERSION) {
        statusEl.textContent = `Nouvelle version v${remote.version} disponible ! ${remote.notes || ""}`;
        if (autoReloadIfNew) {
          if ("caches" in window) {
            const keys = await caches.keys();
            await Promise.all(keys.map(k => caches.delete(k)));
          }
          window.location.href = `${window.location.pathname}?v=${encodeURIComponent(remote.version)}&t=${Date.now()}`;
        }
      } else {
        statusEl.textContent = `Vous utilisez déjà la dernière version (v${APP_VERSION}).`;
      }
    } catch {
      statusEl.textContent = `Version actuelle : v${APP_VERSION} (vérification hors-ligne impossible).`;
    }
  }

  // ==================== RÉGLAGES ====================
  const setIntro = document.getElementById("set-intro");
  const setIntroSound = document.getElementById("set-intro-sound");
  const setAutoPlay = document.getElementById("set-autoplay");
  const setPlayer = document.getElementById("set-player");
  const setRemux = document.getElementById("set-remux");
  const setAutoRead = document.getElementById("set-autoread");
  const setMode = document.getElementById("set-mode");
  const setRate = document.getElementById("set-rate");

  setIntro.checked = state.settings.playIntro;
  setIntroSound.value = state.settings.introSound === "krabs" ? "custom" : (state.settings.introSound || "custom");
  setAutoPlay.checked = state.settings.autoPlayFirst;
  setPlayer.value = state.settings.defaultPlayer || "auto";
  if (setRemux) setRemux.value = state.settings.remuxUrl || "";
  setAutoRead.checked = state.settings.autoRead;
  setMode.value = state.settings.mode;
  setRate.value = String(state.settings.rate);

  setIntro.addEventListener("change", () => { state.settings.playIntro = setIntro.checked; saveState(); });
  setIntroSound.addEventListener("change", () => { state.settings.introSound = setIntroSound.value; saveState(); });
  setAutoPlay.addEventListener("change", () => { state.settings.autoPlayFirst = setAutoPlay.checked; saveState(); });
  setPlayer.addEventListener("change", () => { state.settings.defaultPlayer = setPlayer.value; saveState(); });
  if (setRemux) setRemux.addEventListener("change", () => { state.settings.remuxUrl = setRemux.value.trim(); saveState(); });
  setAutoRead.addEventListener("change", () => { state.settings.autoRead = setAutoRead.checked; saveState(); });
  setMode.addEventListener("change", () => { state.settings.mode = setMode.value; saveState(); });
  setRate.addEventListener("change", () => { state.settings.rate = Number(setRate.value); saveState(); });
  document.getElementById("btn-test-voice").addEventListener("click", () => speakLine("Bonjour, la lecture vocale des sous-titres en français est prête."));
  document.getElementById("btn-refresh-catalogs").addEventListener("click", () => { switchTab("home"); loadHome(); });
  document.getElementById("btn-check-update").addEventListener("click", () => checkForAppUpdate(true));
  document.getElementById("btn-replay-intro").addEventListener("click", () => runIntro());

  function escapeHtml(str) {
    return String(str || "").replace(/[&<>"']/g, m => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[m]));
  }

  showProfileScreen(false);
  checkForAppUpdate(false);
})();
