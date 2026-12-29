/* concepts.html: three concepts drawn from one set of invented songs (concepts.data.js).
   The Mac screens work: search, add, undo, Play Next, Add to Queue. Phone and iPad screens are drawn. */
(() => {
'use strict';
const AL = LIB.albums;
const SONGS = LIB.songs.map((s, i) => ({ id: i, t: s[0], ar: s[1], al: AL[s[2]][0], cv: AL[s[2]][3], fmt: AL[s[2]][4], s: s[3], n: s[4], ali: s[2] }));
const TN = 'Sunday Morning, Slowly', SN = 'Drive to the Coast';
const NOTE = 'For the first coffee. Nothing with drums before ten.';
const esc = s => String(s).replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
const dur = s => Math.floor(s / 60) + ':' + String(s % 60).padStart(2, '0');
const total = ids => { const m = Math.round(ids.reduce((a, i) => a + SONGS[i].s, 0) / 60); return m < 60 ? m + ' min' : Math.floor(m / 60) + ' h ' + (m % 60) + ' min'; };
const count = (n, w = 'song') => n + ' ' + w + (n === 1 ? '' : 's');
const norm = s => s.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
SONGS.forEach(s => { s.k = [norm(s.t), norm(s.ar), norm(s.al)]; });

const svg = (d, o = '') => `<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" ${o}>${d}</svg>`;
const fsvg = d => `<svg viewBox="0 0 16 16" fill="currentColor" aria-hidden="true">${d}</svg>`;
const ic = {
  plus: svg('<path d="M8 3v10M3 8h10"/>'),
  check: svg('<path d="M3.5 8.5l3 3 6-7"/>', 'stroke-width="1.9"'),
  search: svg('<circle cx="7" cy="7" r="4.5"/><path d="M10.5 10.5L14 14"/>'),
  play: fsvg('<path d="M4 2.3v11.4a.6.6 0 0 0 .9.5l9.3-5.7a.6.6 0 0 0 0-1L4.9 1.8a.6.6 0 0 0-.9.5z"/>'),
  pause: fsvg('<rect x="3" y="2" width="3.6" height="12" rx="1"/><rect x="9.4" y="2" width="3.6" height="12" rx="1"/>'),
  next: fsvg('<path d="M1.5 3.4v9.2a.5.5 0 0 0 .8.4l6.2-4.6a.5.5 0 0 0 0-.8L2.3 3a.5.5 0 0 0-.8.4z"/><path d="M8.2 3.4v9.2a.5.5 0 0 0 .8.4l5.5-4.6a.5.5 0 0 0 0-.8L9 3a.5.5 0 0 0-.8.4z"/>'),
  prev: fsvg('<path d="M14.5 3.4v9.2a.5.5 0 0 1-.8.4L7.5 8.4a.5.5 0 0 1 0-.8L13.7 3a.5.5 0 0 1 .8.4z"/><path d="M7.8 3.4v9.2a.5.5 0 0 1-.8.4L1.5 8.4a.5.5 0 0 1 0-.8L7 3a.5.5 0 0 1 .8.4z"/>'),
  more: fsvg('<circle cx="3" cy="8" r="1.4"/><circle cx="8" cy="8" r="1.4"/><circle cx="13" cy="8" r="1.4"/>'),
  bars: '<svg class="bars" viewBox="0 0 11 10" fill="currentColor" aria-label="Playing"><rect x="0" y="4" width="2.4" height="6" rx=".6"/><rect x="4.3" y="0" width="2.4" height="10" rx=".6"/><rect x="8.6" y="2.5" width="2.4" height="7.5" rx=".6"/></svg>',
  note: svg('<path d="M6 12V3.5l7-1.5v8.5"/><circle cx="4.2" cy="12" r="1.8"/><circle cx="11.2" cy="10.5" r="1.8"/>', 'stroke-width="1.2"'),
  grip: svg('<path d="M3 5.5h10M3 8h10M3 10.5h10"/>', 'stroke-width="1.3"'),
  x: svg('<path d="M4 4l8 8M12 4l-8 8"/>'),
  down: svg('<path d="M4 6l4 4 4-4"/>'),
  right: svg('<path d="M6 3.5l4.5 4.5L6 12.5"/>'),
  left: svg('<path d="M10 3.5L5.5 8l4.5 4.5"/>'),
  shuffle: svg('<path d="M1.5 4.5h2.2c3.6 0 4.2 7 7.8 7h2.5M12.2 9.7l1.9 1.8-1.9 1.8M1.5 11.5h2.2c1 0 1.800-.6 2.500-1.500M9 6c.700-.900 1.500-1.500 2.500-1.500h2.500M12.200 2.700l1.900 1.800-1.900 1.800"/>', 'stroke-width="1.4"'),
  sidebar: svg('<rect x="1.5" y="2.5" width="13" height="11" rx="2.5"/><path d="M6 2.500v11"/>', 'stroke-width="1.3"'),
  list: svg('<path d="M2.5 4h11M2.5 8h11M2.5 12h7"/>'),
  lib: svg('<rect x="2" y="2.500" width="2.600" height="11" rx=".8"/><rect x="6.700" y="2.500" width="2.600" height="11" rx=".8"/><path d="M11.300 4.200l2.300-.6 2.200 9.300-2.300.6z" transform="translate(-1.500 0)"/>', 'stroke-width="1.3"'),
  artist: svg('<circle cx="8" cy="5.5" r="2.6"/><path d="M3 13.5c.6-2.600 2.600-4 5-4s4.400 1.400 5 4"/>', 'stroke-width="1.300"'),
  sig: '<svg viewBox="0 0 18 12" fill="currentColor"><rect x="0" y="8" width="3" height="4" rx=".7"/><rect x="5" y="5.500" width="3" height="6.500" rx=".7"/><rect x="10" y="3" width="3" height="9" rx=".7"/><rect x="15" y="0" width="3" height="12" rx=".7"/></svg>',
  wifi: '<svg viewBox="0 0 17 12" fill="none" stroke="currentColor" stroke-width="1.900" stroke-linecap="round"><path d="M1.500 4.300c4-3.600 10-3.600 14 0M4.200 7c2.500-2.200 6.100-2.200 8.600 0"/><circle cx="8.500" cy="10" r="1" fill="currentColor" stroke="none"/></svg>',
  bat: '<svg viewBox="0 0 27 12" fill="none"><rect x=".5" y=".5" width="23" height="11" rx="3.300" stroke="currentColor" opacity=".4"/><rect x="2" y="2" width="20" height="8" rx="2" fill="currentColor"/><path d="M25 4v4c.900-.300 1.500-1.100 1.500-2s-.600-1.700-1.500-2z" fill="currentColor" opacity=".45"/></svg>',
};

const cv = (s, w) => s.cv
  ? `<img class="cv" ${w ? `style="width:${w}px"` : ''} src="covers/${s.cv}" alt="" loading="lazy" draggable="false">`
  : `<span class="cv nocv" ${w ? `style="width:${w}px"` : ''}>${ic.note}</span>`;
const tt = (s, now, sub) => `<span class="tt"><b>${now ? ic.bars : ''}${esc(s.t)}</b><i>${esc(sub || s.ar)}</i></span>`;


/* A match at the start of a word ranks before one inside a word: "rain" finds "Rain" before "Drained". */
function search(q) {
  const tok = norm(q).split(/\s+/).filter(Boolean);
  if (!tok.length) return [];
  const at = (hay, w) => { let i = hay.indexOf(w); if (i < 0) return 9; for (; i >= 0; i = hay.indexOf(w, i + 1)) if (i === 0 || !/[\p{L}\p{N}]/u.test(hay[i - 1])) return i === 0 ? 0 : 1; return 5; };
  const out = [];
  for (const s of SONGS) {
    let score = 0, ok = true;
    for (const w of tok) {
      const a = at(s.k[0], w), b = at(s.k[1], w) + 2, c = at(s.k[2], w) + 3;
      const m = Math.min(a, b, c);
      if (m >= 9) { ok = false; break; }
      score += m;
    }
    if (ok) out.push([score, s]);
  }
  return out.sort((x, y) => x[0] - y[0] || x[1].id - y[1].id).map(x => x[1]);
}

/* What a model might suggest for the open playlist. The reason stands where the album does in a search. */
const song = (t, ar) => SONGS.find(s => s.t === t && s.ar === ar);
const SUGS = [['Kettle', 'Odile Marrow', 'as quiet as Glasshouse Weather, from her next album'], ['La buée', 'Les Parapluies Lents', 'the song after Dimanche, same slow waltz'], ['Janela azul', 'Nilo Ferreira-Quist', 'guitar and voice, like Sem pressa'],
  ['Cow Parsley', 'Aster Quillfeather', 'unaccompanied, no drums'], ['Balance Brought Forward', 'Mirelle Ostrander Quartet', 'the slow end of the Blue Hour session'], ['Serenade for Low Strings, Op. 14: I. Notturno', 'Orchestra of the Eastern Locks', 'strings only, after the Adagio'],
  ['Stearin', 'Pelle Vintergran', 'solo piano'], ['Early Potatoes', 'Cinder Almanac', 'home recording, like the slow one']].map(([t, ar, why]) => ({ s: song(t, ar), why })).filter(x => x.s);
const WHY = Object.fromEntries(SUGS.map(x => [x.s.id, x.why]));

/* ---------- state, and the queue rules the Mac screens follow ---------- */
const QS = new URLSearchParams(location.search);
const pick = (n, seed) => { const out = []; let x = seed; while (out.length < n) { x = (x * 1103515245 + 12345) % 2147483648; const i = x % SONGS.length; if (!out.includes(i) && !/demo|take|humming/.test(SONGS[i].t)) out.push(i); } return out; };
const mk = o => Object.assign({
  pls: { drive: { name: SN, ids: [...LIB.drive] }, sun: { name: TN, note: NOTE, ids: [...LIB.target] }, trains: { name: 'Trains & Stations', ids: pick(23, 5) }, dad: { name: 'Things to Play for Dad', ids: pick(31, 11) } },
  order: ['drive', 'sun', 'trains', 'dad'], doc: 'sun', target: 'sun', q: 'salt', sel: 0, csel: [], lsel: [], anchor: null, adding: true, sb: true,
  queue: [...LIB.queue], srcId: 'drive', place: LIB.place, cur: LIB.drive[LIB.place], loose: false, undo: [], msg: null, fresh: null, menu: null, preview: null, sug: false,
}, o);
const ctx = st => { const pl = st.c === 'A' ? st.target : st.pls[st.doc] ? st.doc : null; return { pl, primary: pl ? 'target' : st.c === 'B' && st.doc === 'queue' ? 'queue' : 'next' }; };
const rest = st => st.pls[st.srcId].ids.slice(st.place + 1).filter(i => !st.queue.includes(i));
const nextUp = st => st.queue.length ? { s: SONGS[st.queue[0]], q: true } : { s: SONGS[rest(st)[0]], q: false };
const arrOf = (st, list) => list === 'queue' ? st.queue : st.pls[list].ids;
const SAVED = ['pls', 'order', 'queue', 'cur', 'loose', 'place', 'srcId', 'target'];

function act(st, kind, a = {}) {
  const snap = JSON.stringify(SAVED.map(k => st[k]));
  const say = (text, undo = true) => { st.msg = { text, undo }; };
  st.fresh = null;
  if (kind === 'undo') {
    const u = st.undo.pop();
    if (!u) return say('Nothing to undo', false);
    JSON.parse(u).forEach((v, i) => { st[SAVED[i]] = v; });
    if (st.doc !== 'search' && st.doc !== 'queue' && !st.pls[st.doc]) st.doc = 'search';
    return say('Undone', false);
  }
  const ids = a.ids || [];
  if (kind === 'target') {
    const arr = st.pls[a.pl].ids, add = ids.filter(i => !arr.includes(i));
    if (!add.length) { st.fresh = { list: a.pl, ids }; return say(ids.length > 1 ? 'Already in, all of them' : `Already in, number ${arr.indexOf(ids[0]) + 1}`, false); }
    arr.push(...add); st.fresh = { list: a.pl, ids: add };
    say(add.length > 1 ? `Added ${add.length} songs${add.length < ids.length ? ', the rest were in' : ''}` : `Added as number ${arr.length}`);
  } else if (kind === 'next' || kind === 'queue') {
    const before = st.queue.filter(i => !ids.includes(i));
    st.queue = kind === 'next' ? [...ids, ...before] : [...before, ...ids];
    st.fresh = { list: 'queue', ids };
    say(kind === 'next' ? (ids.length > 1 ? `${ids.length} songs play next` : 'Plays next') : before.length ? `Added to the queue, after ${count(before.length)}` : 'Added to the queue');
  } else if (kind === 'place' || kind === 'top' || kind === 'bottom') {
    const arr = arrOf(st, a.list), moved = ids.filter(i => arr.includes(i)).length;
    let at = kind === 'top' ? 0 : kind === 'bottom' ? arr.length : a.index;
    at -= arr.slice(0, at).filter(i => ids.includes(i)).length;
    const keep = arr.filter(i => !ids.includes(i));
    keep.splice(at, 0, ...ids);
    if (a.list === 'queue') st.queue = keep; else st.pls[a.list].ids = keep;
    if (a.list === st.srcId) st.place = keep.indexOf(st.cur) >= 0 && !st.loose ? keep.indexOf(st.cur) : st.place;
    st.fresh = { list: a.list, ids };
    say(moved === ids.length ? (ids.length > 1 ? `Moved ${ids.length} songs` : `Moved to number ${at + 1}`) : a.list === 'queue' ? 'Added to the queue here' : `Added as number ${at + 1}`);
  } else if (kind === 'rm') {
    const arr = arrOf(st, a.list).filter(i => !ids.includes(i));
    if (a.list === 'queue') st.queue = arr; else { st.pls[a.list].ids = arr; if (a.list === st.srcId && arr.indexOf(st.cur) >= 0) st.place = arr.indexOf(st.cur); }
    say(ids.length > 1 ? `Removed ${ids.length} songs` : 'Removed');
  } else if (kind === 'clear') { if (!st.queue.length) return; st.queue = []; say('Queue cleared'); }
  else if (kind === 'play') { st.queue = st.queue.filter(i => i !== a.id); st.cur = a.id; st.loose = true; say(`Playing now, then back to ${st.pls[st.srcId].name}`); }
  else if (kind === 'playFrom') { st.srcId = a.pl; st.place = a.index; st.cur = st.pls[a.pl].ids[a.index]; st.loose = false; say(`Playing ${st.pls[a.pl].name} from here. The queue stays`); }
  else if (kind === 'newpl') { const id = 'p' + Date.now().toString(36) + st.order.length; st.pls[id] = { name: '', ids: [], naming: true }; st.order.push(id); if (st.c === 'A') st.target = id; else st.doc = id; st.q = ''; st.sug = false; st.msg = null; }
  else if (kind === 'name') { st.pls[a.pl].name = a.name; delete st.pls[a.pl].naming; say(`“${a.name}” is a playlist now. Type a song`, false); }
  st.undo.push(snap); if (st.undo.length > 40) st.undo.shift();
}

/* ---------- Mac parts ---------- */
const lights = '<span class="lights"><i></i><i></i><i></i></span>';
const kbd = k => `<kbd>${k}</kbd>`;
const transport = st => `<span class="tr"><button title="Previous">${ic.prev}</button><button class="pp" title="${st && st.preview != null ? 'Paused while you listen' : 'Pause'}">${st && st.preview != null ? ic.play : ic.pause}</button><button title="Next">${ic.next}</button></span>`;
const progress = s => `<span class="prog"><span>1:12</span><u></u><span>-${dur(s.s - 72)}</span></span>`;
const recents = ['salt', 'okafor', 'low', '切手', 'symphony'];
const isFresh = (st, list, id) => st.fresh && st.fresh.list === list && st.fresh.ids.includes(id);

function candRow(st, s, i) {
  const { pl, primary } = ctx(st), n = pl ? st.pls[pl].ids.indexOf(s.id) + 1 : 0, qi = st.queue.indexOf(s.id);
  const sel = i === st.sel, multi = st.csel.includes(s.id), now = s.id === st.cur && st.preview == null;
  const pv = st.preview === s.id;
  const acts = pv
    ? `<span class="lsn"><span>Listening</span><u></u><span>0:38</span><button class="tb" data-act="listen" data-id="${s.id}">Stop ${kbd('esc')}</button></span>`
    : `<span class="acts"><button class="tb" data-act="next" data-id="${s.id}">Play Next ${kbd(primary === 'next' ? '↩' : '⌘↩')}</button><button class="tb" data-act="queue" data-id="${s.id}">Add to Queue ${kbd(primary === 'queue' ? '↩' : '⇧↩')}</button></span>${qi >= 0 ? `<span class="mk">${qi === 0 ? 'Next' : 'In queue'}</span>` : ''}`;
  return `<div class="c${sel ? ' sel' : ''}${multi ? ' multi' : ''}${now ? ' now' : ''}${pv ? ' pv' : ''}" data-row="${i}" data-id="${s.id}" draggable="true"><span class="cw">${cv(s, 32)}<button class="pvb" data-act="listen" data-id="${s.id}" title="${pv ? 'Stop listening' : 'Listen without changing what plays (⌥Space)'}">${pv ? ic.pause : ic.play}</button></span>
    <span class="tt two"><b>${now ? ic.bars : ''}${esc(s.t)}</b><i>${esc(s.ar)} · ${esc(st.sug && WHY[s.id] || s.al)}</i></span><span class="mid">${acts}</span><span class="len">${dur(s.s)}</span>${pl ? (n ? `<button class="inn" data-act="show" data-id="${s.id}" title="Already in, number ${n}. Click to see it there">${n}</button>` : `<button class="plus" data-act="add" data-id="${s.id}" title="Add to ${esc(st.pls[pl].name)} (↩)">${ic.plus}</button>`) : ''}</div>`;
}
function listRow(st, list, id, i, o = {}) {
  const s = SONGS[id], now = id === st.cur && (list === st.srcId || o.playing) && !st.loose || o.playing;
  return `<div class="l${st.lsel.includes(id) && !o.fixed ? ' lsel' : ''}${now ? ' now' : ''}${isFresh(st, list, id) ? ' fresh' : ''}${o.small ? ' sm' : ''}" ${o.fixed ? '' : `data-li="${i}" data-list="${list}" draggable="true"`} data-id="${id}"><span class="n">${o.n != null ? o.n : i + 1}</span>${cv(s, o.small ? 36 : 40)}<span class="tt two"><b>${now ? ic.bars : ''}${esc(s.t)}</b><i>${esc(s.ar)}</i></span>${o.small ? '' : `<span class="al cut">${esc(s.al)}</span>`}<span class="len">${o.playing ? '-' + dur(s.s - 72) : dur(s.s)}</span>${o.fixed ? '<span></span>' : `<button class="ib rm" data-act="rm" data-list="${list}" data-id="${id}" title="Remove">${ic.x}</button>`}</div>`;
}
const emptyCands = st => st.c === 'B' && st.pls[st.doc] && !st.q.trim() ? '' : st.q.trim()
  ? `<div class="empty">No song, artist or album matches “${esc(st.q)}”.</div>`
  : `<div class="empty">Searched lately<br>${recents.map(r => `<button data-act="recent" data-q="${r}">${r}</button>`).join('')}</div>`;

function sideHTML(st) {
  const on = d => st.c === 'B' ? st.doc === d : d === 'search';
  const item = (d, label, icon) => `<a class="${on(d) ? 'on' : ''}" data-act="go" data-doc="${d}">${icon}<span>${label}</span></a>`;
  return `<div class="stop">${lights}<button class="ib" data-act="sb" title="Hide sidebar">${ic.sidebar}</button></div>
    ${item('search', 'Search', ic.search)}${st.c === 'B' ? item('queue', 'Up next', ic.list) : ''}<a data-act="nop">${ic.note}<span>Songs</span></a><a data-act="nop">${ic.lib}<span>Albums</span></a><a data-act="nop">${ic.artist}<span>Artists</span></a>
    <h6>Playlists</h6>${st.order.map(id => `<a class="${on(id) && id !== 'search' ? 'on' : ''}" data-act="go" data-doc="${id}" data-droppl="${id}"><span>${esc(st.pls[id].name) || 'New playlist'}</span>${id === st.srcId ? `<i class="pl" title="Playing">${ic.bars}</i>` : ''}</a>`).join('')}
    <a class="quiet" data-act="newpl">${ic.plus}<span>New playlist</span></a>`;
}
const metaOf = ids => ids.length ? `${count(ids.length)} · ${total(ids)}` : 'No songs yet';
function headHTML(st) {
  const strip = st.sb ? '' : `<div class="stop in">${lights}<button class="ib" data-act="sb" title="Show sidebar">${ic.sidebar}</button></div>`;
  if (st.c === 'A') return strip;
  const p = st.pls[st.doc];
  if (st.doc === 'search') return `${strip}<div class="hc"><b class="cond">Search</b></div>`;
  if (st.doc === 'queue') {
    const meta = `${st.queue.length ? count(st.queue.length) + ' queued, then ' : ''}${rest(st).length} from ${esc(st.pls[st.srcId].name)}`;
    return `${strip}<h5 class="cond">Up next</h5><p class="meta"><span>${meta}</span><button class="txt" data-act="nop">Save as Playlist…</button>${st.queue.length ? '<button class="txt" data-act="clear">Clear Queue</button>' : ''}</p>`;
  }
  if (p.naming) return `${strip}<input class="name cond" placeholder="Name this playlist" aria-label="Name this playlist" spellcheck="false" autocomplete="off"><p class="meta"><span>Return keeps the name. Then type songs into the line below.</span></p>`;
  return `${strip}<h5 class="cond">${esc(p.name)}</h5>${p.note ? `<p class="note">${esc(p.note)}</p>` : ''}<p class="meta"><span>${metaOf(p.ids)}</span><button class="txt" data-act="playFrom" data-pl="${st.doc}">Play</button><button class="txt" data-act="nop">Shuffle</button></p>`;
}
function upperHTML(st) {
  if (st.c === 'A' || st.doc === 'search') return '';
  if (st.doc === 'queue') return `<div class="sub"><b>Playing</b></div>${listRow(st, 'x', st.cur, 0, { fixed: true, playing: true, n: '' })}
    <div class="sub"><b>Queue</b><span>${st.queue.length ? metaOf(st.queue) : 'Nothing queued'}</span></div><div data-drop="queue">${st.queue.map((id, i) => listRow(st, 'queue', id, i)).join('')}</div>`;
  const p = st.pls[st.doc];
  return `<div data-drop="${st.doc}">${p.ids.map((id, i) => listRow(st, st.doc, id, i)).join('')}${p.ids.length ? '' : '<div class="none">Empty. Songs you add stand here, in the order you add them.</div>'}</div>`;
}
function candsHTML(st) {
  if (st.q.trim() || st.sug) return st.res.length ? st.res.map((s, i) => candRow(st, s, i)).join('') : emptyCands(st);
  if (st.c === 'B' && st.doc === 'queue') { const r = rest(st), src = st.pls[st.srcId];
    return `<div class="sub"><b>Rest of ${esc(src.name)}</b><span>${metaOf(r)}</span></div>${r.map(id => listRow(st, 'x', id, 0, { fixed: true, n: src.ids.indexOf(id) + 1 })).join('')}`; }
  return emptyCands(st);
}
const footHTML = st => st.c === 'B' && st.doc === 'queue' && st.q.trim() ? `<button class="restrow" data-act="clearq"><b>Rest of ${esc(st.pls[st.srcId].name)}</b><span>${metaOf(rest(st))}</span></button>` : '';
const sugBtn = st => st.c === 'B' && st.pls[st.doc] && st.pls[st.doc].ids.length ? `<button data-act="suggest" title="Suggest songs from your library that fit this playlist">Suggest ${kbd('⌘J')}</button>` : '';
const countHTML = st => st.msg ? `<span role="status">${esc(st.msg.text)}</span>${st.msg.undo ? `<button data-act="undo">Undo ${kbd('⌘Z')}</button>` : ''}` : st.sug ? `<span>${count(st.res.length)} that might fit</span><button data-act="endsug">Done ${kbd('esc')}</button>` : `${st.q.trim() ? `<span>${count(st.res.length)}</span>` : ''}${sugBtn(st)}`;

function npHTML(st) {
  const s = SONGS[st.cur], { pl } = ctx(st), src = st.pls[st.srcId], n = pl ? st.pls[pl].ids.indexOf(s.id) + 1 : 0;
  const from = st.preview != null ? 'Paused at 1:12 while you listen. It goes on there when you stop.' : st.loose ? `then back to ${esc(src.name)}` : `from ${esc(src.name)}`;
  const add = pl && st.pls[pl].name ? (n ? `<button class="tb" data-act="show" data-id="${s.id}">Number ${n} in ${esc(st.pls[pl].name)}</button>` : `<button class="tb" data-act="addcur" data-id="${s.id}">Add to ${esc(st.pls[pl].name)}</button>`) : '<button class="tb" data-act="nop">Add to Playlist…</button>';
  return `<div class="np1">${cv(s, 120)}<div><h4 class="cond">${esc(s.t)}</h4><p>${esc(s.ar)}</p><p>${from}</p></div></div>${progress(s)}<div class="np2">${transport(st)}${add}</div>`;
}
function rqHTML(st, max) {
  const r = rest(st), src = st.pls[st.srcId];
  return `<div class="sh"><b>Queue</b><span>${st.queue.length ? metaOf(st.queue) : ''}</span>${st.queue.length ? '<button class="tb" data-act="clear">Clear</button>' : ''}</div>
    <div data-drop="queue" data-side="1">${st.queue.length ? st.queue.map((id, i) => listRow(st, 'queue', id, i, { small: true, n: '' })).join('') : '<div class="none">Nothing queued. Play Next and Add to Queue put songs here.</div>'}</div>
    <div class="sh"><b class="cut">Rest of ${esc(src.name)}</b><span>${metaOf(r)}</span></div>
    ${r.slice(0, max).map(id => listRow(st, 'x', id, 0, { fixed: true, small: true, n: src.ids.indexOf(id) + 1 })).join('')}${max < r.length ? `<div class="none">and ${r.length - max} more</div>` : ''}`;
}
function theadHTML(st) {
  const p = st.pls[st.target];
  if (!p) return `<div class="th"><div><b class="cond">No playlist is being built</b><span>Pick one in the sidebar and every song gets a plus.</span></div></div>`;
  if (p.naming) return `<div class="th"><input class="name cond" placeholder="Name this playlist" aria-label="Name this playlist" spellcheck="false" autocomplete="off"></div>`;
  return `<div class="th"><div><b class="cond">${esc(p.name)}</b><span>${metaOf(p.ids)}</span></div><button class="txt" data-act="done" title="Stop adding to this playlist">Done</button></div>`;
}
const tlistHTML = st => { const p = st.pls[st.target]; return p ? `<div data-drop="${st.target}" data-side="1">${p.ids.map((id, i) => listRow(st, st.target, id, i, { small: true })).join('')}${p.ids.length ? '' : '<div class="none">Empty. Press the plus on a song.</div>'}</div>` : ''; };
function menuHTML(st) {
  if (!st.menu) return '';
  const m = st.menu, { pl, primary } = ctx(st), pos = `style="left:${m.x}px;top:${m.y}px"`;
  if (m.list) { const n = m.ids.length, w = m.list === 'queue' ? 'Queue' : 'Playlist';
    return `<div class="menu" ${pos}>${m.list !== 'queue' && n === 1 ? `<button data-act="m-from">Play from Here</button><hr>` : ''}<button data-act="m-next">Play Next</button><button data-act="m-queue">Add to Queue</button><hr><button data-act="m-top">Move ${n > 1 ? n + ' Songs ' : ''}to Top</button><button data-act="m-bottom">Move ${n > 1 ? n + ' Songs ' : ''}to Bottom</button><hr><button data-act="m-rm">Remove ${n > 1 ? n + ' Songs ' : ''}from ${w}</button></div>`; }
  return `<div class="menu" ${pos}><button data-act="m-play">Play${kbd('⌥↩')}</button><button data-act="m-next">Play Next${kbd(primary === 'next' ? '↩' : '⌘↩')}</button><button data-act="m-queue">Add to Queue${kbd(primary === 'queue' ? '↩' : '⇧↩')}</button><button data-act="m-listen">Listen${kbd('⌥Space')}</button><hr>
    ${pl ? `<button data-act="m-add">Add to ${esc(st.pls[pl].name)}${kbd('↩')}</button>` : ''}<button data-act="nop">Add to Playlist…</button><hr><button data-act="nop">Go to Album</button><button data-act="nop">Go to Artist</button></div>`;
}
const SLOTS = { side: sideHTML, head: headHTML, list: upperHTML, count: countHTML, cands: candsHTML, foot: footHTML, np: npHTML, rq: st => st.c === 'B' && st.doc === 'queue' ? `<p class="snd0">${esc(SONGS[st.cur].fmt)}, played as it is on the server.</p>` : rqHTML(st, st.c === 'A' ? 3 : 40), thead: theadHTML, tlist: tlistHTML, menu: menuHTML };
const linePh = st => st.c === 'A' || st.doc === 'search' ? 'Find a song' : st.doc === 'queue' ? 'Add a song to the queue' : 'Add a song';

function mountMac(el, c, opts = {}) {
  const st = mk(Object.assign({ c }, opts));
  if (c === 'A') st.doc = 'search';
  el.className = `scr mac m${c}${opts.dark ? ' dk' : ''}`;
  el.tabIndex = -1;
  el.innerHTML = `<aside class="side" data-slot="side"></aside>
    <section class="doc"><header data-slot="head"></header><div class="upper scroll" data-slot="list"></div>
      <label class="line"><i class="li0"></i><input type="text" value="${esc(st.q)}" spellcheck="false" autocomplete="off"><span class="n" data-slot="count"></span></label>
      <div class="lower scroll" data-slot="cands"></div><div data-slot="foot"></div></section>
    <aside class="rc"><div data-slot="np"></div><div class="scroll rq" data-slot="rq"></div>${c === 'A' ? '<div data-slot="thead"></div><div class="scroll tl" data-slot="tlist"></div>' : ''}</aside><div data-slot="menu"></div>`;
  const input = el.querySelector('.line input'), slot = n => el.querySelector(`[data-slot="${n}"]`), doc = el.querySelector('.doc');
  const calm = () => matchMedia('(prefers-reduced-motion: reduce)').matches;
  let timer, drag = null;
  const paint = (keepScroll) => {
    st.res = st.sug ? SUGS.map(x => x.s) : search(st.q);
    st.adding = !!st.q.trim() || st.sug;
    st.sel = Math.max(0, Math.min(st.sel, st.res.length - 1));
    st.csel = st.csel.filter(id => st.res.some(s => s.id === id));
    const page = c === 'A' ? 'search' : st.doc, isList = c === 'B' && page !== 'search';
    el.classList.toggle('nosb', !st.sb);
    doc.className = `doc d-${st.pls[page] ? 'pl' : page}${st.adding && isList ? ' adding' : ''}`;
    el.querySelector('.li0').innerHTML = page === 'search' ? ic.search : ic.plus;
    input.placeholder = linePh(st); input.setAttribute('aria-label', linePh(st));
    const nameWas = el.querySelector('input.name'), nameVal = nameWas && nameWas.value, nameFocus = nameWas && document.activeElement === nameWas;
    for (const n in SLOTS) { const s = slot(n); if (s) s.innerHTML = SLOTS[n](st); }
    const name = el.querySelector('input.name'); if (name && nameWas) { name.value = nameVal; if (nameFocus) name.focus({ preventScroll: true }); }
    const up = slot('list');
    /* Two thirds for the list while something is searched or suggested, all of it otherwise. */
    const room = doc.clientHeight - 18 - doc.querySelector('header').offsetHeight - 52;
    up.style.maxHeight = isList ? Math.min(up.scrollHeight, st.adding ? Math.round(room * 2 / 3) : page === 'queue' ? 300 : room) + 'px' : '0px';
    const f = el.querySelector('.fresh');
    if (f) { const sc = f.closest('.scroll'); if (sc === slot('rq') && st.fresh.list === 'queue' && st.queue[0] === st.fresh.ids[0]) sc.scrollTo({ top: 0, behavior: calm() ? 'auto' : 'smooth' }); else reveal(sc, f); }
    else if (st.adding && isList && !keepScroll) { up.scrollTop = up.scrollHeight; setTimeout(() => { if (!drag) up.scrollTop = up.scrollHeight; }, 260); }
    st.fresh = null;
    clearTimeout(timer);
    if (st.msg) timer = setTimeout(() => { st.msg = null; slot('count').innerHTML = countHTML(st); }, 6000);
  };
  const reveal = (sc, f) => { if (!sc) return; const go = () => { const a = sc.getBoundingClientRect(), b = f.getBoundingClientRect(), z = b.height / f.offsetHeight || 1; if (b.bottom > a.bottom) sc.scrollBy({ top: (b.bottom - a.bottom) / z + 6, behavior: calm() ? 'auto' : 'smooth' }); else if (b.top < a.top + 34) sc.scrollBy({ top: (b.top - a.top) / z - 40, behavior: calm() ? 'auto' : 'smooth' }); }; go(); setTimeout(() => { if (f.isConnected) go(); }, 260); };
  const showSel = () => { const r = el.querySelector('.c.sel'); if (!r) return; const sc = r.closest('.scroll'), a = sc.getBoundingClientRect(), b = r.getBoundingClientRect(), z = b.height / r.offsetHeight || 1; if (b.bottom > a.bottom) sc.scrollTop += (b.bottom - a.bottom) / z + 6; else if (b.top < a.top) sc.scrollTop += (b.top - a.top) / z - 6; };
  const run = (kind, a) => { st.menu = null; act(st, kind, a); paint(true); };
  const chosen = id => st.csel.length > 1 && st.csel.includes(id) ? st.res.filter(s => st.csel.includes(s.id)).map(s => s.id) : [id];
  const doVerb = (verb, ids) => { const { pl, primary } = ctx(st); if (verb === 'add') verb = primary; if (verb === 'target') run('target', { ids, pl }); else if (verb === 'play') run('play', { id: ids[0] }); else run(verb, { ids }); };
  const suggest = () => { if (!sugBtn(st)) return; st.sug = true; st.sel = 0; st.csel = []; st.msg = null; paint(); slot('cands').scrollTop = 0; input.focus({ preventScroll: true }); };
  const listen = id => { st.preview = st.preview === id ? null : id; st.menu = null; st.msg = st.preview != null ? { text: 'Listening. The music is paused at 1:12', undo: false } : { text: 'Back to the music at 1:12', undo: false }; paint(true); };
  const where = e => { const fr = el.getBoundingClientRect(), z = fr.width / el.offsetWidth; return { x: Math.min((e.clientX - fr.left) / z, el.offsetWidth - 250), y: Math.min((e.clientY - fr.top) / z, el.offsetHeight - 260) }; };
  const go = d => { st.menu = null; st.msg = null; st.lsel = []; st.csel = []; st.preview = null; st.sug = false; if (c === 'A') { if (st.pls[d]) st.target = d; } else { st.doc = d; st.q = input.value = ''; st.sel = 0; } paint(); slot('list').scrollTop = 0; if (c === 'A' || d === 'search') input.focus({ preventScroll: true }); };

  input.addEventListener('input', () => { st.q = input.value; st.sel = 0; st.csel = []; st.menu = null; st.msg = null; st.preview = null; st.sug = false; paint(); slot('cands').scrollTop = 0; });
  el.addEventListener('keydown', e => {
    const mod = e.metaKey || e.ctrlKey, k = e.key;
    if (e.target.matches('input.name')) { if (k === 'Enter' && e.target.value.trim()) { e.preventDefault(); const pl = c === 'A' ? st.target : st.doc; run('name', { pl, name: e.target.value.trim() }); paint(); input.focus({ preventScroll: true }); } return; }
    if (mod && k.toLowerCase() === 'z') { e.preventDefault(); run('undo'); return; }
    if (mod && k.toLowerCase() === 'f') { e.preventDefault(); if (c === 'B' && st.doc !== 'search') go('search'); input.focus({ preventScroll: true }); input.select(); return; }
    if (k === 'Escape') { if (st.preview != null) listen(st.preview); else if (st.menu) { st.menu = null; paint(true); } else if (st.sug) { st.sug = false; st.msg = null; paint(true); } else if (st.q) { st.q = input.value = ''; st.msg = null; paint(true); } else input.blur(); return; }
    if (mod && k.toLowerCase() === 'j') { e.preventDefault(); suggest(); return; }
    if (k === 'ArrowDown' || k === 'ArrowUp') { if (!st.res.length) return; e.preventDefault(); const from = st.res[st.sel].id; st.sel = Math.max(0, Math.min(st.res.length - 1, st.sel + (k === 'ArrowDown' ? 1 : -1))); const to = st.res[st.sel].id;
      if (e.shiftKey) { if (!st.csel.length) st.csel = [from]; if (!st.csel.includes(to)) st.csel.push(to); } else st.csel = []; st.menu = null; if (st.preview != null) st.preview = to; paint(true); showSel(); return; }
    if (k === ' ' && e.altKey) { const s = st.res[st.sel]; if (s) { e.preventDefault(); listen(s.id); } return; }
    if (k === 'Enter') {
      const s = st.res[st.sel]; if (!s || !st.q.trim() && !st.sug) return; e.preventDefault();
      const ids = chosen(s.id);
      doVerb(mod ? 'next' : e.shiftKey ? 'queue' : e.altKey ? 'play' : 'add', ids);
      if (!e.altKey && ids.length === 1 && st.sel < st.res.length - 1) { st.sel++; paint(true); showSel(); }
      st.csel = []; input.select();
    }
  });
  el.addEventListener('click', e => {
    if (e.target.matches('input.name')) return;
    const b = e.target.closest('[data-act]'), id = b ? +b.dataset.id : null;
    if (!b) {
      const r = e.target.closest('[data-row]'), l = e.target.closest('[data-li]');
      const had = st.menu; st.menu = null;
      if (r) { const rid = +r.dataset.id; if (e.metaKey || e.ctrlKey) { st.csel = st.csel.includes(rid) ? st.csel.filter(i => i !== rid) : [...(st.csel.length ? st.csel : [st.res[st.sel].id]), rid]; }
        else if (e.shiftKey) { const a = Math.min(st.sel, +r.dataset.row), z = Math.max(st.sel, +r.dataset.row); st.csel = st.res.slice(a, z + 1).map(s => s.id); } else st.csel = [];
        st.sel = +r.dataset.row; st.lsel = []; paint(true); input.focus({ preventScroll: true }); }
      else if (l) { const lid = +l.dataset.id, arr = arrOf(st, l.dataset.list);
        if (st.lselList !== l.dataset.list) st.lsel = [];
        if (e.metaKey || e.ctrlKey) st.lsel = st.lsel.includes(lid) ? st.lsel.filter(i => i !== lid) : [...st.lsel, lid];
        else if (e.shiftKey && st.anchor != null && arr.includes(st.anchor)) { const a = arr.indexOf(st.anchor), z = arr.indexOf(lid); st.lsel = arr.slice(Math.min(a, z), Math.max(a, z) + 1); }
        else st.lsel = [lid];
        if (!e.shiftKey) st.anchor = lid; st.lselList = l.dataset.list; st.csel = []; paint(true); }
      else if (had || st.lsel.length) { st.lsel = []; paint(true); }
      return;
    }
    const a = b.dataset.act;
    if (a === 'nop') { st.menu = null; paint(true); return; }
    if (a === 'sb') { st.sb = !st.sb; paint(true); return; }
    if (a === 'go') return go(b.dataset.doc);
    if (a === 'newpl') { run('newpl'); paint(); const n = el.querySelector('input.name'); if (n) n.focus({ preventScroll: true }); return; }
    if (a === 'done') { st.target = null; st.msg = null; paint(true); return; }
    if (a === 'recent') { st.q = input.value = b.dataset.q; st.sel = 0; paint(); input.focus({ preventScroll: true }); return; }
    if (a === 'suggest') return suggest();
    if (a === 'endsug') { st.sug = false; paint(true); return; }
    if (a === 'clearq') { st.q = input.value = ''; paint(); return; }
    if (a === 'listen') return listen(id);
    if (a === 'show') { const { pl } = ctx(st); st.fresh = { list: pl, ids: [id] }; st.msg = { text: `Number ${st.pls[pl].ids.indexOf(id) + 1} in the list`, undo: false }; paint(true); return; }
    if (a === 'addcur') { const { pl } = ctx(st); return run('target', { ids: [id], pl }); }
    if (a === 'playFrom') return run('playFrom', { pl: b.dataset.pl, index: 0 });
    if (a === 'rm') { const ids = st.lsel.length > 1 && st.lsel.includes(id) ? st.lsel : [id]; st.lsel = []; return run('rm', { ids, list: b.dataset.list }); }
    if (a === 'undo' || a === 'clear') { run(a); input.focus({ preventScroll: true }); return; }
    if (a.startsWith('m-')) { const m = st.menu, v = a.slice(2); if (!m) return;
      if (m.list) { if (v === 'from') run('playFrom', { pl: m.list, index: st.pls[m.list].ids.indexOf(m.ids[0]) }); else if (v === 'next' || v === 'queue') run(v, { ids: m.ids }); else { st.lsel = v === 'rm' ? [] : st.lsel; run(v, { ids: m.ids, list: m.list }); } }
      else if (v === 'listen') listen(m.ids[0]); else doVerb(v, m.ids);
      return; }
    doVerb(a, chosen(id)); st.csel = []; input.focus({ preventScroll: true });
  });
  el.addEventListener('dblclick', e => { if (e.target.closest('button')) return; const r = e.target.closest('[data-row]'), l = e.target.closest('[data-li]'); if (r) run('play', { id: +r.dataset.id }); else if (l && l.dataset.list !== 'queue') run('playFrom', { pl: l.dataset.list, index: +l.dataset.li }); });
  el.addEventListener('contextmenu', e => { const r = e.target.closest('[data-row]'), l = e.target.closest('[data-li]'); if (!r && !l) return; e.preventDefault();
    if (r) { st.sel = +r.dataset.row; st.menu = Object.assign({ ids: chosen(+r.dataset.id) }, where(e)); }
    else { const lid = +l.dataset.id; if (!st.lsel.includes(lid) || st.lselList !== l.dataset.list) { st.lsel = [lid]; st.anchor = lid; st.lselList = l.dataset.list; } const arr = arrOf(st, l.dataset.list); st.menu = Object.assign({ list: l.dataset.list, ids: arr.filter(i => st.lsel.includes(i)) }, where(e)); }
    paint(true); });

  /* dragging: rows within a list, and candidates into a place in it */
  const clearMark = () => el.querySelectorAll('.dropb,.dropa,.dropon').forEach(n => n.classList.remove('dropb', 'dropa', 'dropon'));
  el.addEventListener('dragstart', e => { const r = e.target.closest('[data-row]'), l = e.target.closest('[data-li]'); if (!r && !l) return;
    if (r) drag = { ids: chosen(+r.dataset.id), from: 'cand' };
    else { const lid = +l.dataset.id, list = l.dataset.list; drag = { ids: st.lsel.length > 1 && st.lsel.includes(lid) && st.lselList === list ? arrOf(st, list).filter(i => st.lsel.includes(i)) : [lid], from: list }; }
    if (e.dataTransfer) { e.dataTransfer.effectAllowed = 'copyMove'; e.dataTransfer.setData('text/plain', drag.ids.map(i => SONGS[i].t).join('\n')); }
    (r || l).classList.add('dragging'); });
  const target = e => { const box = e.target.closest('[data-drop]'); if (!box) return null; const rows = [...box.querySelectorAll('[data-li]')]; let index = rows.length, row = null, after = false;
    for (const [i, n] of rows.entries()) { const b = n.getBoundingClientRect(); if (e.clientY < b.top + b.height / 2) { index = i; row = n; break; } }
    if (!row && rows.length) { row = rows[rows.length - 1]; after = true; }
    return { box, list: box.dataset.drop, index, row, after }; };
  el.addEventListener('dragover', e => { if (!drag) return; const pl = e.target.closest('[data-droppl]'); clearMark();
    if (pl && drag.from !== pl.dataset.droppl) { e.preventDefault(); pl.classList.add('dropon'); return; }
    const t = target(e); if (!t) return; e.preventDefault();
    if (t.row) t.row.classList.add(t.after ? 'dropa' : 'dropb'); else t.box.classList.add('dropon');
    const sc = t.box.closest('.scroll'), a = sc.getBoundingClientRect(); if (e.clientY < a.top + 36) sc.scrollTop -= 14; else if (e.clientY > a.bottom - 36) sc.scrollTop += 14; });
  el.addEventListener('drop', e => { if (!drag) return; const pl = e.target.closest('[data-droppl]'), d = drag; drag = null; clearMark();
    if (pl && d.from !== pl.dataset.droppl) { e.preventDefault(); run('target', { ids: d.ids, pl: pl.dataset.droppl }); return; }
    const t = target(e); if (!t) return; e.preventDefault(); st.lsel = d.from === t.list ? d.ids : []; st.lselList = t.list; run('place', { ids: d.ids, index: t.index, list: t.list }); });
  el.addEventListener('dragend', () => { drag = null; clearMark(); el.querySelectorAll('.dragging').forEach(n => n.classList.remove('dragging')); });
  paint();
  el._st = st; el._paint = paint;
  return st;
}

/* ---------- drawn iPhone and iPad screens ---------- */
const S0 = { target: LIB.target, queue: LIB.queue, cur: LIB.drive[LIB.place] };
if (QS.get('cur')) { const f = SONGS.find(s => s.t.includes(QS.get('cur'))); if (f) S0.cur = f.id; }
const REST = LIB.drive.slice(LIB.place + 1).filter(i => !LIB.queue.includes(i));
const NOW = SONGS[S0.cur], NEXT = SONGS[S0.queue[0]];
const sbar = `<div class="sbar"><span>9:41</span><span>${ic.sig}${ic.wifi}${ic.bat}</span></div>`;
const kb = () => `<div class="kb" aria-hidden="true"><div>${[...'qwertyuiop'].map(k => `<span>${k}</span>`).join('')}</div><div>${[...'asdfghjkl'].map(k => `<span>${k}</span>`).join('')}</div><div><span class="w">⇧</span>${[...'zxcvbnm'].map(k => `<span>${k}</span>`).join('')}<span class="w">⌫</span></div><div><span class="w">123</span><span class="sp">space</span><span class="ret">search</span></div></div>`;
const dupes = list => { const m = {}; list.forEach(s => { m[s.t] = (m[s.t] || 0) + 1; }); return s => m[s.t] > 1 ? s.ar + ' · ' + s.al : s.ar; };
const pPlus = n => n ? `<span class="inn">${n}</span>` : `<span class="plus">${ic.plus}</span>`;
const cap = (t, o = '') => `<span class="cap" ${o}>${t}</span>`;
function prow(s, o = {}) {
  return `<div class="p${o.n != null ? ' num' : ''}${o.now ? ' now' : ''}${o.hl ? ' hl' : ''}" ${o.st ? `style="${o.st}"` : ''}>${o.n != null ? `<span class="n">${o.n}</span>` : ''}${cv(s)}${tt(s, o.now, o.sub)}${o.ctl != null ? o.ctl : `<span class="len">${dur(s.s)}</span>`}</div>`;
}
const pTabbar = on => `<div class="tabbar"><div class="grp glass"><span class="${on === 0 ? 'on' : ''}">${ic.list}Playlists</span><span class="${on === 1 ? 'on' : ''}">${ic.lib}Library</span></div><div class="one glass">${ic.search}</div></div>`;
const pMini = () => `<div class="mini glass">${cv(NOW)}${tt(NOW)}<span class="tr"><button>${ic.pause}</button><button>${ic.next}</button></span></div>`;
const pField = (q, ph) => `<div class="pfield glass">${ic.search}<span>${q ? esc(q) + '<i class="caret"></i>' : `<i class="caret"></i><span class="ph0">${ph}</span>`}</span>${q ? `<span class="ib">${ic.x}</span>` : ''}</div>`;
const phone = (body, dark) => `<div class="scr ph${dark ? ' dk' : ''}">${sbar}${body}</div>`;
const RES = search('salt');
const added = [RES[1].id, RES[2].id];
const T2 = [...S0.target, ...added];
const undo = '<b class="un">Undo</b>';
const resRows = (n, ids, o = {}) => { const sub = dupes(RES.slice(0, n)); return RES.slice(0, n).map((s, i) => o.swipe === i ? swipeRow(s, sub(s)) : prow(s, { now: s.id === S0.cur, sub: o.listen === i ? 'Listening · 0:38 of ' + dur(s.s) : sub(s), hl: o.listen === i, ctl: o.listen === i ? cap('Stop') : o.verb ? (o.done === i ? `<span class="mk">${o.verb === 'Play Next' ? 'Next' : 'In queue'}</span>` : cap(o.verb)) : pPlus(ids.indexOf(s.id) + 1) })).join(''); };
const swipeRow = (s, sub) => `<div class="sw"><div class="swa"><span>Play Next</span><span>Add to Queue</span></div>${prow(s, { sub, ctl: cap('Play Next'), st: 'transform:translateX(184px);background:var(--bg)' })}</div>`;
const plRows = (ids, from, hl = []) => ids.map((id, i) => i < from ? '' : prow(SONGS[id], { n: i + 1, hl: hl.includes(id) })).join('');
const qRows = () => S0.queue.map(id => prow(SONGS[id], { ctl: `<span class="ib">${ic.grip}</span>` })).join('');
const restRows = n => REST.slice(0, n).map(id => prow(SONGS[id], { n: LIB.drive.indexOf(id) + 1 })).join('');
const pNowRow = () => `<div class="p now" style="height:72px">${cv(NOW, 52)}${tt(NOW, true)}<span class="tr"><button>${ic.pause}</button><button>${ic.next}</button></span></div>`;
const pProgress = s => `<span class="prog"><u></u><span>1:12</span><span>-${dur(s.s - 72)}</span></span>`;
const pTransport = `<span class="tr"><button>${ic.prev}</button><button class="pp">${ic.pause}</button><button>${ic.next}</button></span>`;
const snd = s => `<p class="snd">${esc(s.fmt)} · as it is on the server</p>`;
const bigCv = (s, st = '') => s.cv ? `<img class="cv big" style="${st}" src="covers/${s.cv}" alt="">` : `<span class="cv big nocv" style="${st}">${ic.note}</span>`;
const nav3 = `<div class="nav"><b>Songs</b><span>1,204 ${ic.right}</span></div><div class="nav"><b>Albums</b><span>118 ${ic.right}</span></div><div class="nav"><b>Artists</b><span>76 ${ic.right}</span></div>`;
const GW = SONGS.filter(s => s.al === 'Glasshouse Weather');
const aHead = (ids, msg) => `<div style="display:flex;align-items:center;gap:12px;padding:2px 20px 12px"><div style="flex:1;min-width:0"><div style="color:var(--ink2);font-size:14px">Adding to</div><div class="cond cut" style="font-size:24px;line-height:1.2">${TN}</div><div style="color:var(--ink2);font-size:14px">${msg || `${count(ids.length)} · ${total(ids)}`}</div></div><span class="pbtn" style="height:40px">Done</span></div>`;
const pseg = on => `<div class="pseg glass"><span class="${on === 0 ? 'on' : ''}">Play Next</span><span class="${on === 1 ? 'on' : ''}">Add to Queue</span></div>`;
const searchNoPl = (d, o) => phone(`<div class="pnav" style="padding:0 20px"><b class="cond" style="font-size:27px">Search</b><span style="color:var(--ink2);font-size:15px">${o.msg || count(RES.length)}</span></div>
    <div class="pbody">${resRows(8, [], o)}<div class="kbwrap"><div class="over">${pseg(o.verb === 'Play Next' ? 0 : 1)}${pField('salt')}</div>${kb()}</div></div>`, d);
const addWords = t => `<span class="cap" style="align-self:flex-start;margin:0 0 14px">${t}</span>`;
function npA(grab = true) {
  return `${grab ? '<div class="grab" style="margin-top:0"></div>' : ''}<div class="npx" style="flex:1"><p class="from">Playing from<b>${SN}</b></p>${bigCv(NOW)}
    <div class="head" style="margin:20px 0 10px"><div style="flex:1;min-width:0"><h4 class="cond">${esc(NOW.t)}</h4><p class="by">${esc(NOW.ar)}</p></div><span class="ib" style="width:34px;height:34px;background:var(--fill)">${ic.more}</span></div>
    ${addWords('Add to ' + TN)}${pProgress(NOW)}${pTransport}${snd(NOW)}</div>
    <div class="pnext">${cv(NEXT)}<span style="min-width:0"><small>Next, from your queue</small><b>${esc(NEXT.t)} <i>${esc(NEXT.ar)}</i></b><small style="margin:2px 0 0">then 2 more, then the rest of ${SN}</small></span><span class="ib" style="width:34px;height:34px">${ic.list}</span></div>`;
}
const queuePage = d => phone(`<div class="pnav"><span class="gb">${ic.down}</span><b>Up next</b><span class="gb" style="font-size:15px">Save as Playlist</span></div>
    <div class="pbody">${pNowRow()}<div class="pgh"><b>Queue</b><span>${count(S0.queue.length)} · ${total(S0.queue)}</span><span style="color:var(--ink)">Clear</span></div>${qRows()}
    <div class="pline">${ic.plus}<span class="ph0">Add a song to the queue</span></div>
    <div class="pgh" style="padding-top:12px"><b class="cut">Rest of ${SN}</b><span>${count(REST.length)} · ${total(REST)}</span></div>${restRows(6)}</div>`, d);

const PH = {
  a2a: d => phone(`${aHead(S0.target)}<div class="pbody">${resRows(8, S0.target)}<div class="kbwrap"><div class="over">${pField('salt')}</div>${kb()}</div></div>`, d),
  a2b: d => phone(`${aHead(T2, `Added as 9 and 10 ${undo}`)}<div class="pbody">${resRows(8, T2)}<div class="kbwrap"><div class="over">${pField('salt')}</div>${kb()}</div></div>`, d),
  a2c: d => phone(`<div class="pnav"><span class="gb">${ic.left}</span><b>${TN}</b><span class="gb">${ic.more}</span></div>
    <div class="pbody">${plRows(T2, 1, added)}<div class="bot">${pMini()}${pTabbar(0)}</div></div>`, d),
  a7: d => searchNoPl(d, { verb: 'Add to Queue', done: 1, msg: `Added to the queue, after 3 ${undo}` }),
  a3: d => phone(`<div class="pbody dim" style="display:flex;flex-direction:column">${npA(false)}</div><div class="sheet" style="top:70px"><div class="grab"></div>
    <div class="pnav"><b class="cond" style="font-size:24px">Up next</b><span class="pbtn" style="height:38px;font-size:15px">Save as Playlist</span></div>
    <div class="pbody"><div class="pgh"><b>Playing</b></div>${prow(NOW, { now: true, ctl: `<span class="len">-${dur(NOW.s - 72)}</span>` })}
    <div class="pgh"><b>Queue</b><span>${count(S0.queue.length)} · ${total(S0.queue)}</span><span style="color:var(--ink)">Clear</span></div>${qRows()}
    <div class="pgh"><b class="cut">Rest of ${SN}</b><span>${count(REST.length)} · ${total(REST)}</span></div>${restRows(6)}</div></div>`, d),
  a4: d => phone(`<div class="pbody" style="display:flex;flex-direction:column;padding-bottom:30px">${npA()}</div>`, d),
  a5: d => phone(`<div class="pbody"><h5 class="lt cond" style="margin-top:14px">Library</h5>${nav3}
    <div class="pgh" style="padding-top:34px"><b>Playlists</b></div><p class="psay">None yet. Name one, and every song in needle gets a plus that puts it in.</p><p class="psay" style="margin-top:14px"><span class="pbtn">${ic.plus}New playlist</span></p>
    <div class="bot">${pTabbar(1)}</div></div>`, d),

  b2a: d => phone(`<div class="pnav"><span class="gb">${ic.left}</span><span class="gb">${ic.more}</span></div>
    <div class="pbody"><h5 class="lt cond">${TN}</h5><p class="pmeta" style="margin-bottom:2px;color:var(--ink)">${NOTE}</p><p class="pmeta">${count(S0.target.length)} · ${total(S0.target)}</p><div style="display:flex;gap:10px;padding:0 20px 12px"><span class="pbtn">${ic.play}Play</span><span class="pbtn">${ic.shuffle}Shuffle</span></div>
    ${plRows(S0.target, 0)}<div class="bot" style="padding-bottom:26px"><div class="pfield glass">${ic.plus}<span class="ph0">Add a song</span></div>${pMini()}</div></div>`, d),
  b2b: d => phone(`<div class="pnav"><span class="gb">${ic.left}</span><b>${TN}</b><span class="gb" style="font-weight:600">Done</span></div>
    <div class="pbody">${plRows(S0.target, 6)}<div class="pline">${ic.plus}<span>salt<i class="caret"></i></span><span class="n2">${count(RES.length)}</span></div>${resRows(6, S0.target)}<div class="kbwrap">${kb()}</div></div>`, d),
  b2c: d => phone(`<div class="pnav"><span class="gb">${ic.left}</span><b>${TN}</b><span class="gb" style="font-weight:600">Done</span></div>
    <div class="pbody">${plRows(T2, 7, added)}<div class="pline">${ic.plus}<span>salt<i class="caret"></i></span><span class="n2">Added as 9 and 10 ${undo}</span></div>${resRows(6, T2)}<div class="kbwrap">${kb()}</div></div>`, d),
  b8: d => phone(`<div class="pnav"><span class="gb">${ic.left}</span><b>${TN}</b><span class="gb" style="font-weight:600">Done</span></div>
    <div class="pbody">${plRows(S0.target, 6)}<div class="pline">${ic.plus}<span>salt<i class="caret"></i></span><span class="n2">Your music is paused at 1:12</span></div>${resRows(6, S0.target, { listen: 2 })}<div class="kbwrap">${kb()}</div></div>`, d),
  b7: d => d ? searchNoPl(d, { verb: 'Play Next', done: 0, msg: `Plays next ${undo}` }) : searchNoPl(d, { verb: 'Play Next', swipe: 3 }),
  b3: queuePage,
  b4: d => phone(`<div class="pnav"><span class="gb">${ic.down}</span><span style="text-align:center;font-size:13px;color:var(--ink2);line-height:1.3">Playing from<b style="display:block;color:var(--ink);font-size:15px">${SN}</b></span><span class="gb">${ic.more}</span></div>
    <div class="pbody"><div class="npx" style="padding-top:6px"><div style="display:grid;grid-template-columns:150px minmax(0,1fr);gap:16px;align-items:center;margin-bottom:14px">${bigCv(NOW)}<div style="min-width:0"><h4 class="cond" style="font-size:24px;-webkit-line-clamp:3">${esc(NOW.t)}</h4><p class="by" style="white-space:normal">${esc(NOW.ar)}</p></div></div>
    ${addWords('Add to ' + TN)}${pProgress(NOW)}${pTransport}${snd(NOW)}</div>
    <div class="pgh" style="padding-top:12px"><b>Queue</b><span>${count(S0.queue.length)} · ${total(S0.queue)}</span></div>${qRows()}
    <div class="pgh" style="padding-top:10px"><b class="cut">Rest of ${SN}</b><span>${count(REST.length)}</span></div>${restRows(3)}</div>`, d),
  b5: d => phone(`<div class="pbody"><h5 class="lt cond" style="margin-top:14px">Playlists</h5>
    <div class="pline" style="margin-top:14px">${ic.plus}<span><i class="caret"></i><span class="ph0">Name your first playlist</span></span></div>
    <p class="psay" style="margin-top:12px">A playlist starts as a name. After that you type songs into it, one line at a time.</p>
    <div class="pgh" style="padding-top:34px"><b>Library</b></div>${nav3}<div class="bot">${pTabbar(0)}</div></div>`, d),
};

/* iPad */
const albRows = () => GW.map(s => `<div class="p" style="grid-template-columns:22px minmax(0,1fr) auto 30px"><span class="n">${s.n}</span><span class="tt"><b>${esc(s.t)}</b></span><span class="len" style="margin-right:6px">${dur(s.s)}</span>${pPlus(S0.target.indexOf(s.id) + 1)}</div>`).join('');
const albHead = small => { const a = AL[GW[0].ali]; return `<div class="alb" ${small ? 'style="grid-template-columns:96px minmax(0,1fr);gap:16px;padding:4px 20px 12px"' : ''}><img class="cv" ${small ? 'style="width:96px"' : ''} src="covers/${a[3]}" alt=""><div><h5 class="cond" ${small ? 'style="font-size:24px"' : ''}>${esc(a[0])}</h5><p>${esc(a[1])} · ${a[2]} · ${count(GW.length)}</p><span class="pbtn" style="height:38px;font-size:15px">${ic.plus}Add all ${GW.length}</span></div></div>`; };
const padBar = () => `<footer class="pb"><span class="cur">${cv(NOW)}${tt(NOW, false, NOW.ar + ' · from ' + SN)}</span><span style="display:flex;align-items:center;gap:14px">${transport()}${progress(NOW)}</span><span class="nx"><span>Next, from the queue</span>${cv(NEXT)}${tt(NEXT)}</span></footer>`;
const padB = (d, body, k = '') => `<div class="scr pad S ${k}${d ? ' dk' : ''}">${sbar}${body}</div>`;
const padPage = (ids, o = {}) => `<section class="col"><div class="ptb"><span class="gb">${ic.sidebar}</span>${o.short ? `<b class="cond" style="font-size:22px">${TN}</b><span style="color:var(--ink2)">${count(ids.length)} · ${total(ids)}</span>` : ''}<span class="gb" style="margin-left:auto">${ic.more}</span></div><div class="scroll">${o.short ? '' : `<h5 class="cond">${TN}</h5><p class="pmeta">${NOTE}</p>
  <div class="pact"><span class="pmeta">${count(ids.length)} · ${total(ids)}</span><span class="pbtn">${ic.play}Play</span><span class="pbtn">${ic.shuffle}Shuffle</span></div>`}${plRows(ids, o.from || 0, o.hl)}${o.bare ? '' : `<div class="pline">${ic.plus}<span class="ph0">Add a song</span><span class="n2">${o.slot || 'Suggest'}</span></div>`}</div></section>`;
const padNow = () => `<div class="pnow"><div>${cv(NOW, 132)}<span><h4 class="cond">${esc(NOW.t)}</h4><p>${esc(NOW.ar)}</p><p>from ${SN}</p></span></div>${pProgress(NOW)}${pTransport}</div>`;
const padQueue = n => `<div class="pgh"><b>Queue</b><span>${count(S0.queue.length)} · ${total(S0.queue)}</span><span style="color:var(--ink)">Clear</span></div>${qRows()}<div class="pgh"><b class="cut">Rest of ${SN}</b><span>${count(REST.length)}</span></div>${restRows(n)}`;
const PAD = {
  a6: d => `<div class="scr pad A${d ? ' dk' : ''}">${sbar}<section class="col"><div class="ptb"><span class="gb">${ic.sidebar}</span><span class="gb">${ic.left}</span><span style="color:var(--ink2)">Odile Marrow</span><span class="sf">${ic.search}<span style="color:var(--ink3)">Search</span></span></div><div class="scroll">${albHead()}${albRows()}</div></section>
    <aside class="dest" style="grid-template-rows:auto auto auto minmax(0,1fr)"><div class="p now" style="height:76px;border-bottom:1px solid var(--line)">${cv(NOW, 52)}${tt(NOW, true, NOW.ar + ' · from ' + SN)}<span class="tr"><button>${ic.pause}</button><button>${ic.next}</button></span></div>
      <div><div class="pgh" style="padding-top:12px"><b>Queue</b><span>${count(S0.queue.length)} · ${total(S0.queue)}</span></div>${S0.queue.map(id => prow(SONGS[id])).join('')}<div class="pgh" style="padding-top:8px"><b class="cut">Rest of ${SN}</b><span>${count(REST.length)}</span></div>${restRows(1)}</div>
      <div class="dh" style="padding:12px 20px 6px;border-top:1px solid var(--line)"><h5 class="cond" style="font-size:24px">${TN}</h5><p><span>${count(S0.target.length)} · ${total(S0.target)}</span><span class="txt" style="padding:6px 12px;border-radius:15px">Done</span></p></div><div class="scroll">${S0.target.map((id, i) => prow(SONGS[id], { n: i + 1 })).join('')}</div></aside></div>`,
b6: d => padB(d, padPage(S0.target) + `<aside class="rcol">${padNow()}<div class="scroll">${padQueue(5)}</div></aside>`),
  b6t: d => padB(d, padPage(T2, { hl: added, from: 4, short: true, slot: `Added as 9 and 10 ${undo}` }) + `<aside class="rcol"><div class="find"><div class="fd">${pField('salt')}<span class="pbtn">Done</span></div><p><span>${count(RES.length)}</span><span>into ${TN}</span></p></div><div class="scroll">${resRows(9, T2)}</div></aside>${kb()}`, 'type'),
  b6p: d => padB(d, padPage(S0.target) + `<div class="over2">${pMini()}</div>`, 'tall'),
  b6q: d => padB(d, padPage(T2, { hl: added, from: 4, short: true, bare: true }) + `<section class="under"><div class="pline">${ic.plus}<span>salt<i class="caret"></i></span><span class="n2">Added as 9 and 10 ${undo}</span></div><div class="scroll">${resRows(5, T2)}</div></section>${kb()}`, 'tall type'),
};

/* ---------- C, kept as one picture ---------- */
function oldC() {
  const ring = isIn => `<span class="add${isIn ? ' in' : ''}">${isIn ? ic.check : ic.plus}</span>`;
  const item = id => { const s = SONGS[id]; return `<div class="li">${cv(s)}<b>${esc(s.t)}</b><i>${esc(s.ar)}</i></div>`; };
  return `<div class="scr mac C"><div class="ctb">${lights}<span class="tabs"><button class="on">Songs</button><button>Albums</button><button>Artists</button><button>Playlists</button></span><span class="sf">${ic.search}<span style="flex:1">salt</span><span class="n">${count(RES.length)}</span></span><span class="sp0"></span></div>
    <section class="col"><div class="ch"><span></span><span>Title</span><span>Artist</span><span>Album</span><span></span><span class="len">Time</span><span></span><span></span></div>
      <div class="scroll" style="padding:6px 0">${RES.slice(0, 15).map((s, i) => `<div class="r${i === 0 ? ' sel now' : ''}">${cv(s)}<b class="cut">${i === 0 ? ic.bars : ''}${esc(s.t)}</b><i class="cut">${esc(s.ar)}</i><span class="al cut">${esc(s.al)}</span><span></span><span class="len">${dur(s.s)}</span><span></span>${ring(false)}</div>`).join('')}</div></section>
    <aside class="dest"><div class="dh"><h5 class="cond">${TN}</h5><p><span>${count(S0.target.length)} · ${total(S0.target)}</span><span class="txt">Done</span></p></div><div class="scroll">${S0.target.map((id, i) => { const s = SONGS[id]; return `<div class="d"><span class="n">${i + 1}</span>${cv(s, 36)}${tt(s)}<span class="len">${dur(s.s)}</span></div>`; }).join('')}</div></aside>
    <footer class="lane"><div class="cur">${cv(NOW)}<div style="min-width:0"><h4 class="cond">${esc(NOW.t)}</h4><p>${esc(NOW.ar)}</p><p>from ${SN}</p><div style="display:flex;align-items:center">${transport()}</div>${progress(NOW)}</div></div>
      <div class="run"><div class="lg"><div class="gl"><b>Queue</b><span>${count(S0.queue.length)} · ${total(S0.queue)}</span></div><div class="lis">${S0.queue.map(item).join('')}</div></div><div class="lg"><div class="gl"><b>Rest of ${SN}</b><span>${count(REST.length)} · ${total(REST)}</span></div><div class="lis">${REST.slice(0, 9).map(item).join('')}</div></div></div></footer></div>`;
}

/* ---------- putting it on the page ---------- */
function fit() {
  document.querySelectorAll('.fit').forEach(w => { const el = w.firstElementChild; if (!el) return; el.style.zoom = 1; const nat = el.offsetWidth + (el.classList.contains('mac') ? 0 : 18); el.style.zoom = Math.min(1, w.clientWidth / nat); });
}
const MACS = {
  macB: { c: 'B' }, macBi: { c: 'B', q: '' }, macBg: { c: 'B', q: '', sug: true, sel: 1 }, macBl: { c: 'B', doc: 'drive', q: '' }, macB60: { c: 'B', doc: 'drive', q: 'low' }, macBs: { c: 'B', doc: 'search', q: 'okafor' }, macBq: { c: 'B', doc: 'queue', q: '' }, macBp: { c: 'B', q: 'salt', sel: 2, preview: 'sel' },
  macA: { c: 'A' }, macAs: { c: 'A', target: null, q: 'okafor' },
};
function build() {
  const only = QS.get('only');
  if (only) { const page = document.querySelector('.page'), keep = [...document.querySelectorAll('[data-screen]')].filter(w => only.split(',').includes(w.dataset.screen) && !w.hasAttribute('data-inert')); page.innerHTML = ''; keep.forEach(w => page.appendChild(w)); document.body.classList.add('only'); }
  document.querySelectorAll('[data-screen]').forEach(w => {
    const [id, flag] = w.dataset.screen.split(':'), dark = flag === 'dark';
    if (MACS[id]) { const el = document.createElement('div'); w.appendChild(el); const o = Object.assign({ dark }, MACS[id]); if (QS.get('q') != null && only) o.q = QS.get('q');
      const st = mountMac(el, o.c, o);
      if (o.preview === 'sel') { st.preview = st.res[st.sel].id; st.msg = { text: 'Listening. The music is paused at 1:12', undo: false }; el._paint(true); }
      if (w.hasAttribute('data-inert')) el.inert = true;
    } else if (id === 'oldC') w.innerHTML = oldC();
    else if (PH[id]) w.innerHTML = PH[id](dark);
    else if (PAD[id]) w.innerHTML = PAD[id](dark);
  });
  fit(); addEventListener('resize', fit);
  /* a driver for checks: ?only=macB&do=type:okafor;key:Enter;key:Meta+Enter;click:.sel .plus;drag:[data-li="8"]>[data-li="0"] */
  const todo = QS.get('do');
  if (todo) { const el = document.querySelector('.scr.mac'), input = el.querySelector('.line input'), st = el._st; input.focus(); let steps = 0;
    const mouse = (type, n, o = {}) => { const b = n.getBoundingClientRect(); n.dispatchEvent(new MouseEvent(type, Object.assign({ bubbles: true, cancelable: true, clientX: b.left + 20, clientY: b.top + b.height / 2 }, o))); };
    for (const step of todo.split(';')) { const [k, v] = step.split(/:(.*)/); steps++;
      if (k === 'type') { input.focus(); input.value = v; input.dispatchEvent(new Event('input', { bubbles: true })); }
      else if (k === 'key') { const p = v.split('+'), key = p.pop(); (document.activeElement && el.contains(document.activeElement) ? document.activeElement : input).dispatchEvent(new KeyboardEvent('keydown', { key: key === 'Space' ? ' ' : key, bubbles: true, cancelable: true, metaKey: p.includes('Meta'), shiftKey: p.includes('Shift'), altKey: p.includes('Alt') })); }
      else if (k === 'click' || k === 'cmdclick' || k === 'shiftclick') mouse('click', el.querySelector(v), { metaKey: k === 'cmdclick', shiftKey: k === 'shiftclick' });
      else if (k === 'dbl') mouse('dblclick', el.querySelector(v));
      else if (k === 'rclick') mouse('contextmenu', el.querySelector(v));
      else if (k === 'name') { const n = el.querySelector('input.name'); n.value = v; n.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', bubbles: true, cancelable: true })); }
      else if (k === 'drag') { const [a, b] = v.split('>'), src = el.querySelector(a), dst = el.querySelector(b), r = dst.getBoundingClientRect(); const ev = t => new MouseEvent(t, { bubbles: true, cancelable: true, clientX: r.left + 30, clientY: r.top + 4 }); src.dispatchEvent(new MouseEvent('dragstart', { bubbles: true })); dst.dispatchEvent(ev('dragover')); dst.dispatchEvent(ev('drop')); el.dispatchEvent(new MouseEvent('dragend', { bubbles: true })); }
    }
    const { pl } = ctx(st), arr = pl ? st.pls[pl].ids : [], line = el.querySelector('.line').getBoundingClientRect(), fr = el.getBoundingClientRect(), pre = document.createElement('pre');
    pre.textContent = JSON.stringify({ steps, doc: st.doc, q: st.q, n: arr.length, list: arr.slice(0, 3).concat(arr.slice(-5)).map(i => SONGS[i].t), queue: st.queue.map(i => SONGS[i].t), cur: SONGS[st.cur].t, loose: st.loose, src: st.srcId, place: st.place, msg: st.msg && st.msg.text, lineAt: Math.round(100 * (line.top + line.height / 2 - fr.top) / fr.height) + '%', cands: el.querySelectorAll('.c').length, focus: document.activeElement === input, names: st.order.map(i => st.pls[i].name) });
    pre.style.cssText = 'font:12px/1.4 ui-monospace,monospace;white-space:pre-wrap;margin:0 20px;max-width:1300px;order:-1;flex:0 0 100%'; document.querySelector('.page').prepend(pre); }
}
window.needleConcepts = { mountMac, SONGS, search };
if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', build); else build();
})();
