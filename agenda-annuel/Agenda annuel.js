// Variables used by Scriptable.
// These must be at the very top of the file. Do not edit.
// icon-color: deep-blue; icon-glyph: calendar-alt;

// Agenda annuel : toute l'année sur un écran, à partir des agendas
// configurés dans iOS (Google, Microsoft 365, iCloud...).
// Le script n'envoie rien. Il ne modifie un agenda que par la fiche d'iOS,
// quand on touche un évènement ou le bouton +.

const YEARS_BEFORE = 1;
const YEARS_AFTER = 2;
const WIDGET_DAYS = 30;

const fm = FileManager.local();
const settingsPath = fm.joinPath(fm.documentsDirectory(), "agenda-annuel.json");

function loadSettings() {
  try {
    const s = JSON.parse(fm.readString(settingsPath));
    return { hidden: Array.isArray(s.hidden) ? s.hidden : [] };
  } catch (e) {
    return { hidden: [] };
  }
}

function saveSettings(settings) {
  if (JSON.stringify(settings) === JSON.stringify(loadSettings())) return;
  fm.writeString(settingsPath, JSON.stringify(settings));
}

// Ajoute à la table les évènements de la période (sans répétition).
async function fetchEvents(events, from, to, calendars) {
  if (!calendars.length) return;
  for (const ev of await CalendarEvent.between(from, to, calendars)) {
    const item = {
      t: ev.title || "(sans titre)",
      s: ev.startDate.getTime(),
      e: ev.endDate.getTime(),
      a: ev.isAllDay,
      c: ev.calendar.identifier,
    };
    events.set(JSON.stringify(item), item);
  }
}

async function loadData() {
  const calendars = await Calendar.forEvents();
  const year = new Date().getFullYear();
  const first = year - YEARS_BEFORE;
  const last = year + YEARS_AFTER;
  const events = new Map();
  // Une requête par année : iOS limite l'étendue d'une recherche.
  for (let y = first; y <= last; y++) {
    await fetchEvents(events, new Date(y, 0, 1), new Date(y + 1, 0, 1), calendars);
  }
  return {
    year, first, last,
    hidden: loadSettings().hidden,
    calendars: calendars.map(c => ({
      id: c.identifier, name: c.title, color: "#" + c.color.hex.replace("#", ""),
      locked: c.allowsContentModifications === false,
    })),
    events: [...events.values()],
  };
}

const CSS = `
:root { --bg:#fff; --fg:#1d1a17; --dim:#77706a; --line:#e6e2de; --we:#f4eee9; --accent:#d6452b; }
@media (prefers-color-scheme: dark) {
  :root { --bg:#141414; --fg:#f2f0ee; --dim:#9b9590; --line:#2d2b2a; --we:#25211e; --accent:#ff7a5f; }
}
* { box-sizing:border-box; margin:0; -webkit-tap-highlight-color:transparent; }
html, body { height:100%; background:var(--bg); color:var(--fg);
  font-family:-apple-system, system-ui, sans-serif; -webkit-text-size-adjust:none; }
body { display:flex; flex-direction:column; min-height:600px;
  padding:0 max(6px, env(safe-area-inset-right)) max(8px, env(safe-area-inset-bottom)) max(6px, env(safe-area-inset-left)); }
button { font:inherit; color:inherit; background:none; border:0; }
/* Scriptable superpose ses boutons (fermer, partager) en haut à gauche et à
   droite : le titre se place entre eux, les commandes sont en bas. */
header { flex:none; height:110px; padding-bottom:18px; display:flex; align-items:flex-end; justify-content:center; }
@media (orientation:landscape) { header { height:64px; padding-bottom:8px; } }
h1 { font-size:36px; font-weight:900; letter-spacing:-1px; line-height:1; font-variant-numeric:tabular-nums; }
#views { flex:none; display:flex; gap:3px; margin-top:6px; padding:3px; border-radius:12px; background:var(--we); }
#views button { flex:1; height:32px; border-radius:9px; font-size:14px; font-weight:600; color:var(--dim); }
#views button[aria-pressed=true] { background:var(--bg); color:var(--fg); }
footer { flex:none; display:flex; justify-content:space-between; gap:8px; padding-top:6px; }
footer button { min-width:64px; height:44px; font-size:26px; border-radius:12px; background:var(--we); }
footer #filter { flex:1; font-size:16px; font-weight:600; }
footer button:disabled { opacity:.35; }
#year { flex:1; min-height:0; display:grid; grid-template-columns:repeat(12, minmax(0,1fr)); column-gap:3px; }
.month { display:flex; flex-direction:column; min-height:0; }
.month h2 { font-size:9.5px; font-weight:800; text-align:center; padding-bottom:3px;
  border-bottom:2px solid var(--fg); margin-bottom:2px; }
.month h2 { position:relative; cursor:pointer; }
/* Zone de toucher plus grande que le nom du mois. */
.month h2::after { content:""; position:absolute; inset:-16px 0 -2px; }
.days { position:relative; flex:1; min-height:0; display:grid; grid-template-rows:repeat(31, minmax(0,1fr)); }
.day { display:flex; align-items:center; gap:1px; padding:0 0 0 1px; min-height:0; overflow:hidden;
  border-bottom:1px solid var(--line); font-size:11px; font-variant-numeric:tabular-nums; }
.day small { font-size:7px; color:var(--dim); }
.day.we { background:var(--we); font-weight:700; }
.day.more { box-shadow:inset 2px 0 var(--accent); }
.day.today { background:var(--accent); color:#fff; font-weight:800; }
.day.today small { color:#fff; }
.bars { position:absolute; top:0; bottom:0; right:0; width:10px; pointer-events:none; }
.bars.dense { width:15px; }
.bar { position:absolute; border-radius:4px; overflow:hidden; color:#1d1a17; font-weight:800;
  display:flex; flex-direction:column; align-items:center; justify-content:center;
  line-height:1.1; border:.5px solid var(--bg); }
#back { position:fixed; inset:0; background:rgba(0,0,0,.4); display:flex; align-items:flex-end; justify-content:center; }
#back[hidden] { display:none; }
#sheet { background:var(--bg); width:100%; max-width:560px; max-height:75%; overflow:auto;
  border-radius:18px 18px 0 0; padding:18px 18px max(24px, env(safe-area-inset-bottom)); }
#sheet h3 { font-size:19px; margin-bottom:8px; }
#sheet p { color:var(--dim); font-size:15px; line-height:1.4; }
.row { display:flex; align-items:center; gap:12px; min-height:46px; padding:6px 0;
  border-bottom:1px solid var(--line); font-size:16px; overflow-wrap:anywhere; }
.row i { flex:none; width:12px; height:12px; border-radius:4px; }
.row div { flex:1; min-width:0; }
.row small { display:block; color:var(--dim); font-size:13px; }
.row b { flex:none; color:var(--dim); font-size:22px; font-weight:400; }
.row.edit { cursor:pointer; }
.row input { width:22px; height:22px; accent-color:var(--accent); }
@media (min-width:700px) {
  .day { font-size:12px; gap:4px; } .day small { font-size:9px; }
  .month h2 { font-size:12px; } .bars, .bars.dense { width:55%; }
}
/* Vues 3 mois et Mois : titres à l'horizontale. */
#year.wide { column-gap:6px; }
#year.v3 { grid-template-columns:repeat(3, minmax(0,1fr)); }
#year.v1 { grid-template-columns:minmax(0,1fr); overflow-y:auto; -webkit-overflow-scrolling:touch; }
.v3 .month h2 { font-size:15px; text-align:left; padding-left:2px; }
.v1 .month { display:block; }
.v1 .month h2 { display:none; }
.v1 .days { grid-template-rows:none; grid-auto-rows:40px; }
.wide .day { font-size:13px; gap:3px; }
.wide .day span { min-width:19px; text-align:center; }
.wide .day small { font-size:9px; }
.v1 .day { font-size:18px; gap:8px; }
.v1 .day span { min-width:30px; line-height:30px; }
.v1 .day small { font-size:13px; }
.wide .day.today, .wide .day.today small { color:inherit; }
.wide .day.today { background:none; }
.wide .day.today.we { background:var(--we); }
.wide .day.today span { background:var(--accent); color:#fff; border-radius:99px; }
.v3 .bars, .v3 .bars.dense { left:34px; width:auto; }
.v1 .bars, .v1 .bars.dense { left:62px; width:auto; }
.wide .bar { display:block; padding:2px; font-weight:600; font-size:10px; line-height:13px; border-width:1px; }
.v1 .bar { padding:3px 10px; font-size:15px; line-height:18px; border-radius:9px; }
.bar p { overflow:hidden; overflow-wrap:anywhere; -webkit-hyphens:auto; hyphens:auto;
  display:-webkit-box; -webkit-box-orient:vertical; }
.bar p.one { display:block; white-space:nowrap; text-overflow:ellipsis; }
.bar small { display:block; font-size:.8em; font-weight:500; opacity:.75; white-space:nowrap; overflow:hidden; text-overflow:ellipsis; }
`;

// Exécutée dans la page web, pas dans Scriptable : ne dépend que de DATA.
function page(DATA) {
  const MONTHS = ["JAN", "FÉV", "MAR", "AVR", "MAI", "JUIN", "JUIL", "AOÛ", "SEP", "OCT", "NOV", "DÉC"];
  const LETTERS = ["D", "L", "M", "M", "J", "V", "S"];
  const DAY_MS = 86400000;
  const $ = id => document.getElementById(id);
  const el = (tag, cls, text) => {
    const n = document.createElement(tag);
    if (cls) n.className = cls;
    if (text !== undefined) n.textContent = text;
    return n;
  };
  const hidden = new Set(DATA.hidden);
  let cals;
  // Vue affichée, en nombre de mois : 12 (année), 3 (trimestre) ou 1.
  let { view, year, month } = DATA.state || { view: 12, year: DATA.year, month: new Date().getMonth() };

  // Messages vers Scriptable, qui les attend avec nextMessages().
  const queue = [];
  let waiting = null;
  function flush() {
    if (!waiting || !queue.length) return;
    const done = waiting;
    waiting = null;
    done(JSON.stringify(queue.splice(0)));
  }
  const send = message => { queue.push(message); flush(); };
  window.nextMessages = done => { waiting = done; flush(); };

  // Numéro de jour indépendant des changements d'heure.
  const dayNo = (y, m, d) => Date.UTC(y, m, d) / DAY_MS;
  const dayOf = ms => {
    const d = new Date(ms);
    return dayNo(d.getFullYear(), d.getMonth(), d.getDate());
  };
  function prepare() {
    cals = new Map(DATA.calendars.map(c => [c.id, c]));
    for (const ev of DATA.events) {
      ev.from = dayOf(ev.s);
      // Une fin à minuit pile n'occupe pas le jour suivant.
      ev.to = Math.max(ev.from, dayOf(ev.e - 1));
      ev.bar = ev.a || ev.e - ev.s >= DAY_MS;
    }
  }

  // Évènements affichés, sans doublon entre deux agendas.
  function visible() {
    const seen = new Set();
    return DATA.events.filter(ev => {
      if (hidden.has(ev.c)) return false;
      const key = JSON.stringify([ev.t.trim().toLowerCase(), ev.from, ev.to, ev.a || [ev.s, ev.e]]);
      if (seen.has(key)) return false;
      seen.add(key);
      return true;
    });
  }

  function pastel(hex) {
    const n = parseInt(hex.slice(1, 7), 16);
    const mix = v => Math.round(v * 0.5 + 255 * 0.5);
    return "rgb(" + [n >> 16 & 255, n >> 8 & 255, n & 255].map(mix).join(",") + ")";
  }
  const colorOf = ev => (cals.get(ev.c) || { color: "#888888" }).color;

  // Répartit les barres d'un mois en 3 couloirs au plus, les plus longues
  // d'abord. Celles qui n'ont pas de place gardent lane = -1.
  const MAX_LANES = 3;
  const overlap = (a, b) => a.from <= b.to && b.from <= a.to;
  function layout(items) {
    items.sort((a, b) => (b.to - b.from) - (a.to - a.from) || a.from - b.from);
    const lanes = Array.from({ length: MAX_LANES }, () => []);
    for (const it of items) {
      it.lane = lanes.findIndex(l => !l.some(o => overlap(o, it)));
      if (it.lane >= 0) lanes[it.lane].push(it);
    }
    // Largeur commune à chaque groupe de barres qui se chevauchent.
    const placed = items.filter(it => it.lane >= 0).sort((a, b) => a.from - b.from);
    let group = [], end = -1;
    const close = () => {
      const n = Math.max(0, ...group.map(it => it.lane + 1));
      for (const it of group) {
        // S'étend vers la droite tant que la place est libre.
        let to = it.lane + 1;
        while (to < n && !lanes[to].some(o => overlap(o, it))) to++;
        it.left = it.lane / n;
        it.width = (to - it.lane) / n;
      }
    };
    for (const it of placed) {
      if (it.from > end) { close(); group = []; }
      group.push(it);
      end = Math.max(end, it.to);
    }
    close();
    return placed;
  }

  // Titre à l'horizontale, sur autant de lignes que la barre en contient.
  function fillWide(bar, ev, height, width) {
    const line = view === 1 ? 18 : 13;
    const inner = height - (view === 1 ? 8 : 6);
    const sub = ev.to > ev.from && width > 80 && inner >= line * 1.8;
    const lines = Math.max(1, Math.floor((sub ? inner - line * 0.9 : inner) / line));
    const title = el("p", lines > 1 ? "" : "one", ev.t);
    if (lines > 1) title.style.webkitLineClamp = lines;
    bar.append(title);
    if (sub) {
      const d = ms => new Date(ms).toLocaleDateString("fr-FR", { day: "numeric", month: "short" });
      bar.append(el("small", "", d(ev.s) + " → " + d(ev.e - 1)));
    } else if (lines === 1) {
      // Une seule ligne : centrée en hauteur.
      title.style.lineHeight = inner + "px";
    }
  }

  // keep : garde la position de défilement (filtre, rotation).
  function render(keep) {
    const root = $("year");
    const scroll = root.scrollTop;
    const monthName = new Date(year, month, 1).toLocaleDateString("fr-FR", { month: "long" });
    $("title").textContent = view === 1
      ? monthName[0].toUpperCase() + monthName.slice(1) + " " + year : year;
    $("title").style.fontSize = view === 1 ? "26px" : "";
    $("prev").disabled = !target(-1);
    $("next").disabled = !target(1);
    const unit = { 12: ["Année précédente", "Année suivante"], 3: ["Trimestre précédent", "Trimestre suivant"],
      1: ["Mois précédent", "Mois suivant"] }[view];
    $("prev").setAttribute("aria-label", unit[0]);
    $("next").setAttribute("aria-label", unit[1]);
    for (const b of $("views").children) b.setAttribute("aria-pressed", String(+b.dataset.view === view));
    root.className = view === 12 ? "" : "wide v" + view;
    root.textContent = "";
    const bars = visible().filter(ev => ev.bar);
    const today = dayOf(Date.now());
    const rowHeights = [];
    const firstMonth = Math.floor(month / view) * view;
    for (let m = firstMonth; m < firstMonth + view; m++) {
      const col = el("section", "month");
      const head = el("h2", "", MONTHS[m]);
      head.setAttribute("role", "button");
      head.onclick = () => { month = m; view = 1; render(); };
      col.append(head);
      const days = el("div", "days");
      const start = dayNo(year, m, 1);
      const count = new Date(year, m + 1, 0).getDate();
      for (let d = 1; d <= count; d++) {
        const wd = new Date(year, m, d).getDay();
        const cell = el("div", "day" + (wd % 6 ? "" : " we") + (start + d - 1 === today ? " today" : ""));
        cell.append(el("span", "", d), el("small", "", LETTERS[wd]));
        cell.onclick = () => showDay(m, d);
        days.append(cell);
      }
      const items = bars.filter(ev => ev.from < start + count && ev.to >= start).map(ev => ({
        ev, from: Math.max(ev.from, start) - start, to: Math.min(ev.to, start + count - 1) - start,
      }));
      const placed = layout(items);
      // Trait rouge sur les jours dont une barre n'a pas pu être affichée.
      for (const it of items) {
        if (it.lane < 0) for (let d = it.from; d <= it.to; d++) days.children[d].classList.add("more");
      }
      const layer = el("div", "bars" + (placed.some(it => it.lane > 0) ? " dense" : ""));
      days.append(layer);
      col.append(days);
      root.append(col);
      rowHeights.push([layer, placed, view === 1 ? count : 31]);
    }
    // Second passage : les tailles réelles sont connues.
    for (const [layer, items, rows] of rowHeights) {
      const row = layer.clientHeight / rows;
      const full = layer.clientWidth;
      for (const it of items) {
        // Sur téléphone, barre fine calée à droite pour dégager les dates.
        const room = full * it.width;
        const width = view === 12 && innerWidth < 700 ? Math.min(room, 10) : room;
        const n = it.to - it.from + 1;
        const bar = el("div", "bar");
        bar.style.cssText = "top:" + it.from * row + "px;height:" + (n * row - 1) + "px;left:" +
          (it.left * full + room - width) + "px;width:" + width + "px;background:" + pastel(colorOf(it.ev));
        layer.append(bar);
        if (view !== 12) { fillWide(bar, it.ev, n * row - 1, width); continue; }
        const size = Math.max(4, Math.min(10, width * 0.8, row * 0.8));
        bar.style.fontSize = size + "px";
        const max = Math.max(1, Math.floor((n * row - 3) / (size * 1.1)));
        // Sous 4 px de large le texte serait illisible : couleur seule.
        if (width >= 4) {
          for (const ch of Array.from(it.ev.t.trim().toUpperCase()).slice(0, max)) {
            bar.append(el("span", "", ch === " " ? "\u00a0" : ch));
          }
        }
      }
    }
    if (view === 1) {
      const cell = root.querySelector(".today");
      root.scrollTop = keep ? scroll
        : cell ? cell.offsetTop + cell.offsetHeight / 2 - root.clientHeight / 2 : 0;
    }
    send({ state: { hidden: [...hidden], view, year, month } });
  }

  function openSheet(title, nodes) {
    const sheet = $("sheet");
    sheet.textContent = "";
    sheet.append(el("h3", "", title), ...nodes);
    sheet.scrollTop = 0;
    $("back").hidden = false;
  }

  function row(tag, color, title, sub) {
    const r = el(tag, "row");
    const dot = el("i");
    dot.style.background = color;
    const text = el("div", "", title);
    if (sub) text.append(el("small", "", sub));
    r.append(dot, text);
    return r;
  }

  function showDay(m, d) {
    const n = dayNo(year, m, d);
    const short = ms => new Date(ms).toLocaleDateString("fr-FR", { day: "numeric", month: "short" });
    const time = ms => new Date(ms).toLocaleTimeString("fr-FR", { hour: "2-digit", minute: "2-digit" });
    const list = visible().filter(ev => ev.from <= n && ev.to >= n)
      .sort((a, b) => b.bar - a.bar || a.s - b.s);
    openSheet(
      new Date(year, m, d).toLocaleDateString("fr-FR", { weekday: "long", day: "numeric", month: "long", year: "numeric" }),
      list.length ? list.map(ev => {
        const when = ev.from !== ev.to
          ? (ev.a ? short(ev.s) + " → " + short(ev.e - 1)
                  : short(ev.s) + " " + time(ev.s) + " → " + short(ev.e) + " " + time(ev.e))
          : ev.a ? "Toute la journée" : time(ev.s) + " – " + time(ev.e);
        const cal = cals.get(ev.c);
        const locked = !cal || cal.locked;
        const r = row("div", colorOf(ev), ev.t,
          when + (cal ? " · " + cal.name : "") + (locked ? " · lecture seule" : ""));
        if (!locked) {
          r.classList.add("edit");
          r.setAttribute("role", "button");
          r.append(el("b", "", "›"));
          r.onclick = () => edit({ t: ev.t, s: ev.s, e: ev.e, a: ev.a, c: ev.c });
        }
        return r;
      }) : [el("p", "", "Rien de prévu.")]);
  }

  // Demande la fiche d'iOS : event à modifier, ou null pour en créer un.
  let busy = false;
  function edit(event) {
    openSheet("Ouverture de la fiche…", [el("p", "",
      "Si rien ne s'ouvre, touchez la croix ✕ en haut à gauche : la fiche s'ouvrira, puis le calendrier reviendra ici.")]);
    if (busy) return;
    busy = true;
    send({ edit: event });
  }
  // Appelée par Scriptable une fois la fiche fermée.
  window.refresh = data => {
    busy = false;
    DATA.calendars = data.calendars;
    DATA.events = data.events;
    prepare();
    $("back").hidden = true;
    render(true);
  };

  function showFilter() {
    openSheet("Agendas affichés", DATA.calendars.length ? DATA.calendars.map(c => {
      const r = row("label", c.color, c.name);
      const box = el("input");
      box.type = "checkbox";
      box.checked = !hidden.has(c.id);
      box.onchange = () => {
        if (box.checked) hidden.delete(c.id); else hidden.add(c.id);
        render(true);
      };
      r.append(box);
      return r;
    }) : [el("p", "", "Aucun agenda trouvé. Ajoutez vos comptes dans Réglages > Apps > Calendrier > Comptes, puis relancez le script.")]);
  }

  // Position après un pas dans la vue courante, ou null hors des données.
  function target(step) {
    const n = year * 12 + month + step * view;
    const y = Math.floor(n / 12);
    return y < DATA.first || y > DATA.last ? null : [y, n % 12];
  }
  const go = step => {
    const t = target(step);
    if (t) { [year, month] = t; render(); }
  };
  for (const b of $("views").children) {
    b.onclick = () => { view = +b.dataset.view; render(); };
  }
  // Glisser à gauche ou à droite, dans les vues 3 mois et Mois.
  let touch = null;
  $("year").addEventListener("touchstart", e => {
    touch = e.touches.length === 1 ? [e.touches[0].clientX, e.touches[0].clientY] : null;
  }, { passive: true });
  $("year").addEventListener("touchend", e => {
    if (!touch || view === 12) return;
    const dx = e.changedTouches[0].clientX - touch[0];
    const dy = e.changedTouches[0].clientY - touch[1];
    touch = null;
    if (Math.abs(dx) > 60 && Math.abs(dx) > 2 * Math.abs(dy)) go(dx < 0 ? 1 : -1);
  }, { passive: true });
  $("prev").onclick = () => go(-1);
  $("next").onclick = () => go(1);
  $("filter").onclick = showFilter;
  $("add").onclick = () => edit(null);
  $("back").onclick = e => { if (e.target === $("back")) $("back").hidden = true; };
  window.addEventListener("resize", () => render(true));
  prepare();
  render();
  if (!DATA.calendars.length) showFilter();
}

function buildHTML(data) {
  // "<" échappé : un titre d'évènement ne peut pas fermer la balise script.
  const json = JSON.stringify(data).replace(/</g, "\\u003c");
  return `<!DOCTYPE html><html lang="fr"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<style>${CSS}</style></head><body>
<header><h1 id="title"></h1></header>
<main id="year"></main>
<nav id="views"><button data-view="12">Année</button><button data-view="3">3 mois</button><button data-view="1">Mois</button></nav>
<footer><button id="prev" aria-label="Année précédente">‹</button>
<button id="filter">Agendas</button>
<button id="add" aria-label="Nouvel évènement">+</button>
<button id="next" aria-label="Année suivante">›</button></footer>
<div id="back" hidden><div id="sheet"></div></div>
<script>(${page.toString()})(${json});</script></body></html>`;
}

// ---- Widget « prochains évènements » ----

const startOfDay = (ms, plus = 0) => {
  const d = new Date(ms);
  return new Date(d.getFullYear(), d.getMonth(), d.getDate() + plus).getTime();
};
const frDate = (ms, options) => new Date(ms).toLocaleDateString("fr-FR", options);
const frTime = ms => new Date(ms).toLocaleTimeString("fr-FR", { hour: "2-digit", minute: "2-digit" });

// Évènements non terminés des agendas cochés, regroupés par jour.
async function upcomingGroups(now) {
  const hidden = loadSettings().hidden;
  const calendars = (await Calendar.forEvents()).filter(c => !hidden.includes(c.identifier));
  const colors = new Map(calendars.map(c => [c.identifier, c.color.hex]));
  const today = startOfDay(now);
  const found = new Map();
  await fetchEvents(found, new Date(today), new Date(startOfDay(now, WIDGET_DAYS)), calendars);

  const seen = new Set();
  const groups = new Map();
  const list = [...found.values()].filter(ev => ev.e > now)
    .sort((a, b) => startOfDay(a.s) - startOfDay(b.s) || b.a - a.a || a.s - b.s);
  for (const ev of list) {
    // Même évènement dans deux agendas : une seule fois.
    const key = JSON.stringify([ev.t.trim().toLowerCase(), ev.a, startOfDay(ev.s),
      startOfDay(ev.e - 1), ev.a || [ev.s, ev.e]]);
    if (seen.has(key)) continue;
    seen.add(key);

    const day = startOfDay(ev.s);
    const lastDay = Math.max(day, startOfDay(ev.e - 1));
    const end = frDate(lastDay, { day: "numeric", month: "short" });
    const ongoing = day < today;
    let when, short;
    if (ongoing) {
      when = lastDay > today ? "jusqu'au " + end
        : ev.a ? "dernier jour" : "jusqu'à " + frTime(ev.e);
      short = lastDay > today ? "→ " + end : ev.a ? "" : "→ " + frTime(ev.e);
    } else if (ev.a) {
      when = lastDay > day ? "jusqu'au " + end : "Toute la journée";
      short = lastDay > day ? "→ " + end : "";
    } else {
      when = frTime(ev.s) + (lastDay > day ? " → " + end : "");
      short = frTime(ev.s);
    }
    const title = ongoing ? "En cours"
      : day === today ? "Aujourd'hui"
      : day === startOfDay(now, 1) ? "Demain"
      : frDate(day, { weekday: "short", day: "numeric", month: "short" });
    if (!groups.has(title)) groups.set(title, []);
    groups.get(title).push({ title: ev.t, when, short, color: colors.get(ev.c), end: ev.e });
  }
  const running = groups.get("En cours");
  if (running) {
    running.sort((a, b) => a.end - b.end);
    groups.delete("En cours");
    return [["En cours", running], ...groups];
  }
  return [...groups];
}

async function buildWidget(family) {
  const fg = Color.dynamic(new Color("#1d1a17"), new Color("#f2f0ee"));
  const dim = Color.dynamic(new Color("#77706a"), new Color("#9b9590"));
  const widget = new ListWidget();
  widget.backgroundColor = Color.dynamic(new Color("#ffffff"), new Color("#141414"));
  widget.setPadding(12, 14, 12, 14);
  widget.url = URLScheme.forRunningScript();

  const now = Date.now();
  // Souhait seulement : iOS décide du moment réel.
  widget.refreshAfterDate = new Date(Math.min(now + 30 * 60000, startOfDay(now, 1)));

  const message = text => {
    const t = widget.addText(text);
    t.font = Font.systemFont(13);
    t.textColor = dim;
  };
  let groups;
  try {
    groups = await upcomingGroups(now);
  } catch (e) {
    message("Agendas illisibles. Touchez pour ouvrir le script.");
    return widget;
  }
  if (!groups.length) {
    message("Rien de prévu dans les " + WIDGET_DAYS + " prochains jours.");
    return widget;
  }

  const HEADER = 19, ROW = 18;
  const tall = Device.screenSize().height >= 800;
  const large = family === "large" || family === "extraLarge";
  const small = family === "small";
  let rows = large ? 10 : small ? 3 : 4;
  let room = large ? (tall ? 315 : 285) : (tall ? 130 : 120);
  // Les évènements en cours ne doivent pas évincer tous les suivants.
  const maxRunning = groups.length > 1 ? (large ? 3 : small ? 1 : 2) : rows;

  for (const [title, items] of groups) {
    if (rows < 1 || room < HEADER + ROW) break;
    room -= HEADER;
    const head = widget.addText(title.toUpperCase());
    head.font = Font.boldSystemFont(10);
    head.textColor = dim;
    head.lineLimit = 1;
    widget.addSpacer(3);
    for (const it of title === "En cours" ? items.slice(0, maxRunning) : items) {
      if (rows < 1 || room < ROW) break;
      rows--;
      room -= ROW;
      const line = widget.addStack();
      line.centerAlignContent();
      const mark = line.addStack();
      mark.size = new Size(4, 13);
      mark.cornerRadius = 2;
      mark.backgroundColor = new Color("#" + it.color.replace("#", ""));
      line.addSpacer(6);
      const name = line.addText(it.title);
      name.font = Font.mediumSystemFont(13);
      name.textColor = fg;
      name.lineLimit = 1;
      line.addSpacer();
      const text = small ? it.short : it.when;
      if (text) {
        const when = line.addText(text);
        when.font = Font.systemFont(11);
        when.textColor = dim;
        when.lineLimit = 1;
      }
      widget.addSpacer(2);
    }
  }
  widget.addSpacer();
  return widget;
}

// ---- Modification par la fiche d'iOS ----

// Renvoie de quoi ouvrir la fiche, ou null si l'évènement n'existe plus.
async function findEditor(item) {
  if (!item) return () => CalendarEvent.presentCreate();
  const calendars = (await Calendar.forEvents()).filter(c => c.identifier === item.c);
  if (!calendars.length) return null;
  const found = await CalendarEvent.between(new Date(item.s - 1000), new Date(item.e + 1000), calendars);
  const event = found.find(ev => (ev.title || "(sans titre)") === item.t && ev.isAllDay === item.a &&
    ev.startDate.getTime() === item.s && ev.endDate.getTime() === item.e);
  return event ? () => event.presentEdit() : null;
}

// Vrai si la fiche a pu s'ouvrir. iOS peut signaler une annulation par une
// erreur : seule une erreur immédiate veut dire que rien ne s'est affiché.
async function openEditor(editor) {
  const start = Date.now();
  try {
    await editor();
    return true;
  } catch (e) {
    console.log("Fiche : " + e);
    return Date.now() - start > 1000;
  }
}

// Affiche le calendrier jusqu'à sa fermeture. Renvoie la position et,
// si la fiche n'a pas pu s'ouvrir par-dessus, ce qui reste à ouvrir.
async function showCalendar(data) {
  const result = { state: data.state, editor: null };
  const view = new WebView();
  await view.loadHTML(buildHTML(data));
  let open = true;

  const listen = async () => {
    while (open) {
      const messages = JSON.parse(await view.evaluateJavaScript("nextMessages(completion)", true));
      for (const message of messages) {
        if (message.state) {
          result.state = message.state;
          saveSettings({ hidden: message.state.hidden });
          continue;
        }
        const editor = await findEditor(message.edit);
        if (editor) {
          result.editor = editor;
          // En cas d'échec, la page invite à fermer : la fiche s'ouvrira après.
          if (!await openEditor(editor)) return;
          result.editor = null;
        }
        if (!open) return;
        const fresh = JSON.stringify(await loadData());
        await view.evaluateJavaScript("refresh(" + fresh + "); 0");
      }
    }
  };
  listen().catch(e => { if (open) console.error(String(e)); });

  await view.present(true); // rend la main à la fermeture
  open = false;
  return result;
}

async function main() {
  if (config.runsInWidget) {
    Script.setWidget(await buildWidget(config.widgetFamily));
    return;
  }
  try {
    let state = null;
    while (true) {
      const data = await loadData();
      data.state = state;
      const result = await showCalendar(data);
      if (!result.editor) return;
      state = result.state;
      await openEditor(result.editor);
    }
  } catch (e) {
    const alert = new Alert();
    alert.title = "Impossible de lire les agendas";
    alert.message = "Autorisez l'accès complet dans Réglages > Confidentialité et sécurité > Calendriers > Scriptable.\n\n" + e;
    alert.addCancelAction("OK");
    await alert.present();
  }
}

await main();
Script.complete();
