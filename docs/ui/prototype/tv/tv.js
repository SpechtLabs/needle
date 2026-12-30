// needle on Apple TV: three drawn concepts with a keyboard standing in for the remote.
// Arrow keys = the ring or the touch surface, Return = its centre, Escape = Back, Space = Play/Pause.
'use strict';
const Q = new URLSearchParams(location.search);
const SHOT = Q.has('shot');
const COVERS = "../covers/";
const esc = s => String(s).replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));

// ---------- state ----------
const S = {
  c: Q.get('c') || 'a', view: 'player', theme: Q.get('theme') || 'dark',
  pl: 0, pos: TV.place, cur: null, curQ: false, queue: TV.queue.slice(), hist: [],
  t: 72, playing: false, bare: false, f: 0, pf: 0, mf: 0, af: 0, sf: 0, menu: null, note: '', home: false,
  fav: new Set(), enter: '', flash: '', from: 'player', vo: false, vf: 1,
};
S.cur = TV.playlists[0].songs[S.pos];
const PL = () => TV.playlists[S.pl];

// ---------- small helpers ----------
const mmss = s => Math.floor(s / 60) + ':' + String(Math.floor(s % 60)).padStart(2, '0');
const dur = s => { const m = Math.round(s / 60); return m < 60 ? m + ' min' : Math.floor(m / 60) + ' h ' + (m % 60) + ' min'; };
const total = a => dur(a.reduce((n, s) => n + s.s, 0));
const songs = n => n + (n === 1 ? ' song' : ' songs');
const wide = s => [...s].reduce((n, ch) => n + (ch.charCodeAt(0) > 0x2e80 ? 2.4 : 1), 0);
// A song without a cover gets a plain plate, as in the other apps. Nothing is invented for it.
const cover = (s, cls = '') => s.c ? `<img class="cv ${cls}" src="${COVERS}${s.c}" alt="">` : `<div class="cv nocv ${cls}" role="img" aria-label="No cover"></div>`;
const sound = f => {
  const m = f.match(/^(\w+)(?: (\d+) bit)? ([\d.]+) kHz/); if (!m) return f;
  const base = `${m[1]}, ${m[3]} kHz${m[2] ? `, ${m[2]} bit` : ''}`;
  return m[3] === '48' ? base + ', as it is on the server' : base + ' · played at 48 kHz';
};
const I = {
  play: '<svg class="i" viewBox="0 0 24 24"><path d="M7 4.2v15.6L20 12z"/></svg>',
  pause: '<svg class="i" viewBox="0 0 24 24"><rect x="5.6" y="4.5" width="4.6" height="15" rx="1"/><rect x="13.8" y="4.5" width="4.6" height="15" rx="1"/></svg>',
  up: '<svg class="i s" viewBox="0 0 24 24"><path d="M5 15l7-7 7 7"/></svg>',
  down: '<svg class="i s" viewBox="0 0 24 24"><path d="M5 9l7 7 7-7"/></svg>',
  left: '<svg class="i s" viewBox="0 0 24 24"><path d="M15 5l-7 7 7 7"/></svg>',
  right: '<svg class="i s" viewBox="0 0 24 24"><path d="M9 5l7 7-7 7"/></svg>',
  mic: '<svg class="i s" viewBox="0 0 24 24"><rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5.500 11.500a6.500 6.500 0 0 0 13 0M12 18v3"/></svg>',
  heart: '<svg class="i" viewBox="0 0 24 24"><path d="M12 20.600S3.800 15.700 3.800 9.700A4.500 4.500 0 0 1 12 7.200a4.500 4.500 0 0 1 8.200 2.500c0 6-8.200 10.900-8.200 10.900z"/></svg>',
  bars: '<svg class="i bars" viewBox="0 0 11 10" aria-label="Playing"><rect x="0" y="4" width="2.400" height="6" rx=".6"/><rect x="4.300" y="0" width="2.400" height="10" rx=".6"/><rect x="8.600" y="2.500" width="2.400" height="7.500" rx=".6"/></svg>',
};

// The room takes the colour along the sleeve's edge. Dark appearance deepens it.
function hsl(hex) {
  const n = parseInt(hex.slice(1), 16), r = (n >> 16) / 255, g = (n >> 8 & 255) / 255, b = (n & 255) / 255;
  const mx = Math.max(r, g, b), mn = Math.min(r, g, b), l = (mx + mn) / 2, d = mx - mn;
  let h = 0, s = 0;
  if (d) { s = d / (1 - Math.abs(2 * l - 1)); h = mx === r ? ((g - b) / d) % 6 : mx === g ? (b - r) / d + 2 : (r - g) / d + 4; h *= 60; if (h < 0) h += 360; }
  return [h, s, l];
}
function room(s, rest) {
  const [h, sat, l] = hsl(TV.edge[s.c] || '#3a3936');
  // Chroma, not HSL saturation: a nearly white edge has no colour worth deepening.
  const n = parseInt((TV.edge[s.c] || '#3a3936').slice(1), 16), ch = (Math.max(n >> 16, n >> 8 & 255, n & 255) - Math.min(n >> 16, n >> 8 & 255, n & 255)) / 255;
  let L = l, Sa = sat;
  if (rest) { L = Math.min(l, .075); Sa = Math.min(.4, ch * 1.2); }
  else if (S.theme === 'dark') { L = Math.min(l, .15); Sa = Math.min(.5, ch * 1.5); }
  const dark = L < .5;
  const ink = rest ? '233,230,223' : dark ? '250,248,243' : '22,21,19';
  const a = rest ? [.8, .5, .3] : dark ? [1, .68, .42] : [1, .66, .4];
  return `--bg:hsl(${h.toFixed(0)} ${(Sa * 100).toFixed(0)}% ${(L * 100).toFixed(1)}%);--ink:rgba(${ink},${a[0]});--ink2:rgba(${ink},${a[1]});--ink3:rgba(${ink},${a[2]});--fill:rgba(${ink},.13);--line:rgba(${ink},.22)`;
}

// ---------- the queue rules, as far as a TV needs them ----------
// Order: the song that plays, the songs put next, the songs added to the queue, the rest of the playlist.
function upcoming() {
  const out = S.queue.map((s, i) => ({ s, q: true, i }));
  PL().songs.slice(S.pos + 1).forEach((s, k) => out.push({ s, q: false, i: S.pos + 1 + k }));
  return out;
}
function start(song, fromQ) { S.hist.push({ s: S.cur, q: S.curQ }); S.cur = song; S.curQ = fromQ; S.t = 0; }
function next() {
  if (S.queue.length) start(S.queue.shift(), true);
  else if (S.pos + 1 < PL().songs.length) { S.pos++; start(PL().songs[S.pos], false); }
  else { S.playing = false; S.t = 0; }
}
function prev() {
  if (S.t > 3 || !S.hist.length) { S.t = 0; return; }
  const h = S.hist.pop();
  if (S.curQ) S.queue.unshift(S.cur); else S.pos = Math.max(0, S.pos - 1);
  S.cur = h.s; S.curQ = h.q; S.t = 0;
}
function playUpcoming(k) {
  const u = upcoming()[k]; if (!u) return;
  if (u.q) { S.queue.splice(u.i, 1); start(u.s, true); } else { S.pos = u.i; start(u.s, false); }
  S.playing = true;
}
function playList(i) { S.hist.push({ s: S.cur, q: S.curQ }); S.pl = i; S.pos = 0; S.cur = PL().songs[0]; S.curQ = false; S.t = 0; S.playing = true; }
function say(t) { S.note = t; clearTimeout(say.h); if (!SHOT) say.h = setTimeout(() => { S.note = ''; render(); }, 2600); }

// ---------- pieces ----------
const prog = () => `<div class="pl"><i data-w style="width:${(S.t / S.cur.s * 100).toFixed(2)}%"></i></div><div class="pt"><span data-e>${mmss(S.t)}</span><span data-r>-${mmss(S.cur.s - S.t)}</span></div>`;
const mosaic = p => { const cs = [...new Set(p.songs.map(s => s.c).filter(Boolean))].slice(0, 4); return `<div class="mos">${cs.map(c => `<img src="${COVERS}${c}" alt="">`).join('')}</div>`; };
const fromLine = () => S.curQ ? ['Playing from', 'The queue', ''] : [S.playing ? 'Playing from' : 'Paused in', PL().name, `${S.pos + 1} of ${PL().songs.length}`];
function ring() {
  const g = (x, y, d) => `<g transform="translate(${x - 17} ${y - 17}) scale(1.42)" class="g">${d}</g>`;
  const hit = { left: [37, 115], right: [193, 115], up: [115, 37], down: [115, 193] }[S.flash];
  return `<div class="ring"><svg viewBox="0 0 230 230" aria-hidden="true">
    <circle cx="115" cy="115" r="80" fill="none" stroke="var(--fill)" stroke-width="58"/>
    ${hit ? `<circle class="hit" cx="${hit[0]}" cy="${hit[1]}" r="27"/>` : ''}
    <circle class="hub" cx="115" cy="115" r="47" ${S.flash === 'select' ? 'opacity=".7"' : ''}/>
    ${g(37, 115, '<path d="M21.500 5v14L12 12.400V19L2.500 12 12 5v6.600z"/>')}
    ${g(193, 115, '<path d="M2.500 5v14L12 12.400V19l9.500-7L12 5v6.600z"/>')}
    <g transform="translate(98 22) scale(1.42)" fill="none" stroke="var(--ink)" stroke-width="2.600" stroke-linecap="round" stroke-linejoin="round"><path d="M5 15l7-7 7 7"/></g>
    <g transform="translate(98 174) scale(1.42)" fill="none" stroke="var(--ink)" stroke-width="2.600" stroke-linecap="round" stroke-linejoin="round"><path d="M5 9l7 7 7-7"/></g>
    <g transform="translate(${S.playing ? 91 : 93} 91) scale(2)" class="gh">${S.playing ? '<rect x="5.600" y="4.500" width="4.600" height="15" rx="1"/><rect x="13.800" y="4.500" width="4.600" height="15" rx="1"/>' : '<path d="M7 4.200v15.600L20 12z"/>'}</g>
  </svg></div>`;
}
function menuHtml() {
  if (!S.menu) return '';
  return `<div class="scrim"></div><div class="menu ${S.c === 'a' && S.view === 'player' ? 'col' : ''}"><h4 class="cut">${esc(S.menu.title)}</h4>${S.menu.items.map((m, i) => `<div class="${i === S.mf ? 'f' : ''}">${esc(m[0])}</div>`).join('')}</div>`;
}
function openMenu(song, where) {
  const fav = S.fav.has(song.t) ? 'Take the heart away' : 'Give it a heart';
  const add = ['Add to a playlist', () => say(`Added to Sunday Morning, Slowly as number 9`)];
  const heart = [fav, () => { S.fav.has(song.t) ? S.fav.delete(song.t) : S.fav.add(song.t); say(S.fav.has(song.t) ? 'In Favorites, and starred on the server' : 'Heart taken away'); }];
  let items;
  if (where === 'now') items = [heart, add, ['Shuffle the rest of the playlist', () => say('The rest is shuffled. The queue stays as it is')], ['Start the playlist again when it ends', () => say('Repeats when it ends')]];
  else if (where === 'up') items = [['Play next', () => { moveToQueue(song, true); say('Plays next'); }], ['Add to queue', () => { moveToQueue(song, false); say('Added to the queue'); }], heart, add];
  else items = [['Play from the start', () => { playList(where); S.view = 'player'; }], ['Shuffle', () => { playList(where); S.view = 'player'; say('Shuffled'); }], ['Add all of it to the queue', () => say(`${songs(TV.playlists[where].songs.length)} added to the queue`)]];
  S.menu = { title: where === +where ? TV.playlists[where].name : `${song.t} · ${song.a}`, items }; S.mf = 0;
}
function moveToQueue(song, top) {
  const qi = S.queue.indexOf(song); if (qi >= 0) S.queue.splice(qi, 1);
  top ? S.queue.unshift(song) : S.queue.push(song);
}

// ---------- A: the sleeve ----------
function aPlayer() {
  const s = S.cur, up = upcoming(), n = up[0], w = wide(s.t), fl = fromLine();
  const size = w <= 10 ? 150 : w <= 13 ? 124 : w <= 28 ? 100 : 72;
  return `<div class="view room A ${S.bare ? 'bare' : ''}" style="${room(s)}">
    ${cover(s, 'a-cv')}
    <div class="a-col">
      <div class="a-from">${fl[0]}<b class="cut">${esc(fl[1])}${fl[2] ? ` <span style="font-weight:400;color:var(--ink2)">· ${fl[2]}</span>` : ''}</b></div>
      <div class="a-tt"><h1 class="cond" style="font-size:${size}px">${esc(s.t)}</h1><p class="cut">${esc(s.a)}</p></div>
      <div class="a-prog">${prog()}<div class="a-snd cut">${sound(s.f)}</div></div>
      ${S.vo ? voRow() : `<div class="a-low">${ring()}
        <div class="a-next">
          <div class="a-up">${I.up}<span>Playlists</span></div>
          <div class="a-dn">${I.down}<div>${n ? `<small>${n.q ? 'Next, from the queue' : 'Next'}</small><b class="cut">${esc(n.s.t)}</b><span class="cut">${esc(n.s.a)}${S.queue.length > 1 ? ` · ${S.queue.length} queued` : ''}</span>` : '<small>Next</small><b>Nothing. The music stops here</b>'}</div></div>
        </div>
      </div>`}
    </div>${menuHtml()}</div>`;
}
function voRow() {
  const B = [['Previous', '<svg class="i" viewBox="0 0 24 24"><path d="M21.500 5v14L12 12.400V19L2.500 12 12 5v6.600z"/></svg>'], [S.playing ? 'Pause' : 'Play', S.playing ? I.pause : I.play], ['Next', '<svg class="i" viewBox="0 0 24 24"><path d="M2.500 5v14L12 12.400V19l9.500-7L12 5v6.600z"/></svg>'], ['Heart', I.heart]];
  const T = ['Up next', 'Playlists'];
  return `<div class="a-low vo"><div>${B.map((b, i) => `<div class="vb ${S.vf === i ? 'f' : ''}" aria-label="${b[0]}">${b[1]}</div>`).join('')}</div><div>${T.map((t, i) => `<div class="vb t ${S.vf === i + 4 ? 'f' : ''}">${t}</div>`).join('')}</div></div>`;
}
function rowHtml(u, k, f) {
  return `<div class="row ${f ? 'f' : ''}">${cover(u.s)}<div class="tx"><b class="cut">${esc(u.s.t)}</b><span class="cut">${esc(u.s.a)}</span></div><time>${mmss(u.s.s)}</time></div>`;
}
function aQueue() {
  const s = S.cur, up = upcoming(), nq = S.queue.length, rest = up.slice(nq);
  const shift = Math.max(0, S.f - 4) * 112;
  let h = '';
  if (nq) h += `<div class="gh"><b>Queue</b><span>${songs(nq)} · ${total(S.queue)}</span></div>` + up.slice(0, nq).map((u, k) => rowHtml(u, k, S.f === k)).join('');
  h += `<div class="gh"><b>Rest of ${esc(PL().name)}</b><span>${songs(rest.length)} · ${total(rest.map(u => u.s))}</span></div>` + rest.slice(0, 40).map((u, k) => rowHtml(u, k + nq, S.f === k + nq)).join('');
  return `<div class="view">
    <div class="q-side room" style="${room(s)}">${cover(s)}<h2 class="cond">${esc(s.t)}</h2><p class="cut">${esc(s.a)}</p>${prog()}</div>
    <div class="q-main"><div class="q-in" style="transform:translateY(-${shift}px)">${h}</div></div>${menuHtml()}</div>`;
}
function listsHtml(extra) {
  const rows = [`<div class="prow ${S.pf === 0 ? 'f' : ''}"><div class="ico">${I.mic}</div><div class="pn"><h3 class="cond">Search</h3><span>Hold the Siri button and say it</span></div></div>`]
    .concat(TV.playlists.map((p, i) => `<div class="prow ${S.pf === i + 1 ? 'f' : ''}"><div style="width:104px;height:104px" class="mos">${mosaic(p).replace('<div class="mos">', '').replace(/<\/div>$/, '')}</div><div class="pn"><h3 class="cond"><span class="cut">${esc(p.name)}</span>${i === S.pl ? I.bars.replace('class="i bars"', 'class="i bars" style="font-size:30px"') : ''}</h3><span>${songs(p.songs.length)} · ${total(p.songs)}</span></div></div>`));
  return `<div class="pls">${rows.join('')}</div>${extra || ''}`;
}
function aLists() {
  const p = TV.playlists[S.pf - 1];
  const big = p ? `<div class="pl-big">${mosaic(p)}<p><b>Press</b> to play it${S.pf - 1 === S.pl ? ' from the start' : ''}. <b>Hold</b> for shuffle and more.<br>What you queued stays in the queue.</p></div>`
    : `<div class="pl-big"><p style="margin-top:0;font-size:34px;color:var(--ink)">Say a song, an artist or a playlist.</p><p>Typing works too: the field brings the keyboard up on your iPhone.</p></div>`;
  return `<div class="view">${listsHtml(big)}${menuHtml()}</div>`;
}
const HITS = TV.search.songs;
function aSearch() {
  return `<div class="view"><div class="sr-q"><span class="mic">${I.mic}</span><b class="cond">${esc(TV.search.q)}</b><small>${songs(HITS.length)} · Hold the Siri button to say something else</small></div>
    <div class="sr-list">${HITS.map((s, k) => `<div class="row ${S.sf === k ? 'f' : ''}">${cover(s)}<div class="tx"><b class="cut">${esc(s.t)}</b><span class="cut">${esc(s.a)} · ${esc(s.al)}</span></div><time>${mmss(s.s)}</time></div>`).join('')}</div>
    <div class="pl-big" style="left:1380px;width:420px;top:250px"><p style="margin-top:0"><b>Press</b> plays the song now. The playlist goes on afterwards.<br><br><b>Hold</b> for Play next and Add to queue.</p></div>${menuHtml()}</div>`;
}

// ---------- B: the set list ----------
function bList(peek) {
  const s = S.cur, up = upcoming(), nq = S.queue.length, w = wide(s.t), last = S.hist[S.hist.length - 1];
  const size = w <= 17 ? 150 : w <= 26 ? 112 : 80;
  const shift = S.f > 3 ? (S.f - 3) * 108 : 0;
  const r = (u, k) => `<div class="b-row ${S.f === k + 1 ? 'f' : ''} ${k > 2 ? 'far' : ''}">${cover(u.s)}<h3 class="cond cut">${esc(u.s.t)}</h3><span class="cut">${esc(u.s.a)}</span><time>${mmss(u.s.s)}</time></div>`;
  let h = last ? `<div class="b-prev">${cover(last.s)}<b class="cond cut">${esc(last.s.t)}</b><span class="cut">${esc(last.s.a)}</span></div>` : '';
  h += `<div class="b-now ${S.f === 0 ? 'f' : ''}">${cover(s)}<div class="tx"><h1 class="cond" style="font-size:${size}px">${esc(s.t)}</h1><p>${S.playing ? I.bars.replace('class="i bars"', 'class="i bars" style="font-size:34px"') : `<span style="font-size:34px;display:flex">${I.pause}</span>`}<span class="cut">${esc(s.a)}</span></p>${prog()}</div></div>`;
  if (nq) h += `<div class="b-gh"><b>Queue</b><span>${songs(nq)} · ${total(S.queue)}</span></div>` + up.slice(0, nq).map(r).join('');
  const rest = up.slice(nq);
  h += `<div class="b-gh"><b>Rest of ${esc(PL().name)}</b><span>${songs(rest.length)} · ${total(rest.map(u => u.s))}</span></div>` + rest.slice(0, 30).map((u, k) => r(u, k + nq)).join('');
  const list = `<div class="b-list"><div class="b-in" style="transform:translateY(-${shift}px)">${h}</div></div>`;
  if (peek) return list;
  const fl = fromLine();
  return `<div class="view B ${S.bare ? 'bare' : ''}"><div class="b-head"><b>${esc(fl[1])}</b>${fl[2]}<span style="opacity:.8">· ${sound(s.f)}</span>
    <div class="hint"><span>${I.left} Playlists</span><span>Sleeve ${I.right}</span></div></div>${list}${menuHtml()}</div>`;
}
function bLists() {
  return `<div class="view B"><div class="b-lists">${listsHtml()}</div><div class="b-peek">${bList(true)}</div>${menuHtml()}</div>`;
}
function bSleeve() {
  const s = S.cur;
  return `<div class="view room b-sl" style="${room(s)}">${cover(s)}<div class="back">${I.left} Set list</div>
    <div class="side"><h2 class="cond">${esc(s.t)}</h2><p>${esc(s.a)}</p>${prog().replace(/<div class="pt">.*$/, '')}</div></div>`;
}

// ---------- C: the crate ----------
function cRow(acts) {
  const s = S.cur, up = upcoming(), nq = S.queue.length, last = S.hist[S.hist.length - 1];
  const cx = k => k === 0 ? 0 : k > 0 ? 560 + (k - 1) * 450 : -560;
  const w = wide(s.t), size = w <= 15 ? 78 : w <= 22 ? 58 : 46;
  const fs = S.f === 0 ? s : S.f < 0 ? last.s : up[S.f - 1].s;
  let h = '';
  if (last) h += `<div class="c-it old ${S.f === -1 ? 'f' : ''}" style="left:${cx(-1)}px">${cover(last.s)}<div class="tag">Before</div><div class="cap"><b class="cut">${esc(last.s.t)}</b><span class="cut">${esc(last.s.a)}</span></div></div>`;
  h += `<div class="c-it big ${S.f === 0 ? 'f' : ''}" style="left:0">${cover(s)}<div class="cap"><h1 class="cond" style="font-size:${size}px"><span class="cut">${esc(s.t)}</span>${S.playing ? I.bars.replace('class="i bars"', 'class="i bars" style="font-size:.5em"') : ''}</h1><p class="cut">${esc(s.a)}</p>${prog()}</div></div>`;
  up.slice(0, 9).forEach((u, k) => {
    const tag = k === 0 && u.q ? `Queue · ${songs(nq)}` : k === nq ? `${esc(PL().name)} · ${u.i + 1} of ${PL().songs.length}` : '';
    h += `<div class="c-it ${S.f === k + 1 ? 'f' : ''}" style="left:${cx(k + 1)}px">${cover(u.s)}${tag ? `<div class="tag">${tag}</div>` : ''}<div class="cap"><b class="cut">${esc(u.s.t)}</b><span class="cut">${esc(u.s.a)}</span></div></div>`;
  });
  const A = S.f === 0 ? ['Give it a heart', 'Add to a playlist', 'Shuffle the rest'] : ['Play next', 'Add to queue', 'Give it a heart', 'Add to a playlist'];
  const fl = fromLine();
  return `<div class="view room C ${S.bare ? 'bare' : ''}" style="${room(s)}">
    ${acts ? `<div class="c-acts">${A.map((a, i) => `<div class="${S.af === i ? 'f' : ''}">${esc(a)}</div>`).join('')}</div>`
      : `<div class="c-top"><b>${esc(fl[1])}</b>${fl[2]}<span style="opacity:.85">· ${sound(s.f)}</span><div class="hint"><span>${I.up} For this song</span><span>${I.down} Playlists</span></div></div>`}
    <div class="c-rail" style="transform:translate(${-cx(S.f)}px,${acts ? 56 : 0}px)">${h}</div>${menuHtml()}</div>`;
}
function cLists() {
  const s = S.cur;
  const items = TV.playlists.map((p, i) => `<div class="c-pi ${S.pf === i ? 'f' : ''}" style="left:${i * 520}px">${mosaic(p)}<h3 class="cond">${esc(p.name)}${i === S.pl ? ' ' + I.bars.replace('class="i bars"', 'class="i bars" style="font-size:.6em"') : ''}</h3><span>${songs(p.songs.length)} · ${total(p.songs)}</span></div>`).join('');
  return `<div class="view room C" style="${room(s)}"><div class="c-mini">${cover(s)}<div><b class="cond">${esc(s.t)}</b><span>${esc(s.a)}</span></div></div>
    <div class="c-top" style="left:auto;top:96px"><div class="hint"><span>${I.up} Back to the songs</span></div></div>
    <div class="c-plh">Playlists</div>
    <div class="c-pl" style="transform:translateX(${-Math.max(0, S.pf - 2) * 520}px)">${items}</div></div>`;
}

// ---------- the resting picture, and signing in ----------
function rest() {
  const s = S.cur, n = upcoming()[0];
  return `<div class="view rest ${S.c}" style="${S.c === 'b' ? '--bg:#0a0a09;--ink:rgba(233,230,223,.82);--ink2:rgba(233,230,223,.5);--ink3:rgba(233,230,223,.32);--acc:#d8743c' : room(s, true)}">
    <div class="grp">${cover(s)}<h2 class="cond">${esc(s.t)}</h2><p>${esc(s.a)}</p>${n ? `<div class="nx cut">Next: ${esc(n.s.t)}</div>` : ''}</div></div>`;
}
function qr() {
  const n = 29; let x = 20261230; const r = () => (x = (x * 1103515245 + 12345) % 2147483648) / 2147483648;
  const m = Array.from({ length: n }, () => Array.from({ length: n }, () => r() > .52));
  const eye = (ox, oy) => { for (let y = -1; y < 8; y++) for (let x2 = -1; x2 < 8; x2++) { const X = ox + x2, Y = oy + y; if (X < 0 || Y < 0 || X >= n || Y >= n) continue; const e = Math.max(Math.abs(x2 - 3), Math.abs(y - 3)); m[Y][X] = e === 3 || e <= 1; } };
  eye(0, 0); eye(n - 7, 0); eye(0, n - 7);
  let d = ''; m.forEach((row, y) => row.forEach((v, x2) => { if (v) d += `M${x2} ${y}h1v1h-1z`; }));
  return `<svg viewBox="0 0 ${n} ${n}" shape-rendering="crispEdges" aria-label="A drawn stand-in for a code"><path d="${d}" fill="#111"/></svg>`;
}
function signin() {
  return `<div class="view si"><h1 class="cond">Sign in with<br>your iPhone</h1>
    <ol><li>Open needle on an iPhone that's signed in.<small>It has to be on the same Wi-Fi as this Apple TV.</small></li>
    <li>Point its camera at the code.<small>Or go to Settings, Sign in an Apple TV, and enter the number.</small></li>
    <li>Say yes on the iPhone.<small>It hands over the server's address and a key for this Apple TV. The password stays on the phone.</small></li></ol>
    <div class="code"><div class="qr">${qr()}</div><div class="num cond tn">4729</div><div class="numl">Good for ten minutes</div></div>
    <div class="btn f">Type it in instead</div></div>`;
}
function signin2() {
  const F = [['Server', 'music.example.com', 0], ['Name', '<i>Your name on the server</i>', 1], ['Password', '<i>Not shown while you enter it</i>', 1]];
  return `<div class="view si"><h1 class="cond">Your server</h1>
    <div style="margin-top:56px">${F.map((f, i) => `<div class="fld ${S.sf === i ? 'f' : ''}"><small>${f[0]}</small><span>${f[1]}</span></div>`).join('')}
    <div class="fld ${S.sf === 3 ? 'f' : ''}" style="width:auto;display:inline-flex;font-weight:600">Sign in</div></div>
    <div class="help"><b>Type on your iPhone</b>A field here brings a keyboard up on an iPhone nearby, if it's signed in to the same Apple Account.<b>Or say it</b>Hold the Siri button and speak. Letters can be spelled out one by one.<b>Or use the remote</b>The keyboard on screen works too, slowly.</div></div>`;
}

// ---------- drawing ----------
const stage = document.getElementById('stage');
function html() {
  const v = S.view, c = S.c;
  if (v === 'signin') return signin();
  if (v === 'signin2') return signin2();
  if (v === 'rest') return rest();
  if (c === 'a') return v === 'queue' ? aQueue() : v === 'lists' ? aLists() : v === 'search' ? aSearch() : aPlayer();
  if (c === 'b') return v === 'lists' ? bLists() : v === 'sleeve' ? bSleeve() : bList();
  return v === 'lists' ? cLists() : cRow(v === 'acts');
}
function render() {
  stage.className = `stage ${S.theme === 'dark' ? 'dk' : 'lt'} ${S.enter ? 'in-' + S.enter : ''}`;
  S.enter = '';
  stage.innerHTML = html() + (S.note ? `<div class="note">${esc(S.note)}</div>` : '')
    + (S.home ? `<div class="home"><b>The Home Screen</b><span>Back at the top closes needle. The music plays on.</span><div class="mini">${S.playing ? I.bars : I.pause}<span>${esc(S.cur.t)} · ${esc(S.cur.a)}</span></div><span style="font-size:26px;margin-top:30px">Press anything to open needle again</span></div>` : '');
  chrome();
}
function tick() {
  const w = stage.querySelectorAll('[data-w]'), e = stage.querySelectorAll('[data-e]'), r = stage.querySelectorAll('[data-r]');
  w.forEach(x => x.style.width = (S.t / S.cur.s * 100).toFixed(2) + '%'); e.forEach(x => x.textContent = mmss(S.t)); r.forEach(x => x.textContent = '-' + mmss(S.cur.s - S.t));
}

// ---------- the remote ----------
let last = Date.now();
function go(view, dir) { S.view = view; S.enter = dir || ''; S.menu = null; }
function leave() { S.home = true; }
function act(k) {
  last = Date.now();
  if (S.home) { S.home = false; return; }
  if (S.view === 'rest') { if (k === 'pp') { S.playing = !S.playing; return; } S.view = S.from; S.bare = false; return; }
  S.bare = false;
  if (k === 'pp') { S.playing = !S.playing; return; }
  if (S.menu) {
    const n = S.menu.items.length;
    if (k === 'up') S.mf = Math.max(0, S.mf - 1); else if (k === 'down') S.mf = Math.min(n - 1, S.mf + 1);
    else if (k === 'select') { const f = S.menu.items[S.mf][1]; S.menu = null; f(); } else if (k === 'back') S.menu = null;
    return;
  }
  if (S.view === 'signin') { if (k === 'select') { go('signin2', 'right'); S.sf = 1; } else if (k === 'back') leave(); return; }
  if (S.view === 'signin2') {
    if (k === 'up') S.sf = Math.max(0, S.sf - 1); else if (k === 'down') S.sf = Math.min(3, S.sf + 1);
    else if (k === 'back') go('signin', 'left'); else if (k === 'select' && S.sf === 3) { go('player', ''); S.playing = false; }
    else if (k === 'select') say('The keyboard comes up, here and on the iPhone');
    return;
  }
  ({ a: actA, b: actB, c: actC })[S.c](k);
}
function listKeys(k, back) { // the playlists page of A and B
  const n = TV.playlists.length;
  if (k === 'up') S.pf = Math.max(0, S.pf - 1); else if (k === 'down') S.pf = Math.min(n, S.pf + 1);
  else if (k === 'back') back();
  else if (k === 'select') { if (S.pf === 0) { if (S.c === 'a') { go('search', 'right'); S.sf = 0; } else say('Search listens. Say a song, an artist or a playlist'); } else { playList(S.pf - 1); back(); } }
  else if (k === 'hold' && S.pf > 0) openMenu(null, S.pf - 1);
}
function actA(k) {
  const up = upcoming();
  if (S.view === 'player' && S.vo) {
    if (k === 'left') S.vf = Math.max(0, S.vf - 1); else if (k === 'right') S.vf = Math.min(5, S.vf + 1);
    else if (k === 'back') leave();
    else if (k === 'select') [prev, () => { S.playing = !S.playing; }, next, () => say('In Favorites, and starred on the server'), () => { go('queue', 'up'); S.f = 0; }, () => { go('lists', 'down'); S.pf = S.pl + 1; }][S.vf]();
    return;
  }
  if (S.view === 'player') {
    if (k === 'left') prev(); else if (k === 'right') next();
    else if (k === 'up') { go('lists', 'down'); S.pf = S.pl + 1; }
    else if (k === 'down') { go('queue', 'up'); S.f = 0; }
    else if (k === 'select') S.playing = !S.playing;
    else if (k === 'hold') openMenu(S.cur, 'now');
    else if (k === 'back') leave();
    if ('leftrightselect'.includes(k)) flash(k);
  } else if (S.view === 'queue') {
    if (k === 'up') { if (S.f === 0) go('player', 'down'); else S.f--; } else if (k === 'down') S.f = Math.min(up.length - 1, S.f + 1);
    else if (k === 'select') { playUpcoming(S.f); S.f = Math.min(S.f, upcoming().length - 1); }
    else if (k === 'hold') openMenu(up[S.f].s, 'up');
    else if (k === 'back' || k === 'left') go('player', 'down');
  } else if (S.view === 'lists') {
    if (k === 'down' && S.pf === TV.playlists.length) return go('player', 'up');
    listKeys(k, () => go('player', 'up'));
  } else if (S.view === 'search') {
    if (k === 'up') S.sf = Math.max(0, S.sf - 1); else if (k === 'down') S.sf = Math.min(HITS.length - 1, S.sf + 1);
    else if (k === 'select') { start(HITS[S.sf], true); S.playing = true; go('player', ''); say('Plays now. The playlist goes on afterwards'); }
    else if (k === 'hold') openMenu(HITS[S.sf], 'up');
    else if (k === 'back') go('lists', 'left');
  }
}
function actB(k) {
  const up = upcoming();
  if (S.view === 'player') {
    if (k === 'up') S.f = Math.max(0, S.f - 1); else if (k === 'down') S.f = Math.min(up.length, S.f + 1);
    else if (k === 'left') { go('lists', 'left'); S.pf = S.pl + 1; }
    else if (k === 'right') go('sleeve', 'right');
    else if (k === 'select') { if (S.f === 0) S.playing = !S.playing; else { playUpcoming(S.f - 1); S.f = 0; } }
    else if (k === 'hold') S.f === 0 ? openMenu(S.cur, 'now') : openMenu(up[S.f - 1].s, 'up');
    else if (k === 'back') { if (S.f !== 0) S.f = 0; else leave(); }
  } else if (S.view === 'lists') {
    if (k === 'right') return go('player', 'right');
    listKeys(k, () => { go('player', 'right'); S.f = 0; });
  } else if (S.view === 'sleeve') {
    if (k === 'left' || k === 'back') go('player', 'left'); else if (k === 'select') S.playing = !S.playing;
  }
}
function actC(k) {
  const up = upcoming(), min = S.hist.length ? -1 : 0;
  if (S.view === 'player') {
    if (k === 'left') S.f = Math.max(min, S.f - 1); else if (k === 'right') S.f = Math.min(Math.min(9, up.length), S.f + 1);
    else if (k === 'up') { S.view = 'acts'; S.af = 0; }
    else if (k === 'down') { go('lists', 'up'); S.pf = S.pl; }
    else if (k === 'select') { if (S.f === 0) S.playing = !S.playing; else if (S.f < 0) { S.t = 0; prev(); S.f = 0; } else { playUpcoming(S.f - 1); S.f = 0; } }
    else if (k === 'back') { if (S.f !== 0) S.f = 0; else leave(); }
  } else if (S.view === 'acts') {
    const n = S.f === 0 ? 3 : 4, song = S.f === 0 ? S.cur : S.f < 0 ? S.hist[S.hist.length - 1].s : up[S.f - 1].s;
    if (k === 'left') S.af = Math.max(0, S.af - 1); else if (k === 'right') S.af = Math.min(n - 1, S.af + 1);
    else if (k === 'down' || k === 'back') S.view = 'player';
    else if (k === 'select') {
      const name = (S.f === 0 ? ['heart', 'list', 'shuffle'] : ['next', 'queue', 'heart', 'list'])[S.af];
      if (name === 'heart') say('In Favorites, and starred on the server'); else if (name === 'list') say('Added to Sunday Morning, Slowly as number 9');
      else if (name === 'shuffle') say('The rest is shuffled. The queue stays as it is');
      else { moveToQueue(song, name === 'next'); if (S.f > 0 && !up[S.f - 1].q) { /* a playlist song moves into the queue */ } say(name === 'next' ? 'Plays next' : 'Added to the queue'); S.f = name === 'next' ? 1 : S.queue.length; }
      S.view = 'player';
    }
  } else if (S.view === 'lists') {
    if (k === 'left') S.pf = Math.max(0, S.pf - 1); else if (k === 'right') S.pf = Math.min(TV.playlists.length - 1, S.pf + 1);
    else if (k === 'up' || k === 'back') go('player', 'down');
    else if (k === 'select') { playList(S.pf); S.f = 0; go('player', 'down'); }
  }
}
function flash(k) { S.flash = k; clearTimeout(flash.h); flash.h = setTimeout(() => { S.flash = ''; render(); }, 220); }

// Return held for half a second is the long press. Left and right held wind through the song (A).
const down = {}; let held = false, wound = false;
const KEY = { ArrowUp: 'up', ArrowDown: 'down', ArrowLeft: 'left', ArrowRight: 'right', Enter: 'select', Escape: 'back', ' ': 'pp' };
const windable = () => S.c === 'a' && S.view === 'player' && !S.menu && !S.home && !S.vo;
function wind(k) { S.bare = false; last = Date.now(); S.t = Math.max(0, Math.min(S.cur.s - 1, S.t + (k === 'right' ? 4 : -4))); S.flash = k; render(); }
addEventListener('keydown', e => {
  if (e.metaKey || e.ctrlKey || e.altKey) return;
  if ('123'.includes(e.key)) { setConcept('abc'['123'.indexOf(e.key)]); return; }
  if (e.key === 't') { S.theme = S.theme === 'dark' ? 'light' : 'dark'; render(); return; }
  if (e.key === 'f') { document.body.classList.toggle('far'); fit(); render(); return; }
  const k = KEY[e.key]; if (!k) return;
  e.preventDefault();
  const w = windable() && (k === 'left' || k === 'right');
  if (e.repeat) { if (w) { wound = true; wind(k); } return; }
  if (k === 'select') { held = false; clearTimeout(down.h); down.h = setTimeout(() => { held = true; act('hold'); render(); }, 520); return; }
  if (w) { wound = false; return; }
  act(k); render();
});
addEventListener('keyup', e => {
  const k = KEY[e.key]; if (!k) return;
  if (k === 'select') { clearTimeout(down.h); if (!held) { act('select'); render(); } return; }
  if ((k === 'left' || k === 'right') && windable()) { if (wound) { wound = false; S.flash = ''; render(); } else { act(k); render(); } }
});

// The remote drawn under the stage, for a phone or a pane without a keyboard. Holding works as on the real one.
const remote = document.getElementById('remote'); let rp = null;
function release(doIt) {
  if (!rp) return; clearTimeout(rp.h); clearInterval(rp.i); const r = rp; rp = null;
  if (r.done) { S.flash = ''; render(); } else if (doIt) { act(r.k); render(); }
}
if (remote) {
  remote.addEventListener('pointerdown', e => {
    const b = e.target.closest('[data-k]'); if (!b) return; e.preventDefault();
    const k = b.dataset.k; rp = { k, done: false };
    if (k === 'select') rp.h = setTimeout(() => { rp.done = true; act('hold'); render(); }, 520);
    else if (k === 'left' || k === 'right') rp.h = setTimeout(() => { if (!windable()) return; rp.done = true; rp.i = setInterval(() => wind(k), 110); }, 450);
  });
  remote.addEventListener('pointerup', () => release(true));
  remote.addEventListener('pointercancel', () => release(false));
  remote.addEventListener('pointerleave', () => release(false));
  remote.addEventListener('contextmenu', e => e.preventDefault());
}

// ---------- time ----------
if (!SHOT) setInterval(() => {
  if (S.playing && !S.home) { S.t++; if (S.t >= S.cur.s) { next(); render(); } else tick(); }
  else if (S.playing) { S.t++; if (S.t >= S.cur.s) next(); }
  const idle = Date.now() - last;
  if (S.view === 'player' && !S.menu && !S.bare && !S.vo && S.playing && idle > 5000) { S.bare = true; render(); }
  if ((S.view === 'player' || S.view === 'sleeve') && S.bare && S.playing && idle > 25000) { S.from = S.view; S.view = 'rest'; render(); }
}, 1000);

// ---------- the page around the stage ----------
const STATES = {
  a: [['open', 'Opening'], ['player', 'Player'], ['bare', 'Remote at rest'], ['queue', 'What\'s next'], ['lists', 'Playlists'], ['search', 'Search'], ['menu', 'Held press'], ['vo', 'With VoiceOver'], ['rest', 'Resting picture'], ['signin', 'Sign in'], ['signin2', 'Sign in, typed']],
  b: [['open', 'Opening'], ['player', 'Player'], ['bare', 'Remote at rest'], ['queue', 'What\'s next'], ['lists', 'Playlists'], ['sleeve', 'Sleeve'], ['menu', 'Held press'], ['rest', 'Resting picture'], ['signin', 'Sign in'], ['signin2', 'Sign in, typed']],
  c: [['open', 'Opening'], ['player', 'Player'], ['bare', 'Remote at rest'], ['queue', 'What\'s next'], ['acts', 'For this song'], ['lists', 'Playlists'], ['rest', 'Resting picture'], ['signin', 'Sign in'], ['signin2', 'Sign in, typed']],
};
let shown = 'open';
function setState(name) {
  shown = name; last = Date.now();
  Object.assign(S, { view: 'player', bare: false, menu: null, home: false, note: '', f: 0, playing: true, from: 'player', vo: name === 'vo', vf: 1 });
  if (name === 'open') S.playing = false;
  else if (name === 'bare') S.bare = true;
  else if (name === 'queue') { if (S.c === 'a') { S.view = 'queue'; S.f = 1; } else S.f = S.c === 'b' ? 2 : 2; }
  else if (name === 'lists') { S.view = 'lists'; S.pf = S.c === 'c' ? 1 : 2; }
  else if (name === 'search') { S.view = 'search'; S.sf = 1; }
  else if (name === 'sleeve') S.view = 'sleeve';
  else if (name === 'acts') { S.view = 'acts'; S.f = 2; S.af = 0; }
  else if (name === 'menu') { if (S.c === 'a') openMenu(S.cur, 'now'); else { S.f = 2; openMenu(upcoming()[1].s, 'up'); } }
  else if (name === 'rest') { S.view = 'rest'; S.bare = true; }
  else if (name === 'signin') S.view = 'signin';
  else if (name === 'signin2') { S.view = 'signin2'; S.sf = 1; S.playing = false; }
  render();
}
function setConcept(c) { S.c = c; setState('open'); }
function chrome() {
  if (SHOT) return;
  document.querySelectorAll('[data-c]').forEach(b => b.classList.toggle('on', b.dataset.c === S.c));
  document.querySelectorAll('[data-th]').forEach(b => b.classList.toggle('on', b.dataset.th === S.theme));
  const st = document.getElementById('states');
  if (st.dataset.c !== S.c) { st.dataset.c = S.c; st.innerHTML = '<span class="l">Screen</span>' + STATES[S.c].map(s => `<button data-s="${s[0]}">${s[1]}</button>`).join(''); }
  st.querySelectorAll('[data-s]').forEach(b => b.classList.toggle('on', b.dataset.s === shown));
  document.querySelectorAll('[data-n]').forEach(n => n.hidden = n.dataset.n !== S.c);
  document.getElementById('far').classList.toggle('on', document.body.classList.contains('far'));
  try { if (location.hash !== '#' + S.c + '-' + shown) history.replaceState(null, '', '#' + S.c + '-' + shown); } catch (e) { /* a sandboxed frame may refuse; the page works without */ }
}
function fit() {
  if (SHOT) { stage.style.transform = `scale(${+Q.get('scale') || 1})`; return; }
  const wrap = document.getElementById('wrap'), room = document.getElementById('frame').clientWidth;
  const w = document.body.classList.contains('far') ? Math.min(960, room) : Math.min(room, 1920, Math.max(320, (innerHeight - 24) * 16 / 9));
  const k = w / 1920; stage.style.transform = `scale(${k})`; wrap.style.width = w + 'px'; wrap.style.height = 1080 * k + 'px';
}
addEventListener('resize', fit);
document.addEventListener('click', e => {
  const b = e.target.closest('button'); if (!b || b.dataset.k) return;
  if (b.dataset.c) setConcept(b.dataset.c); else if (b.dataset.s) setState(b.dataset.s);
  else if (b.dataset.th) { S.theme = b.dataset.th; render(); } else if (b.id === 'far') { document.body.classList.toggle('far'); fit(); render(); }
  b.blur();
});
stage.tabIndex = 0; stage.setAttribute('aria-label', 'The Apple TV screen. Arrow keys, Return, Escape and Space are the remote.');
stage.addEventListener('pointerdown', () => stage.focus({ preventScroll: true }));

// ---------- start ----------
if (SHOT) document.body.classList.add('shot');
(() => { // can the system font be narrowed here? If not, another condensed bold stands in.
  const a = document.createElement('span'); a.textContent = 'Salt Year Hamburg';
  a.style.cssText = 'position:absolute;visibility:hidden;white-space:nowrap;font:760 100px system-ui,-apple-system,sans-serif';
  document.body.appendChild(a); const w0 = a.getBoundingClientRect().width;
  a.style.fontStretch = '62%'; a.style.fontVariationSettings = '"wdth" 62'; const w1 = a.getBoundingClientRect().width; a.remove();
  if (!(w1 < w0 * .92)) document.documentElement.classList.add('no-wdth');
})();
if (!Q.get('theme')) {
  const t = document.documentElement.dataset.theme;
  S.theme = t === 'light' || t === 'dark' ? t : (window.matchMedia && matchMedia('(prefers-color-scheme: light)').matches ? 'light' : 'dark');
}
function fromHash() { const m = /^#([abc])-([a-z0-9]+)$/.exec(location.hash); if (!m || !STATES[m[1]].some(s => s[0] === m[2])) return false; S.c = m[1]; setState(m[2]); return true; }
addEventListener('hashchange', fromHash);
if (Q.has('pl')) { S.pl = +Q.get('pl'); S.pos = +Q.get('pos') || 0; S.cur = PL().songs[S.pos]; }
for (let i = +Q.get('skip') || 0; i > 0; i--) next();
fit();
if (Q.has('v') || !fromHash()) setState(Q.get('v') || 'open');
(Q.get('do') || '').split(',').filter(Boolean).forEach(k => act(k)); if (Q.has('do')) { S.flash = ''; render(); }
