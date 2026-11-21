/* ==========================================================
   Nyx playlist embed

   /embed/playlist/<serverId>   (or /embed/?playlist=<serverId>)

   Data comes from the same orc endpoints the app syncs from:
     GET /api/playlists   the shared playlist (track_slugs + optional extras)
     GET /api/catalog     slug -> audio / cover / lyrics paths
   and media streams from /assets/... (proxied to orc by nginx).

   Optional playlist fields the embed understands (orc keeps unknown keys):
     cover_path  "images/playlists/<id>.jpg"  playlist artwork under NYX_ROOT
     color       "#101840"                    exact background colour
     owner       "piper♡"                     shown under the title
     pending     [{title, artist, position}]  songs still being imported;
                                              shown greyed "in queue" at that
                                              position until they land

   Talks to the embedding page with postMessage:
     {source:"nyx-embed", type:"play"|"pause"|"track", track?}
   ========================================================== */
(function () {
  const POLL_MS = 60_000;
  const params = new URLSearchParams(location.search);
  const playlistId = params.get("playlist") || (location.pathname.match(/\/embed\/playlist\/([^/?#]+)/) || [])[1];
  const plainTheme = params.get("theme") === "0";
  const root = document.getElementById("nyx-embed");

  const ICONS = {
    play: '<svg viewBox="0 0 24 24"><path d="M8 5.5v13a1 1 0 0 0 1.5.86l10.6-6.5a1 1 0 0 0 0-1.72L9.5 4.64A1 1 0 0 0 8 5.5z"/></svg>',
    pause: '<svg viewBox="0 0 24 24"><rect x="6" y="4.5" width="4" height="15" rx="1.2"/><rect x="14" y="4.5" width="4" height="15" rx="1.2"/></svg>',
    prev: '<svg viewBox="0 0 24 24"><path d="M7 5h2v14H7zM19 6.2v11.6a.8.8 0 0 1-1.25.66L10 12.66a.8.8 0 0 1 0-1.32l7.75-5.8A.8.8 0 0 1 19 6.2z"/></svg>',
    next: '<svg viewBox="0 0 24 24"><path d="M15 5h2v14h-2zM5 6.2v11.6a.8.8 0 0 0 1.25.66L14 12.66a.8.8 0 0 0 0-1.32L6.25 5.54A.8.8 0 0 0 5 6.2z"/></svg>',
    shuffle: '<svg viewBox="0 0 24 24"><path d="M17 3l4 4-4 4V8h-2.6l-2.2 2.9-1.25-1.6L13.4 6H17zM3 6h4.6l9.8 12H17v-3l4 4-4 4v-3h-2.6L4.6 8H3zm0 10h3.6l2.2-2.9 1.25 1.6L7.6 18H3z"/></svg>',
    lyrics: '<svg viewBox="0 0 24 24"><path d="M4 5h16v2H4zm0 4h10v2H4zm0 4h16v2H4zm0 4h8v2H4z"/></svg>',
  };

  const fmt = (s) => !isFinite(s) ? "0:00" : `${Math.floor(s / 60)}:${String(Math.floor(s % 60)).padStart(2, "0")}`;
  const esc = (s) => String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
  const asset = (p) => "/assets/" + p.split("/").map(encodeURIComponent).join("/");
  const post = (type, extra) => { try { parent !== window && parent.postMessage({ source: "nyx-embed", type, ...extra }, "*"); } catch {} };

  /* ---------------- colour (mirrors ArtworkColorService) ---------------- */
  function rgbToHsl(r, g, b) {
    r /= 255; g /= 255; b /= 255;
    const mx = Math.max(r, g, b), mn = Math.min(r, g, b), l = (mx + mn) / 2;
    if (mx === mn) return [0, 0, l];
    const d = mx - mn, s = l > 0.5 ? d / (2 - mx - mn) : d / (mx + mn);
    const h = mx === r ? (g - b) / d + (g < b ? 6 : 0) : mx === g ? (b - r) / d + 2 : (r - g) / d + 4;
    return [h * 60, s, l];
  }
  const hsl = (h, s, l, a = 1) => `hsla(${h.toFixed(1)}, ${(s * 100).toFixed(1)}%, ${(l * 100).toFixed(1)}%, ${a})`;
  const clamp = (v, a, b) => Math.min(b, Math.max(a, v));

  function applyColour([h, s, l], tuned) {
    // tuneForBackground: lightness 0.14–0.32, saturation ×1.15 capped at 0.65
    if (!tuned) { l = clamp(l, 0.14, 0.32); s = clamp(s * 1.15, 0, 0.65); }
    root.style.setProperty("--nyx-bg", hsl(h, s, l));
    root.style.setProperty("--nyx-tint", hsl(h, clamp(s * 0.6, 0, 1), clamp(l + 0.17, 0, 0.55)));
    root.style.setProperty("--nyx-dim", hsl(h, s > 0.05 ? 1 : 0, 0.87));
    root.style.setProperty("--nyx-faint", hsl(h, s > 0.05 ? 1 : 0, 0.87, 0.55));
  }

  function parseHex(hex) {
    const m = /^#?([0-9a-f]{6})$/i.exec(hex || "");
    if (!m) return null;
    const n = parseInt(m[1], 16);
    return rgbToHsl((n >> 16) & 255, (n >> 8) & 255, n & 255);
  }

  // palette_generator's dominantColor = the most populous colour bucket.
  function dominantFrom(img) {
    const c = document.createElement("canvas"); c.width = c.height = 64;
    const g = c.getContext("2d", { willReadFrequently: true });
    g.drawImage(img, 0, 0, 64, 64);
    const px = g.getImageData(0, 0, 64, 64).data, buckets = new Map();
    for (let i = 0; i < px.length; i += 4) {
      const key = ((px[i] >> 4) << 8) | ((px[i + 1] >> 4) << 4) | (px[i + 2] >> 4);
      const b = buckets.get(key) || { n: 0, r: 0, g: 0, b: 0 };
      b.n++; b.r += px[i]; b.g += px[i + 1]; b.b += px[i + 2];
      buckets.set(key, b);
    }
    let best = null;
    for (const b of buckets.values()) if (!best || b.n > best.n) best = b;
    return rgbToHsl(best.r / best.n, best.g / best.n, best.b / best.n);
  }

  /* ---------------- LRC ---------------- */
  function parseLrc(text) {
    const out = [];
    for (const line of text.split(/\r?\n/)) {
      const tags = [...line.matchAll(/\[(\d+):(\d+(?:\.\d+)?)\]/g)];
      if (!tags.length) continue;
      const words = line.replace(/\[[^\]]*\]/g, "").trim();
      for (const t of tags) out.push({ t: +t[1] * 60 + +t[2], text: words });
    }
    return out.sort((a, b) => a.t - b.t);
  }

  /* ---------------- markup ---------------- */
  root.innerHTML = `
    <div class="nyx-head">
      <img class="nyx-cover" alt="">
      <div class="nyx-meta">
        <a class="nyx-brand" href="/" target="_blank" rel="noopener"><img src="/icons/Icon-192.png" alt="">Nyx</a>
        <div class="nyx-kind">Playlist</div>
        <div class="nyx-title">…</div>
        <div class="nyx-owner"></div>
        <div class="nyx-status"><span class="nyx-dot"></span><span class="nyx-status-text">Connecting to Nyx…</span></div>
        <div class="nyx-dl"><div></div></div>
      </div>
    </div>
    <div class="nyx-player">
      <div class="nyx-now">
        <div class="nyx-now-text"><div class="nyx-now-title">Press play</div><div class="nyx-now-artist">&nbsp;</div></div>
        <div class="nyx-ctrl">
          <button class="ic nyx-shuffle" aria-label="Shuffle">${ICONS.shuffle}</button>
          <button class="ic nyx-prev" aria-label="Previous">${ICONS.prev}</button>
          <button class="nyx-play" aria-label="Play">${ICONS.play}</button>
          <button class="ic nyx-next" aria-label="Next">${ICONS.next}</button>
          <button class="ic nyx-ly" aria-label="Lyrics" style="display:none">${ICONS.lyrics}</button>
        </div>
      </div>
      <div class="nyx-seek"><span class="nyx-t">0:00</span><div class="nyx-bar"><div></div></div><span class="nyx-d">0:00</span></div>
    </div>
    <div class="nyx-lyrics"><div class="nyx-lyrics-inner"><p class="nyx-ly-prev"></p><p class="nyx-ly-cur">♪</p><p class="nyx-ly-next"></p></div></div>
    <ol class="nyx-list"></ol>
    <div class="nyx-foot"><span class="nyx-count"></span><a href="/" target="_blank" rel="noopener">Open in Nyx ↗</a></div>`;

  const q = (s) => root.querySelector(s);
  const audio = new Audio();
  audio.preload = "metadata";
  let pl = null, tracks = [], cur = -1, shuffle = false, lrc = [], lrcIdx = -1, lyricsOpen = false, coverKey = null;

  /* ---------------- data ---------------- */
  function buildTracks(p, catalog) {
    const bySlug = new Map(catalog.map((t) => [t.slug, t]));
    const ready = p.track_slugs.map((s) => bySlug.get(s)).filter(Boolean).map((t) => ({
      ready: true, slug: t.slug, title: t.title, artist: t.artist,
      audio: t.audio_path, cover: t.thumbnail_path, lyrics: t.lyrics_path,
    }));
    const pending = (p.pending || []).slice().sort((a, b) => (a.position ?? 1e9) - (b.position ?? 1e9));
    const out = [];
    let r = 0;
    for (const pd of pending) {
      while (r < ready.length && out.length < (pd.position ?? Infinity)) out.push(ready[r++]);
      out.push({ ready: false, title: pd.title, artist: pd.artist });
    }
    while (r < ready.length) out.push(ready[r++]);
    return out;
  }

  function renderHeader() {
    const readyN = tracks.filter((t) => t.ready).length, total = tracks.length, pending = total - readyN;
    q(".nyx-title").textContent = pl.name;
    q(".nyx-title").title = pl.name;
    q(".nyx-owner").textContent = (pl.owner ? `${pl.owner} · ` : "") + `${total} songs`;
    q(".nyx-status-text").textContent = pending
      ? `${readyN} of ${total} in Nyx · ${pending} still downloading`
      : `${total} songs on Nyx`;
    q(".nyx-status").classList.toggle("done", !pending);
    q(".nyx-dl").style.display = pending ? "" : "none";
    q(".nyx-dl > div").style.width = (total ? (readyN / total) * 100 : 0) + "%";
    q(".nyx-count").textContent = pending ? `${readyN}/${total} ready` : "";
    document.title = `${pl.name} · Nyx`;

    const coverPath = pl.cover_path || tracks.find((t) => t.ready && t.cover)?.cover;
    if (coverPath && coverPath !== coverKey) {
      coverKey = coverPath;
      const img = q(".nyx-cover");
      img.onload = () => {
        if (plainTheme) return;
        const fixed = parseHex(pl.color);
        if (fixed) return applyColour(fixed, true);
        try { applyColour(dominantFrom(img), false); } catch {}
      };
      img.src = asset(coverPath);
    } else if (!coverPath && !plainTheme && parseHex(pl.color)) {
      applyColour(parseHex(pl.color), true);
    }
  }

  function renderList(prevReady) {
    const ol = q(".nyx-list");
    ol.innerHTML = "";
    tracks.forEach((t, i) => {
      const li = document.createElement("li");
      li.className = "nyx-row" + (t.ready ? "" : " pending") + (i === cur ? " current" : "");
      if (t.ready && prevReady && !prevReady.has(t.slug)) li.classList.add("fresh");
      li.style.setProperty("--n", Math.min(i, 40));
      const right = t.ready
        ? (t.lyrics ? '<span title="Synced lyrics">LRC</span>' : "")
        : '<span class="nyx-chip"><i></i>in queue</span>';
      li.innerHTML = `
        <span class="nyx-num">${i === cur ? '<span class="nyx-eq"><b></b><b></b><b></b></span>' : i + 1}</span>
        ${t.ready && t.cover ? `<img class="nyx-thumb" loading="lazy" src="${asset(t.cover)}" alt="">` : '<span class="nyx-thumb"></span>'}
        <span class="nyx-row-text"><div class="nyx-row-title">${esc(t.title)}</div><div class="nyx-row-artist">${esc(t.artist)}</div></span>
        <span class="nyx-row-right">${right}</span>`;
      if (t.ready) li.addEventListener("click", () => (i === cur ? toggle() : play(i)));
      ol.appendChild(li);
    });
  }

  async function load() {
    try {
      if (!playlistId) throw new Error("no playlist id");
      const [pls, cat] = await Promise.all([
        fetch("/api/playlists", { cache: "no-store" }).then((r) => r.json()),
        fetch("/api/catalog", { cache: "no-store" }).then((r) => r.json()),
      ]);
      const p = (pls.playlists || pls.result || pls).find?.((x) => x.id === playlistId);
      if (!p) throw new Error("not found");
      const prevReady = tracks.length ? new Set(tracks.filter((t) => t.ready).map((t) => t.slug)) : null;
      const curSlug = tracks[cur]?.slug;
      pl = p;
      tracks = buildTracks(p, cat.tracks || []);
      if (curSlug) cur = tracks.findIndex((t) => t.slug === curSlug);
      renderHeader();
      renderList(prevReady);
    } catch (e) {
      if (!pl) {
        q(".nyx-title").textContent = "Playlist unavailable";
        q(".nyx-status-text").textContent = playlistId ? "Couldn't load this playlist from Nyx" : "No playlist given";
        q(".nyx-list").innerHTML = '<li class="nyx-error">Nyx is only reachable from inside the tailnet.</li>';
      }
    }
  }

  /* ---------------- playback ---------------- */
  const playable = () => tracks.map((t, i) => (t.ready ? i : -1)).filter((i) => i >= 0);

  async function play(i) {
    const t = tracks[i];
    if (!t?.ready) return;
    cur = i;
    audio.src = asset(t.audio);
    audio.play().catch(() => {});
    q(".nyx-now-title").textContent = t.title;
    q(".nyx-now-artist").textContent = t.artist;
    renderList();
    q(".nyx-row.current")?.scrollIntoView({ block: "nearest", behavior: "smooth" });
    const coverUrl = t.cover ? new URL(asset(t.cover), location.href).href : null;
    if ("mediaSession" in navigator) {
      navigator.mediaSession.metadata = new MediaMetadata({
        title: t.title, artist: t.artist, album: pl.name, artwork: coverUrl ? [{ src: coverUrl }] : [],
      });
    }
    post("track", { track: { title: t.title, artist: t.artist, cover: coverUrl } });
    lrc = []; lrcIdx = -1; setLyric();
    if (t.lyrics) { try { lrc = parseLrc(await (await fetch(asset(t.lyrics))).text()); } catch {} }
    if (tracks[cur] !== t) return;           // skipped while lyrics loaded
    q(".nyx-ly").style.display = lrc.length ? "" : "none";
    if (!lrc.length) setLyricOpen(false);
  }

  function step(dir) {
    const list = playable();
    if (!list.length) return;
    if (shuffle && dir > 0) return play(list[(Math.random() * list.length) | 0]);
    const pos = list.indexOf(cur);
    play(list[pos === -1 ? 0 : (pos + dir + list.length) % list.length]);
  }
  function toggle() { if (cur === -1) return step(1); audio.paused ? audio.play() : audio.pause(); }

  audio.addEventListener("play", () => { root.classList.add("playing"); q(".nyx-play").innerHTML = ICONS.pause; post("play"); });
  audio.addEventListener("pause", () => { root.classList.remove("playing"); q(".nyx-play").innerHTML = ICONS.play; post("pause"); });
  audio.addEventListener("ended", () => step(1));
  audio.addEventListener("loadedmetadata", () => (q(".nyx-d").textContent = fmt(audio.duration)));
  audio.addEventListener("timeupdate", () => {
    q(".nyx-t").textContent = fmt(audio.currentTime);
    q(".nyx-bar > div").style.width = (audio.currentTime / (audio.duration || 1)) * 100 + "%";
    if (lrc.length) {
      let k = -1;
      for (let j = 0; j < lrc.length && lrc[j].t <= audio.currentTime + 0.15; j++) k = j;
      if (k !== lrcIdx) { lrcIdx = k; setLyric(); }
    }
  });
  audio.addEventListener("error", () => {
    if (cur === -1 || !audio.src) return;
    q(".nyx-now-artist").textContent = "Couldn't load this one, skipping…";
    setTimeout(() => step(1), 1200);
  });

  function setLyric() {
    const line = (i) => (i >= 0 && i < lrc.length ? lrc[i].text || "♪" : "");
    q(".nyx-ly-prev").textContent = line(lrcIdx - 1);
    const c = q(".nyx-ly-cur");
    c.textContent = lrcIdx >= 0 ? line(lrcIdx) : "♪";
    c.classList.remove("swap"); void c.offsetWidth; c.classList.add("swap");
    q(".nyx-ly-next").textContent = line(lrcIdx + 1);
  }
  function setLyricOpen(v) {
    lyricsOpen = v;
    q(".nyx-lyrics").classList.toggle("open", v);
    q(".nyx-ly").classList.toggle("on", v);
  }

  q(".nyx-play").addEventListener("click", toggle);
  q(".nyx-next").addEventListener("click", () => step(1));
  q(".nyx-prev").addEventListener("click", () => (audio.currentTime > 3 ? (audio.currentTime = 0) : step(-1)));
  q(".nyx-shuffle").addEventListener("click", (e) => { shuffle = !shuffle; e.currentTarget.classList.toggle("on", shuffle); });
  q(".nyx-ly").addEventListener("click", () => setLyricOpen(!lyricsOpen));
  q(".nyx-bar").addEventListener("click", (e) => {
    const r = e.currentTarget.getBoundingClientRect();
    if (audio.duration) audio.currentTime = ((e.clientX - r.left) / r.width) * audio.duration;
  });
  if ("mediaSession" in navigator) {
    navigator.mediaSession.setActionHandler("nexttrack", () => step(1));
    navigator.mediaSession.setActionHandler("previoustrack", () => step(-1));
  }

  load();
  setInterval(load, POLL_MS);
})();
