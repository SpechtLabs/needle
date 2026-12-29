'use strict'
// One small player, drawn on four devices. Nothing here is the app's code; it's for trying the design.
const $ = (sel, root = document) => root.querySelector(sel)
const esc = text => String(text).replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c])
const ic = name => `<svg class="ic" aria-hidden="true"><use href="#i-${name}"/></svg>`
const mmss = s => { s = Math.max(0, Math.floor(s)); if (s >= 6000) return Math.floor(s / 3600) + ':' + String(Math.floor(s % 3600 / 60)).padStart(2, '0') + ':' + String(s % 60).padStart(2, '0'); return Math.floor(s / 60) + ':' + String(s % 60).padStart(2, '0') }
const long = s => { const m = Math.round(s / 60); return m < 60 ? `${m} minutes` : `${Math.floor(m / 60)} h${m % 60 ? ` ${m % 60} min` : ''}` }
const plural = (n, word) => `${n} ${word}${n === 1 ? '' : 's'}`

const albums = DATA.albums
for (const a of albums) {
  a.songs = a.discs.flatMap((disc, d) => disc.tracks.map((t, i) => ({ ...t, album: a, disc: d, no: i + 1 })))
  a.songs.forEach((song, i) => song.i = i)
  a.total = a.songs.reduce((sum, s) => sum + s.s, 0)
}
const byId = id => albums.find(a => a.id === id) ?? albums[0]
const q = new URLSearchParams(location.search)

// What needle remembers about earlier listening, invented like the music.
const heard = {
  'salt-year': ['Sunday', 4, 72], 'blue-hour-ledger-remastered': ['yesterday', null], 'slack-water': ['Saturday', 7, 40],
  'album-21': ['Friday', null], 'the-complete-allotment-tapes-1978-1986': ['Thursday', 14, 61], 'paper-boats-in-the-gutter': ['Thursday', null],
  'live-at-the-corn-exchange': ['last week', 3, 130], 'dimanche-sous-la-pluie': ['last week', null],
}
const neglected = ['pocket-weather', 'hedgerow-hymns', 'fernweh-im-treppenhaus', 'winter-timetable', 'cartas-desde-el-anden', 'furnace-songs']
const kept = new Set(['salt-year', 'low-sun-motel', 'live-at-the-corn-exchange'])
const here = new Set(['blue-hour-ledger-remastered', 'slack-water', 'album-21', 'paper-boats-in-the-gutter', 'dimanche-sous-la-pluie', 'borrowed-umbrella'])
const arriving = { 'the-complete-allotment-tapes-1978-1986': 17 }

const S = {
  dev: q.get('dev') ?? 'phone', theme: q.get('theme') ?? 'light', text: q.get('text') ?? 'normal', sit: q.get('sit') ?? 'home',
  tab: 'lately', stack: [], np: false, over: null, queueShown: true, playing: true, undo: null, opened: null, find: '', table: false,
  queue: [], earlier: [],
}
const item = (kind, title, songs, album = null, at = 0, pos = 0) => ({ kind, title, songs, album, at, pos })
const ofAlbum = (a, at = 0, pos = 0) => item('album', a.title, a.songs, a, at, pos)
function shuffled(songs, seed = 7) { const out = [...songs]; for (let i = out.length - 1; i > 0; i--) { seed = (seed * 16807) % 2147483647; const j = seed % (i + 1); [out[i], out[j]] = [out[j], out[i]] } return out }
const playlistSongs = list => list.songs.map(({ album, track }) => { const a = albums.find(x => x.key === album || x.title === album); return a?.songs[Math.min(track, a.songs.length) - 1] }).filter(Boolean)

const cur = () => S.queue[0] ?? null
const song = () => cur()?.songs[cur().at] ?? null
const mobile = () => S.dev === 'phone' || S.dev === 'pad'
const device = () => S.dev === 'phone' ? 'iPhone' : S.dev === 'pad' ? 'iPad' : 'Mac'
const offline = () => S.sit === 'offline'
const state = a => kept.has(a.id) ? 'kept' : a.id in arriving ? 'arriving' : here.has(a.id) ? 'here' : 'away'
const has = s => { const st = state(s.album); return st === 'kept' || st === 'here' || (st === 'arriving' && s.i < arriving[s.album.id]) }
const can = s => !offline() || has(s)
const quality = a => a.format === 'FLAC' ? `FLAC, ${a.bits} bit, ${a.rate} kHz` : a.format === 'MP3' ? 'MP3, 320 kbit/s' : 'Opus, 160 kbit/s'
const where = a => ({ kept: `Kept on this ${device()}`, here: `On this ${device()}`, arriving: offline() ? `${arriving[a.id]} of ${a.songs.length} songs on this ${device()}` : `Arriving on this ${device()}, ${arriving[a.id]} of ${a.songs.length}`, away: offline() ? 'Only on the server' : '' })[state(a)]

// ---------- the strip ----------
/** Songs drawn to scale. opts: needle (position in song at), notch, labels, seek (what a drag moves), scale (longest record in the list, seconds) */
function strip(songs, o = {}) {
  const bands = songs.map((s, i) => {
    const on = o.at === i, mark = on && o.pos != null ? `<i class="${o.notch ? 'ntc' : 'ndl'}" style="--p:${o.pos / s.s}"></i>` : ''
    return `<div class="bd${on && !o.notch ? ' c' : ''}${can(s) ? '' : ' off'}" style="flex:${s.s} 1 0">${o.labels ? `<span><i>${esc(s.t)}</i></span>` : ''}${mark}</div>`
  }).join('')
  const total = songs.reduce((n, s) => n + s.s, 0)
  const width = o.scale ? Math.min(100, Math.max(5, total / o.scale * 100)) : 100
  return `<div class="strip${songs[0]?.album.gapless && o.whole !== false ? ' gapless' : ''}${songs.length > 24 ? ' many' : ''} ${o.cls ?? ''}" style="width:${width}%"${o.seek ? ` data-seek="${o.seek}" role="slider" tabindex="0" aria-label="${esc(o.aria ?? 'Place in the record')}" aria-valuetext="${esc(o.value ?? '')}"` : ' aria-hidden="true"'}>${bands}</div>`
}
const pic = (a, tiny) => a?.cover ? `<img class="cv" alt="" draggable="false" src="covers/${encodeURIComponent(a.cover)}">` : `<div class="nocv${tiny ? ' tiny' : ''}"><span>${esc(a?.title ?? '')}</span></div>`
function itemPic(it, tiny) { return pic(it.album ?? it.songs[it.at].album, tiny) }
const elapsed = it => it.songs.slice(0, it.at).reduce((n, s) => n + s.s, 0) + it.pos
const totalOf = it => it.songs.reduce((n, s) => n + s.s, 0)
const isLong = text => text.length > 34

// Where this record's needle or notch stands: playing now, waiting in the queue, or from another day.
function markOf(a) {
  const it = S.queue.find(x => x.album === a)
  if (it) return it === cur() || it.at || it.pos ? { at: it.at, pos: it.pos, notch: it !== cur(), waiting: it !== cur() } : null
  const h = heard[a.id]
  return S.sit !== 'first' && h && h[1] != null ? { at: h[1], pos: h[2], notch: true, day: h[0] } : null
}
function whenLine(a) {
  if (cur()?.album === a) return `<span class="now">${S.playing ? 'Playing' : 'Paused'}</span>, ${esc(song().t)}`
  const m = markOf(a), h = heard[a.id]
  if (m?.waiting) return `Waiting in ${esc(a.songs[m.at].t)}`
  if (m) return `Stopped in ${esc(a.songs[m.at].t)}, ${h[0]}`
  return h ? `Heard ${h[0]}` : `Here since ${new Date(a.added).getFullYear()}`
}
const sm = (text, cls = '') => `<p class="sm ${cls}">${text}</p>`

// ---------- screens ----------
function row(a, scale) {
  const m = markOf(a)
  return `<button class="rec" data-go="album:${a.id}"><div class="pic">${pic(a, true)}</div><div class="tx"><div class="one" style="font-weight:600">${esc(a.title)}</div><div class="sm one">${esc(a.artist)}</div><div class="sr">${strip(a.songs, { at: m?.at, pos: m?.pos, notch: m?.notch, scale })}</div><div class="sm one">${whenLine(a)}</div></div></button>`
}
const tile = a => `<button data-go="album:${a.id}">${pic(a)}<div class="lab"><b class="two">${esc(a.title)}</b><span class="sm one" style="display:block">${esc(a.artist)}</span>${a.version ? `<span class="sm one" style="display:block">${esc(a.version)}</span>` : ''}</div></button>`
const sitNote = () => offline() ? `<div class="note sm"><b style="color:var(--ink)">The server can't be reached.</b> What's on this ${device()} plays, the rest is grey. needle keeps trying.</div>` : ''

function lately() {
  if (S.sit === 'first') {
    return `<h1 class="scr">Lately</h1>${sm(`Nothing yet. Records you play stay here with a mark where you stopped, newest on top.`)}<div class="acts" style="justify-content:flex-start"><button class="bt pri" data-do="surprise">${ic('play')}Play something</button><button class="bt" data-tab="albums">All albums</button></div><h2 class="sec">New on the server</h2>${sm('The records added last.')}<div class="grid">${[...albums].sort((x, y) => y.added.localeCompare(x.added)).slice(0, 6).map(tile).join('')}</div>`
  }
  const list = [...new Set([cur()?.album, ...Object.keys(heard).map(byId)].filter(Boolean))]
  const scale = Math.max(...list.map(a => Math.min(a.total, 3000)))
  const top = list[0], m = markOf(top)
  const first = `<button class="first" data-go="album:${top.id}">${pic(top)}<div class="sr">${strip(top.songs, { at: m?.at, pos: m?.pos, notch: m?.notch })}</div><div style="font-weight:650;font-size:1.18em">${esc(top.title)}</div><div class="art">${esc(top.artist)}</div>${sm(whenLine(top))}</button>`
  const rest = `<div>${list.slice(1).map(a => row(a, scale)).join('')}</div>`
  const waiting = neglected.map(byId).filter(a => can(a.songs[0]))
  const old = !waiting.length ? '' : `<h2 class="sec">Not heard for a long time</h2>${sm('These have waited longest.')}<div class="acts" style="margin:12px 0 0;justify-content:flex-start"><button class="bt" style="flex:none" data-do="surprise">${ic('play')}Play one of these</button></div><div class="${mobile() ? 'shelf' : 'grid'}" style="${mobile() ? '' : 'margin-top:18px'}">${neglected.map(byId).filter(a => can(a.songs[0])).slice(0, S.dev === 'mac' || S.dev === 'pad' ? 4 : 6).map(tile).join('')}</div>`
  const wide = S.dev !== 'phone' && S.dev !== 'narrow'
  return `<h1 class="scr">Lately</h1>${sitNote()}${wide ? `<div style="display:grid;grid-template-columns:minmax(0,1fr) minmax(0,1.25fr);gap:34px;align-items:start"><div>${first}${old}</div><div style="margin-top:-12px">${rest}</div></div>` : first + `<div style="margin-top:14px">${rest}</div>` + old}`
}
function table() {
  return `<div class="row sm"><span class="g">Album</span><span style="width:190px">Artist</span><span style="width:46px">Year</span><span style="width:150px">Length, to scale</span></div>` + albums.map(a => { const m = markOf(a); return `<button class="row${can(a.songs[0]) ? '' : ' off'}" data-go="album:${a.id}"><span class="g one">${esc(a.title)}${a.version ? ` <span class="sm">${esc(a.version)}</span>` : ''}</span><span class="one sm" style="width:190px">${esc(a.artist)}</span><span class="num sm" style="width:46px">${a.year ?? ''}</span><span class="sr" style="width:150px">${strip(a.songs, { at: m?.at, pos: m?.pos, notch: m?.notch, scale: 2600 })}</span></button>` }).join('')
}
const albumsPage = () => `<div style="display:flex;justify-content:space-between;align-items:baseline"><h1 class="scr">Albums</h1>${mobile() ? '' : `<button class="lk sm" data-do="table">${S.table ? 'Show covers' : 'Show as a table'}</button>`}</div>${sitNote()}${S.table && !mobile() ? table() : `<div class="grid">${albums.map(tile).join('')}</div>`}`
function artistsPage() {
  const names = [...new Set(albums.map(a => a.artist))].sort((a, b) => a.localeCompare(b))
  return `<h1 class="scr">Artists</h1>${sitNote()}${names.map(n => { const own = albums.filter(a => a.artist === n); return `<button class="row" data-go="artist:${esc(n)}"><span class="g">${esc(n)}</span><span class="sm num">${plural(own.length, 'album')}</span></button>` }).join('')}`
}
function artistPage(name) {
  const own = albums.filter(a => a.artist === name), guest = albums.filter(a => a.artist !== name && a.songs.some(s => s.a === name))
  return `<h1 class="ttl" style="margin-bottom:6px">${esc(name)}</h1>${sm(plural(own.length, 'album') + ', ' + plural(own.reduce((n, a) => n + a.songs.length, 0), 'song'))}<div class="acts" style="justify-content:flex-start"><button class="bt" data-do="shuffleArtist:${esc(name)}">${ic('shuffle')}Shuffle</button></div><div class="grid">${own.map(tile).join('')}</div>${guest.length ? `<h2 class="sec">Also on</h2><div class="grid" style="margin-top:12px">${guest.map(tile).join('')}</div>` : ''}`
}
function playlistsPage() {
  return `<h1 class="scr">Playlists</h1>${sitNote()}${DATA.playlists.map((l, i) => { const s = playlistSongs(l); return `<button class="rec" data-go="playlist:${i}"><div class="tx"><div style="font-weight:600">${esc(l.name)}</div><div class="sr">${strip(s, { whole: false, scale: 3000 })}</div><div class="sm">${plural(l.songs.length, 'song')}, ${long(s.reduce((n, x) => n + x.s, 0))}</div></div></button>` }).join('')}<p class="sm" style="margin-top:18px">Playlists come from the server. needle doesn't change them.</p>`
}
function songRow(s, i, o = {}) {
  const on = o.it && cur() === o.it && cur().at === i
  return `<button class="row${on ? ' c' : ''}${can(s) ? '' : ' off'}" ${o.act}="${o.arg}:${i}"${on ? ' aria-current="true"' : ''}><span class="n num">${on ? '<i class="tick"></i>' : o.no ?? s.no}</span><span class="g">${esc(s.t)}${o.artist || (s.a && s.a !== s.album.artist) ? `<span class="sm" style="display:block;font-weight:400">${esc(s.a ?? s.album.artist)}</span>` : ''}</span><span class="sm num">${mmss(s.s)}</span></button>`
}
function playlistPage(i) {
  const l = DATA.playlists[i], s = playlistSongs(l), it = cur()?.title === l.name ? cur() : null
  return `<h1 class="ttl">${esc(l.name)}</h1>${sm(`${plural(s.length, 'song')}, ${long(s.reduce((n, x) => n + x.s, 0))}`, 'facts')}<div class="acts"><button class="bt pri" data-do="playlist:${i}">${ic('play')}Play</button><button class="bt" data-do="shufflelist:${i}">${ic('shuffle')}Shuffle</button></div>${strip(s, { whole: false, at: it?.at, pos: it?.pos, seek: it ? 'now' : null })}<div class="songs">${s.map((x, n) => songRow(x, n, { it, act: 'data-do', arg: 'playlistsong:' + i, no: n + 1, artist: true })).join('')}</div>`
}
function facts(a) {
  return [a.year ?? 'No year', a.songs.length > 1 ? plural(a.songs.length, 'song') : null, a.discs.length > 1 ? `${a.discs.length} discs` : null, a.songs.length > 1 ? long(a.total) : mmss(a.total)].filter(Boolean).join(', ') + `. ${quality(a)}.` + (where(a) ? ` ${where(a)}.` : '')
}
function playButton(a) {
  if (cur()?.album === a) return S.playing ? [ic('pause') + 'Pause', 'toggle'] : [ic('play') + 'Play', 'toggle']
  const m = markOf(a)
  return m && (m.at || m.pos) ? [ic('play') + `<span class="one">Resume ${esc(a.songs[m.at].t)}</span>`, `resume:${a.id}`] : [ic('play') + 'Play', `play:${a.id}`]
}
function albumPage(id) {
  const a = byId(id), m = markOf(a), playing = cur()?.album === a, single = a.songs.length === 1, [label, act] = playButton(a)
  const at = m && a.songs[m.at], wide = S.dev !== 'phone'
  const caption = playing ? `<div class="cap sm num"><span><span class="now">${mmss(cur().pos)}</span>${single ? '' : ` in ${esc(song().t)}`}</span><span>${undoLink() || (single ? mmss(a.total) : `${mmss(elapsed(cur()))} of ${mmss(a.total)}`)}</span></div>`
    : at && (m.at || m.pos) ? `<div class="cap sm num"><span>${m.waiting ? 'Waiting' : 'Stopped'} at ${mmss(m.pos)} in ${esc(at.t)}</span><span><button class="lk" data-do="play:${a.id}">From the start</button></span></div>` : ''
  const seek = `album:${a.id}`
  let strips
  if (a.discs.length > 1) {
    const longest = Math.max(...a.discs.map(d => d.tracks.reduce((n, t) => n + t.s, 0)))
    strips = caption + a.discs.map((d, di) => { const s = a.songs.filter(x => x.disc === di), off = s[0].i, mine = m && m.at >= off && m.at < off + s.length; return `<div class="disc"><div class="cap sm"><span style="color:var(--ink);font-weight:600">${di + 1}${d.title ? `&ensp;${esc(d.title)}` : ''}</span><span class="num">${mmss(s.reduce((n, x) => n + x.s, 0))}</span></div>${strip(s, { at: mine ? m.at - off : null, pos: m?.pos, notch: m?.notch, seek: seek + ':' + off, scale: longest })}</div>` }).join('')
  } else {
    const nums = !single && S.text === 'normal' && a.total / Math.min(...a.songs.map(s => s.s)) < (wide ? 60 : 20)
    strips = (wide ? caption : '') + strip(a.songs, { at: m?.at, pos: m?.pos, notch: m?.notch, seek, aria: 'Place in ' + a.title, value: at ? `${at.t}, song ${m.at + 1} of ${a.songs.length}, ${mmss(m.pos)}` : 'At the start' }) + (nums ? `<div class="nums num${a.gapless ? ' gl' : ''}">${a.songs.map((s, i) => `<span class="${playing && cur().at === i ? 'c' : ''}" style="flex:${s.s} 1 0">${i + 1}</span>`).join('')}</div>` : '') + (wide || !caption ? '' : caption.replace('class="cap', 'style="margin:10px 0 0" class="cap'))
  }
  const list = single ? '' : `<div class="songs">${a.songs.map((s, i) => (a.discs.length > 1 && s.no === 1 ? `<h2 class="sec" style="margin-top:${i ? 28 : 6}px">${s.disc + 1}&ensp;${esc(a.discs[s.disc].title ?? '')}</h2>` : '') + songRow(s, i, { it: S.queue.find(x => x.album === a), act: 'data-do', arg: 'song:' + a.id })).join('')}</div>`
  const off = offline() && !a.songs.some(can) ? ' disabled style="opacity:.45"' : ''
  const head = `<h1 class="ttl${isLong(a.title) ? ' long' : ''}">${esc(a.title)}</h1>${a.artist === 'Various Artists' ? `<div class="art" style="margin-top:7px">Various artists</div>` : `<button class="art" style="margin-top:7px;display:block" data-go="artist:${esc(a.artist)}">${esc(a.artist)}</button>`}`
  const info = sm(facts(a) + (a.version ? ` ${esc(a.version)}.` : ''), 'facts')
  const name = act === 'toggle' ? (S.playing ? 'Pause' : 'Play') : act.startsWith('resume') ? 'Resume ' + a.songs[m.at].t : 'Play'
  const words = wide
    ? `<div style="min-width:0;flex:1">${head}${info}<div class="acts"><button class="bt pri" data-do="${act}"${off}>${label}</button>${single ? '' : `<button class="bt" data-do="shuffle:${a.id}">${ic('shuffle')}Shuffle</button>`}</div></div>`
    : `<div class="head2"><div style="min-width:0;flex:1">${head}</div><div class="duo">${single ? '' : `<button class="rnd" data-do="shuffle:${a.id}" aria-label="Shuffle">${ic('shuffle')}</button>`}<button class="rnd pri" data-do="${act}" aria-label="${esc(name)}"${off}>${ic(name === 'Pause' ? 'pause' : 'play')}</button></div></div>${info}`
  const lost = offline() && !a.songs.some(can) ? `<div class="note sm">This record isn't on this ${device()}. It plays again once the server can be reached.</div>` : offline() && !a.songs.every(can) ? `<div class="note sm">${a.songs.filter(can).length} of ${a.songs.length} songs are on this ${device()}. The grey ones need the server.</div>` : ''
  const more = albums.filter(x => x.artist === a.artist && x !== a)
  return `<div class="alb${single ? ' single' : ''}"><div class="top"><div class="pic" data-flip="cover">${pic(a)}</div>${wide ? words : ''}</div>${wide ? '' : single || a.discs.length === 1 ? `<div data-flip="strip" style="margin-bottom:22px">${strips}</div>${words}` : words}${lost}${wide || a.discs.length > 1 ? `<div data-flip="strip">${strips}</div>` : ''}${list}${more.length ? `<h2 class="sec">More by ${esc(a.artist)}</h2><div class="${S.dev === 'phone' ? 'shelf' : 'grid'}" style="margin-top:14px">${more.map(tile).join('')}</div>` : ''}</div>`
}
function searchPage() {
  const f = S.find.toLowerCase(), hit = t => t.toLowerCase().includes(f)
  const A = f ? albums.filter(a => hit(a.title)) : [], P = f ? [...new Set(albums.map(a => a.artist))].filter(hit) : [], T = f ? albums.flatMap(a => a.songs).filter(s => hit(s.t)) : []
  const none = f && !A.length && !P.length && !T.length
  return `<h1 class="scr">Search</h1><input class="fld" id="find" placeholder="Artists, albums, songs" value="${esc(S.find)}" aria-label="Search">${!f ? sm(`Searches all ${albums.reduce((n, a) => n + a.songs.length, 0)} songs on this ${device()}, also without the server.`) : ''}${none ? sm(`Nothing in the library matches “${esc(S.find)}”.`) : ''}${P.length ? `<h2 class="sec">Artists</h2>${P.slice(0, 4).map(n => `<button class="row" data-go="artist:${esc(n)}"><span class="g">${esc(n)}</span></button>`).join('')}` : ''}${A.length ? `<h2 class="sec" style="margin-bottom:12px">Albums</h2><div class="grid">${A.slice(0, 6).map(tile).join('')}</div>` : ''}${T.length ? `<h2 class="sec">Songs</h2>${T.slice(0, 12).map(s => `<button class="row${can(s) ? '' : ' off'}" data-do="song:${s.album.id}:${s.i}"><span class="g">${esc(s.t)}<span class="sm" style="display:block">${esc(s.a ?? s.album.artist)}, ${esc(s.album.title)}</span></span><span class="sm num">${mmss(s.s)}</span></button>`).join('')}` : ''}`
}
function connectPage() {
  const bad = S.sit === 'unreachable'
  return `<div class="mid-page"><h1 class="ttl" style="margin-bottom:10px">Where's your music?</h1>${sm('needle plays from your own Navidrome or another OpenSubsonic server.')}<div style="margin-top:24px"><label class="sm" for="addr">Address</label><input class="fld" id="addr" value="${bad ? 'http://music.example' : ''}" placeholder="https://music.example">${bad ? `<p class="sm err" style="margin:-4px 0 16px">Nothing answers at music.example. Check the address, and whether this ${device()} is in the same network or VPN as the server.</p>` : ''}<label class="sm" for="user">Name</label><input class="fld" id="user" placeholder="Leave empty if the server knows you"><label class="sm" for="pw">Password</label><input class="fld" id="pw" type="password">${sm('needle only reads. It never changes ratings, playlists or play counts on the server.')}<div class="acts" style="margin-bottom:10px"><button class="bt pri" data-do="connect">${bad ? 'Try again' : 'Connect'}</button></div><button class="lk sm" data-do="demo">Look around with invented music</button></div></div>`
}
const readingPage = () => `<div class="mid-page"><h1 class="ttl" style="margin-bottom:10px">Reading your library</h1>${sm('19 of 32 albums. You can start with these.')}<div class="sr" style="margin:26px 0">${strip(albums.map((a, i) => ({ s: a.total, t: a.title, album: { ...a, gapless: false, id: i < 19 ? 'salt-year' : 'x' }, i: 0 })).map((s, i) => s), { at: 18, pos: null })}</div><button class="bt" data-tab="albums">Show albums</button></div>`

// ---------- the sound ----------
function sound() {
  const s = song(); if (!s) return null
  const a = s.album, fl = quality(a), local = has(s), low = !local && (S.sit === 'mobile') && a.format === 'FLAC', bt = S.sit === 'mobile'
  const got = local ? `from this ${device()}` : null
  const text = low ? `<b>Opus, 192 kbit/s</b>, because you're on mobile data. Your file is FLAC.` : `<b>${fl}</b>, ${local ? `the whole file, from this ${device()}` : 'sent as it is'}.`
  return { low, bt, fl, got, text: text + (bt ? ' Bluetooth compresses it again.' : ''), rate: a.rate }
}
const mark = x => `<svg class="mk" viewBox="0 0 46 10" aria-hidden="true"><line x1="5" y1="5" x2="23" y2="5" class="${x.low ? 'o' : ''}"/><line x1="23" y1="5" x2="41" y2="5" class="${x.bt ? 'o' : ''}"/><circle cx="5" cy="5" r="3.400"/><circle cx="23" cy="5" r="3.400" class="${x.low ? 'o' : ''}"/><circle cx="41" cy="5" r="3.400" class="${x.bt || x.low ? 'o' : ''}"/></svg>`
const soundLine = () => { const x = sound(); return x ? `<button class="snd" data-over="sound">${mark(x)}<span>${x.text}</span></button>` : '' }
function soundSheet() {
  const x = sound(); if (!x) return ''
  const out = x.bt ? ['Headphones', 'Wireless, over Bluetooth. They compress the sound once more; needle can\'t see how.'] : mobile() ? [`This ${device()}`, 'Loudspeaker, 48 kHz.'] : ['USB output', `Set to ${x.rate} kHz for this record, the rate of the file.`]
  return `<h2>How it sounds right now</h2><ol class="path"><li class="${x.low ? 'br' : ''}"><b>Your file</b>${sm(x.fl + '.')}</li><li class="${x.low ? 'o' : ''}${x.bt ? ' br' : ''}"><b>${x.got ? 'Read here' : 'Sent by the server'}</b>${sm(x.low ? 'Opus, 192 kbit/s. It uses a fifth of the data.' : x.got ? `The same file, byte for byte, ${x.got}.` : 'The same file, byte for byte.')}</li><li class="${x.bt || x.low ? 'o' : ''}"><b>${out[0]}</b>${sm(out[1])}</li></ol>${x.low ? `<div class="set"><span>Send the whole file on mobile data too</span><span class="sw" role="switch" aria-checked="false"></span></div>` : ''}`
}

// ---------- queue and Now Playing ----------
function qRow(it, i, scale) {
  const n = i === 0, title = it.kind === 'shuffle' ? `${it.songs.length} songs, shuffled` : it.title
  const open = S.opened === i, left = totalOf(it) - elapsed(it)
  const under = it.at || it.pos ? (n ? `${mmss(left)} left` : `Waits at ${mmss(it.pos)} in ${esc(it.songs[it.at].t)}`) : `${plural(it.songs.length, 'song')}, ${long(totalOf(it))}`
  return `<button class="rec" data-do="open:${i}" aria-expanded="${open}"${open ? ' style="border:0"' : ''}><div class="pic">${itemPic(it, true)}</div><div class="tx"><div class="one" style="font-weight:600">${esc(title)}</div><div class="sr">${strip(it.songs, { at: it.at || it.pos || n ? it.at : null, pos: it.pos, notch: !n, scale, whole: it.kind === 'album' })}</div><div class="sm one">${under}</div></div></button>${open ? `<div class="open">${it.songs.slice(it.at, it.at + 8).map((s, k) => `<button class="row${n && !k ? ' c' : ''}${can(s) ? '' : ' off'}" data-do="qsong:${i}:${it.at + k}"><span class="g one">${esc(s.t)}</span><span class="sm num">${mmss(s.s)}</span></button>`).join('')}${it.songs.length > it.at + 8 ? sm(`and ${it.songs.length - it.at - 8} more`) : ''}${n ? '' : `<button class="sm lk" style="min-height:32px" data-do="drop:${i}">Remove from the queue</button>`}</div>` : ''}`
}
function queueView() {
  if (!S.queue.length) return `<h2>Queue</h2>${sm('Nothing is playing. Play a record, or drag one here.')}`
  const scale = Math.max(...S.queue.map(i => Math.min(totalOf(i), 3000)))
  const left = S.queue.reduce((n, i) => n + totalOf(i) - elapsed(i), 0)
  return `<div class="cap" style="align-items:baseline;margin:0"><h2>Queue</h2><span class="sm num">${long(left)} left</span></div>${qRow(S.queue[0], 0, scale)}${S.queue.length > 1 ? `<h3 class="sec">Underneath</h3>${S.queue.slice(1).map((it, i) => qRow(it, i + 1, scale)).join('')}` : ''}<p class="sm" style="margin-top:14px">After that, a record you haven't heard for a long time.</p>${S.sit !== 'first' ? `<h3 class="sec">Played today</h3>${['borrowed-umbrella', 'dimanche-sous-la-pluie'].map(byId).map(a => `<button class="row" data-go="album:${a.id}"><span class="g one">${esc(a.title)}</span><span class="sm">${long(a.total)}</span></button>`).join('')}` : ''}`
}
const undoLink = () => S.undo ? `<button class="lk" data-do="undo">Back to ${mmss(S.undo.pos)}${S.undo.at !== cur()?.at ? ' in ' + esc(cur().songs[S.undo.at].t) : ''}</button>` : ''
function lens() {
  const it = cur(), s = song(), total = totalOf(it), from = it.songs.slice(0, it.at).reduce((n, x) => n + x.s, 0) / total * 100, to = from + s.s / total * 100
  const one = `<div data-flip="band">${strip([s], { at: 0, pos: it.pos, cls: 'one-band', seek: 'song', whole: false, aria: 'Place in the song', value: `${mmss(it.pos)} of ${mmss(s.s)}` })}</div>`
  if (it.songs.length === 1) return `<div class="lens">${one}<div class="und num"><span class="now">${mmss(it.pos)}</span><span>${undoLink()}</span><span>-${mmss(s.s - it.pos)}</span></div></div>`
  return `<div class="lens">${one}<div class="mid"><svg viewBox="0 0 100 30" preserveAspectRatio="none" aria-hidden="true"><line x1="0" y1="2" x2="${from}" y2="28" vector-effect="non-scaling-stroke"/><line x1="100" y1="2" x2="${to}" y2="28" vector-effect="non-scaling-stroke"/></svg><div class="t num"><span class="now" data-t="pos">${mmss(it.pos)}</span><span data-t="left">-${mmss(s.s - it.pos)}</span></div></div><div data-flip="strip">${strip(it.songs, { at: it.at, pos: it.pos, seek: 'now', whole: it.kind === 'album', aria: 'Place in the record', value: `${s.t}, song ${it.at + 1} of ${it.songs.length}` })}</div><div class="und num"><span data-t="rec">${mmss(elapsed(it))} of ${mmss(total)}</span><span>${undoLink()}</span></div></div>`
}
const transport = () => `<div class="tr"><button data-do="prev" aria-label="Previous song">${ic('prev')}</button><button class="pp" data-do="toggle" aria-label="${S.playing ? 'Pause' : 'Play'}">${ic(S.playing ? 'pause' : 'play')}</button><button data-do="next" aria-label="Next song">${ic('next')}</button></div>`
function nowPlaying() {
  const it = cur(), s = song(); if (!s) return ''
  const a = s.album, next = it.songs[it.at + 1], after = S.queue[1]
  const which = it.songs.length === 1 ? (a.year ? 'Single, ' + a.year : 'Single') : it.kind === 'shuffle' ? `Song ${it.at + 1} of ${it.songs.length}, shuffled` : it.kind === 'playlist' ? `Song ${it.at + 1} of ${it.songs.length} in ${esc(it.title)}` : `Song ${it.at + 1} of ${it.songs.length}`
  const nextLine = next ? `Next: <b style="font-weight:600">${esc(next.t)}</b>` : after ? `Then: <b style="font-weight:600">${esc(after.title)}</b>${after.at || after.pos ? ', where it stopped' : ''}` : 'Then something you haven\'t heard for a long time'
  const foot = (queue = true) => `<div class="nfoot"><div class="g ${S.text === 'large' ? '' : 'one'}">${nextLine}</div><button class="rb" aria-label="Output">${ic('airplay')}</button>${queue ? `<button class="rb" data-over="queue" aria-label="Queue">${ic('list')}</button>` : ''}</div>`
  if (S.dev === 'phone') return `<div class="np" role="dialog" aria-label="Now Playing"><div class="head"><button class="rb" data-do="close" aria-label="Close">${ic('down')}</button><button class="al" data-go="album:${a.id}"><div class="one" style="font-weight:600;font-size:calc(15px*min(var(--k),1.25))">${esc(a.title)}</div><div class="sm one" style="font-size:calc(14px*min(var(--k),1.25))">${esc(s.a ?? a.artist)}</div></button><button class="rb" data-over="menu" aria-label="More">${ic('more')}</button></div><div class="pic" data-flip="cover">${pic(a)}</div><div style="margin:16px 0 14px"><div class="song${isLong(s.t) ? ' long' : ''}">${esc(s.t)}</div>${sm(which)}</div>${lens()}<div style="margin:6px 0 4px">${transport()}</div><div style="flex:1;min-height:6px"></div>${soundLine()}${foot()}</div>`
  const side = `<div><button class="art" data-go="artist:${esc(s.a ?? a.artist)}">${esc(s.a ?? a.artist)}</button><div class="song${isLong(s.t) ? ' long' : ''}" style="margin:8px 0">${esc(s.t)}</div><p class="sm" style="margin-bottom:26px">${which}${it.songs.length > 1 && it.kind === 'album' ? ', ' : it.songs.length > 1 ? '. ' : '. '}<button class="lk" data-go="album:${a.id}">${esc(a.title)}</button></p>${lens()}${mobile() || S.dev === 'narrow' ? transport() : '<div style="height:26px"></div>'}${soundLine()}${foot(mobile())}</div>`
  return `<div class="np" role="dialog" aria-label="Now Playing">${mobile() ? `<button class="rb glass" style="position:absolute;top:34px;left:26px;z-index:5" data-do="close" aria-label="Close">${ic('down')}</button>` : ''}<div class="np-in"><div class="pic" data-flip="cover">${pic(a)}</div>${side}</div></div>`
}

// ---------- the frame ----------
const TABS = [['lately', 'Lately', 'clock'], ['albums', 'Albums', 'grid'], ['artists', 'Artists', 'person'], ['playlists', 'Playlists', 'list']]
function page() {
  if (S.sit === 'connect' || S.sit === 'unreachable') return connectPage()
  if (S.sit === 'reading' && S.tab === 'lately' && !S.stack.length) return readingPage()
  const top = S.stack.at(-1)
  if (top) { const [kind, ...rest] = top.split(':'), arg = rest.join(':'); return { album: albumPage, artist: artistPage, playlist: playlistPage }[kind](arg) }
  return { lately, albums: albumsPage, artists: artistsPage, playlists: playlistsPage, search: searchPage }[S.tab]()
}
function accessory() {
  const s = song(); if (!s) return ''
  return `<div class="acc glass"><button data-do="np" style="display:flex;align-items:center;gap:11px;flex:1;min-width:0" aria-label="Now Playing: ${esc(s.t)}"><div class="pic">${pic(s.album, true)}</div><div class="g one"><b style="font-weight:600">${esc(s.t)}</b> <span style="color:var(--ink2)">${esc(s.a ?? s.album.artist)}</span></div></button><button class="rb" data-do="toggle" aria-label="${S.playing ? 'Pause' : 'Play'}">${ic(S.playing ? 'pause' : 'play')}</button><button class="rb" data-do="next" aria-label="Next song">${ic('next')}</button></div>`
}
function menu() {
  const top = S.stack.at(-1), a = !S.np && top?.startsWith('album:') ? byId(top.slice(6)) : song()?.album; if (!a) return ''
  return `<div class="dim" style="background:none" data-do="shut"></div><div class="menu glass" role="menu">${[['Play Next', 'playnext:' + a.id], ['Play Later', 'later:' + a.id]].map(([t, d]) => `<button role="menuitem" data-do="${d}">${t}</button>`).join('')}<hr><button role="menuitem" data-do="keep:${a.id}">${kept.has(a.id) ? `Don't Keep on This ${device()}` : `Keep on This ${device()}`}</button><button role="menuitem" data-go="artist:${esc(a.artist)}">Go to Artist</button></div>`
}
function settings() {
  const set = (label, value, note = '') => `<div class="set"><span>${label}${note ? sm(note) : ''}</span>${value === true || value === false ? `<span class="sw${value ? ' on' : ''}" role="switch" aria-checked="${value}"></span>` : `<span class="sm" style="flex:none">${value}</span>`}</div>`
  return `<h2 style="margin-bottom:8px">Settings</h2>${set('Server', 'music.example', 'needle only reads from it.')}${set('At home', 'The file as it is')}${set('On mobile data', 'Opus, 192 kbit/s', 'MP3 files are never encoded again.')}${set('Room for music', '20 GB', '6.2 GB used, 1.1 GB of it kept by you.')}${mobile() ? '' : set('Set the output to the song\'s sample rate', true)}${set('Even out loudness', false, 'Changes the sound, so it\'s off.')}${set('Go on when the queue ends', true, 'With a record you haven\'t heard for a long time.')}<button class="lk sm" style="margin-top:16px" data-do="disconnect">Use another server</button>`
}
function overlay() {
  if (!S.over) return ''
  if (S.over === 'menu') return menu()
  const inside = { queue: queueView, sound: soundSheet, settings }[S.over]()
  return `<div class="dim" data-do="shut"></div><div class="sheet" role="dialog">${inside}</div>`
}
function frame() {
  const setup = ['connect', 'unreachable'].includes(S.sit), deep = S.stack.length > 0
  const barred = S.sit === 'offline' ? '' : ''
  const actions = deep ? `<button class="rb glass" data-over="menu" aria-label="More">${ic('more')}</button>` : `<button class="rb glass" data-over="settings" aria-label="Settings">${ic('gear')}</button>`
  if (S.dev === 'phone' || S.dev === 'pad') {
    const phone = S.dev === 'phone'
    const net = S.sit === 'mobile' ? '5G' : S.sit === 'offline' ? 'No service' : phone ? 'Wi-Fi' : 'Wi-Fi'
    const nav = setup ? '' : `<div class="nav">${deep ? `<button class="rb glass" data-do="back" aria-label="Back">${ic('back')}</button>` : '<span></span>'}${actions}</div>`
    const tabs = setup ? '' : phone
      ? `<div class="bars">${accessory()}<div class="tabs"><div class="glass">${TABS.map(([id, t, i]) => `<button class="tab${S.tab === id ? ' on' : ''}" data-tab="${id}">${ic(i)}${t}</button>`).join('')}</div><button class="rb glass" data-tab="search" aria-label="Search">${ic('search')}</button></div></div>`
      : `<div class="ptabs glass">${TABS.map(([id, t]) => `<button class="${S.tab === id ? 'on' : ''}" data-tab="${id}">${t}</button>`).join('')}<button class="${S.tab === 'search' ? 'on' : ''}" data-tab="search" aria-label="Search">${ic('search')}</button></div><div class="bars">${accessory()}</div><div class="qcol">${queueView()}</div>`
    return `<div class="status"><b>9:41</b><span>${barred}${net}</span></div>${phone ? '<div class="island"></div>' : ''}<div class="scroll">${page()}</div><div class="veil"></div>${nav}${tabs}${S.np ? nowPlaying() : ''}${overlay()}<div class="home"></div>`
  }
  const narrow = S.dev === 'narrow', s = song(), it = cur()
  const side = narrow ? '' : `<div class="side glass"><button class="find" data-tab="search">${ic('search')}Search</button>${TABS.slice(0, 3).map(([id, t, i]) => `<button class="it${S.tab === id && !deep ? ' on' : ''}" data-tab="${id}">${ic(i)}${t}</button>`).join('')}<h3>Playlists</h3>${DATA.playlists.map((l, i) => `<button class="it${S.stack.at(-1) === 'playlist:' + i ? ' on' : ''}" data-go="playlist:${i}">${ic('list')}<span class="one">${esc(l.name)}</span></button>`).join('')}</div>`
  const player = s ? `<div class="tg glass"><button data-do="prev" aria-label="Previous song">${ic('prev')}</button><button data-do="toggle" aria-label="${S.playing ? 'Pause' : 'Play'}">${ic(S.playing ? 'pause' : 'play')}</button><button data-do="next" aria-label="Next song">${ic('next')}</button></div><div class="tg glass play"><button class="pic" style="min-width:26px;height:26px" data-do="np" aria-label="Now Playing">${pic(s.album, true)}</button><button data-do="np" class="wd" style="display:block;height:auto"><div class="one" style="font-weight:600">${esc(s.t)}</div></button>${narrow ? '<span style="flex:1"></span>' : `<div class="sr">${strip(it.songs, { at: it.at, pos: it.pos, seek: 'now', whole: it.kind === 'album' })}</div>`}<span class="sm num" style="flex:none" data-t="rec">${narrow ? `${mmss(it.pos)} of ${mmss(s.s)}` : `${mmss(elapsed(it))} of ${mmss(totalOf(it))}`}</span></div>` : '<span style="flex:1"></span>'
  const bar = setup ? '' : `<div class="tbar"><div class="tg glass"><button data-do="back" aria-label="Back"${deep || S.np ? '' : ' disabled style="opacity:.35"'}>${ic('back')}</button></div>${player}<div class="tg glass">${deep ? `<button data-over="menu" aria-label="More">${ic('more')}</button>` : ''}<button aria-label="Output">${ic('airplay')}</button><button data-do="queue" aria-label="Queue">${ic('list')}</button></div></div>`
  const col = !narrow && !setup && S.queueShown && !S.np ? `<div class="qcol">${queueView()}</div>` : ''
  return `<div class="lights"><i></i><i></i><i></i></div>${setup || S.np ? '' : side}<div class="scroll"${setup ? ' style="left:0"' : ''}>${page()}</div>${col}${S.np ? nowPlaying() : ''}${bar}${overlay()}`
}
function draw(keep = true) {
  const old = $('.dev .scroll'), y = keep && old ? old.scrollTop : 0, qy = $('.qcol')?.scrollTop ?? 0
  const kind = S.dev === 'narrow' ? 'mac narrow wide' : S.dev === 'mac' ? 'mac wide' : S.dev === 'pad' ? 'pad wide' : 'phone'
  const setup = ['connect', 'unreachable'].includes(S.sit)
  $('#stage').innerHTML = `<div class="dev ${kind} ${S.theme}${S.text === 'large' ? ' big' : ''}${(S.dev === 'pad' || (S.dev === 'mac' && S.queueShown)) && !setup ? ' q' : ''}">${frame()}</div>`
  $('.dev .scroll').scrollTop = y; if ($('.qcol')) $('.qcol').scrollTop = qy
  const f = $('#find'); if (f && S.tab === 'search' && !S.stack.length && !q.has('bare')) { f.focus(); f.setSelectionRange(f.value.length, f.value.length) }
}

// ---------- the one transition ----------
const calm = matchMedia('(prefers-reduced-motion: reduce)').matches
function box(sel) { const el = $(sel); return el ? el.getBoundingClientRect() : null }
function openNow() {
  const page = S.dev === 'phone' && S.stack.at(-1) === 'album:' + song()?.album.id
  const cover = page ? box('.scroll [data-flip=cover]') : box('.acc .pic') ?? box('.play .pic'), whole = page ? box('.scroll [data-flip=strip] .strip') : null, band = page ? box('.scroll .bd.c') : null
  S.np = true; S.over = null; draw()
  const np = $('.np'); if (calm || !mobile()) return np.animate([{ opacity: 0 }, { opacity: 1 }], { duration: 180 })
  const go = (el, from, ms = 460) => { if (!el || !from) return; const to = el.getBoundingClientRect(); el.style.transformOrigin = '0 0'; el.animate([{ transform: `translate(${from.x - to.x}px,${from.y - to.y}px) scale(${from.width / to.width},${from.height / to.height})` }, { transform: 'none' }], { duration: ms, easing: 'cubic-bezier(.22,.8,.24,1)' }) }
  np.animate([{ backgroundColor: 'transparent' }, { backgroundColor: getComputedStyle(np).backgroundColor }], { duration: 260 })
  go($('.np [data-flip=cover]'), cover); go($('.np [data-flip=strip] .strip'), whole); go($('.np [data-flip=band] .strip'), band)
  for (const el of $('.np').querySelectorAll('.head,.song,.tr,.snd,.nfoot,.und,.mid')) el.animate([{ opacity: 0 }, { opacity: 0, offset: .4 }, { opacity: 1 }], { duration: 420 })
}
function closeNow() { const np = $('.np'); if (!np) return; np.animate(calm || !mobile() ? [{ opacity: 1 }, { opacity: 0 }] : [{ transform: 'none' }, { transform: 'translateY(100%)' }], { duration: calm || !mobile() ? 160 : 320, easing: 'cubic-bezier(.4,0,.6,1)' }).onfinish = () => { S.np = false; draw() } }

// ---------- playing ----------
function put(it, how = 'now') {
  S.undo = null; S.opened = null
  const same = S.queue.findIndex(x => x.album && x.album === it.album && it.kind === 'album'); if (same >= 0) S.queue.splice(same, 1)
  if (how === 'now') { S.queue.unshift(it); S.playing = true } else if (how === 'next') S.queue.splice(1, 0, it); else S.queue.push(it)
}
function step(by) {
  const it = cur(); if (!it) return; S.undo = null
  if (by < 0 && it.pos > 4) { it.pos = 0; return }
  let n = it.at + by; while (it.songs[n] && !can(it.songs[n])) n += by
  if (n < 0) { it.pos = 0; return }
  if (n >= it.songs.length) { S.earlier.unshift(S.queue.shift()); if (!S.queue.length) put(ofAlbum(byId(neglected[0]))) } else { it.at = n; it.pos = 0 }
}
const DO = {
  toggle: () => { S.playing = !S.playing }, next: () => step(1), prev: () => step(-1), np: () => (openNow(), true), close: () => (closeNow(), true),
  back: () => { if (S.np) return closeNow(), true; S.stack.pop(); return draw(false), true }, shut: () => { S.over = null }, table: () => { S.table = !S.table },
  queue: () => { if (S.dev === 'narrow') S.over = 'queue'; else S.queueShown = !S.queueShown },
  play: id => put(ofAlbum(byId(id))), resume: id => { const m = markOf(byId(id)); put(ofAlbum(byId(id), m.at, m.pos)) },
  shuffle: id => put(item('shuffle', byId(id).title, shuffled(byId(id).songs))), shuffleArtist: n => put(item('shuffle', n, shuffled(albums.filter(a => a.artist === n).flatMap(a => a.songs)))),
  song: arg => { const [id, i] = arg.split(':'), a = byId(id); if (!can(a.songs[i])) return; cur()?.album === a && cur().kind === 'album' ? (Object.assign(cur(), { at: +i, pos: 0 }), S.playing = true) : put(ofAlbum(a, +i)) },
  playlist: i => put(item('playlist', DATA.playlists[i].name, playlistSongs(DATA.playlists[i]))), shufflelist: i => put(item('shuffle', DATA.playlists[i].name, shuffled(playlistSongs(DATA.playlists[i])))),
  playlistsong: arg => { const [l, i] = arg.split(':'); put(item('playlist', DATA.playlists[l].name, playlistSongs(DATA.playlists[l]), null, +i)) },
  surprise: () => put(ofAlbum(byId(neglected[Math.floor(Math.random() * neglected.length)]))),
  playnext: id => { put(ofAlbum(byId(id)), 'next'); S.over = null }, later: id => { put(ofAlbum(byId(id)), 'last'); S.over = null },
  keep: id => { kept.has(id) ? (kept.delete(id), here.add(id)) : (kept.add(id), here.delete(id)); S.over = null },
  open: i => { S.opened = S.opened === +i ? null : +i }, drop: i => { S.queue.splice(+i, 1); S.opened = null },
  qsong: arg => { const [i, n] = arg.split(':').map(Number), it = S.queue[i]; S.queue.splice(i, 1); S.queue.unshift(it); it.at = n; it.pos = 0; S.playing = true; S.opened = null },
  undo: () => { Object.assign(cur(), S.undo); S.undo = null }, connect: () => { S.sit = 'reading'; $('#sit').value = 'reading' }, demo: () => { S.sit = 'home'; $('#sit').value = 'home' }, disconnect: () => { S.sit = 'connect'; S.over = null; $('#sit').value = 'connect' },
}
document.addEventListener('click', e => {
  const b = e.target.closest('[data-do],[data-go],[data-tab],[data-over]'); if (!b || !$('.dev').contains(b)) return
  const { do: act, go, tab, over } = b.dataset
  if (over) S.over = over
  if (tab) { S.tab = tab; S.stack = []; S.np = false; S.over = null; return draw(false) }
  if (go) { S.np = false; S.over = null; if (S.stack.at(-1) !== go) S.stack.push(go); return draw(false) }
  if (act) { const i = act.indexOf(':'), done = DO[i < 0 ? act : act.slice(0, i)](i < 0 ? undefined : act.slice(i + 1)); if (done === true) return }
  draw()
})
document.addEventListener('input', e => { if (e.target.id === 'find') { S.find = e.target.value; draw() } })
document.addEventListener('keydown', e => {
  if (/INPUT|SELECT/.test(e.target.tagName)) return
  if (e.key === ' ' && e.target.tagName !== 'BUTTON') { e.preventDefault(); DO.toggle(); draw() }
  if (e.key === 'Escape') { if (S.over) { S.over = null; draw() } else if (S.np) closeNow() }
  const el = e.target.closest?.('[data-seek]'); if (!el) { if (e.metaKey && e.key === 'ArrowRight') { step(1); draw() } return }
  const by = { ArrowRight: 1, ArrowLeft: -1 }[e.key]; if (!by || !cur()) return
  e.preventDefault(); const key = el.dataset.seek
  if (key === 'song') cur().pos = Math.min(song().s - 1, Math.max(0, cur().pos + by * 15)); else step(by)
  draw(); $(`[data-seek="${key}"]`)?.focus()
})

// ---------- putting the needle down ----------
let drag = null
function under(el, x) {
  const bands = [...el.querySelectorAll('.bd')]; let i = bands.findIndex(b => x < b.getBoundingClientRect().right); if (i < 0) i = bands.length - 1
  const r = bands[i].getBoundingClientRect(); return { i, part: Math.min(.995, Math.max(0, (x - r.left) / r.width)) }
}
function target(el) {
  const [kind, id, off = 0] = el.dataset.seek.split(':')
  return kind === 'song' ? { songs: [song()], base: cur().at, it: cur() } : kind === 'now' ? { songs: cur().songs, base: 0, it: cur() } : { songs: byId(id).songs.slice(+off), base: +off, it: cur()?.album?.id === id ? cur() : null, album: byId(id) }
}
function loupe(e, hover) {
  const { el, t } = hover ? { el: hover, t: target(hover) } : drag, { i, part } = under(el, e.clientX), s = t.songs[i], dev = $('.dev').getBoundingClientRect(), r = el.getBoundingClientRect()
  let l = $('#loupe'); if (!l) { l = document.createElement('div'); l.id = 'loupe'; $('.dev').append(l) }
  l.innerHTML = `<div class="one">${esc(s.t)}</div><small class="num">${mmss(part * s.s)} of ${mmss(s.s)}${can(s) ? '' : ', not on this ' + device()}</small>`
  const half = l.offsetWidth / 2 + 8
  l.style.left = Math.min(dev.width - half, Math.max(half, e.clientX - dev.left)) + 'px'; l.style.top = r.top - dev.top - 14 + 'px'
  if (hover) return
  el.querySelectorAll('.ndl,.ghost').forEach(n => n.remove()); el.querySelectorAll('.bd')[i].insertAdjacentHTML('beforeend', `<i class="ndl" style="--p:${part}"></i>`)
  drag.to = { i, pos: part * s.s, s }
}
document.addEventListener('pointerdown', e => { const el = e.target.closest?.('[data-seek]'); if (!el) return; e.preventDefault(); drag = { el, t: target(el), x: e.clientX, at: Date.now(), moved: false }; drag.hold = setTimeout(() => drag && loupe(e), mobile() ? 180 : 0) })
document.addEventListener('pointermove', e => { if (!drag) { const el = !mobile() && e.target.closest?.('[data-seek]'); if (!el) return $('#loupe')?.remove(); return loupe(e, el) } if (Math.abs(e.clientX - drag.x) > 3 || drag.to) loupe(e) })
document.addEventListener('pointerup', () => {
  if (!drag) return; clearTimeout(drag.hold); const { t, to } = drag; drag = null; $('#loupe')?.remove()
  if (to && can(to.s)) {
    if (t.it) { S.undo = { at: t.it.at, pos: t.it.pos }; t.it.at = t.base + to.i; t.it.pos = to.pos } else put(ofAlbum(t.album, t.base + to.i, to.pos))
    S.playing = true
  }
  draw()
})
let last = performance.now()
setInterval(() => {
  const now = performance.now(), by = (now - last) / 1000; last = now
  if (!S.playing || drag || !song() || q.has('bare')) return
  const it = cur(); it.pos += by
  if (it.pos >= song().s) { step(1); return draw() }
  const s = song()
  for (const n of document.querySelectorAll('.dev .ndl')) n.style.setProperty('--p', it.pos / s.s)
  for (const n of document.querySelectorAll('[data-t]')) n.textContent = n.dataset.t === 'pos' ? mmss(it.pos) : n.dataset.t === 'left' ? '-' + mmss(s.s - it.pos) : S.dev === 'narrow' && n.closest('.tbar') ? `${mmss(it.pos)} of ${mmss(s.s)}` : `${mmss(elapsed(it))} of ${mmss(totalOf(it))}`
}, 250)

// ---------- start ----------
const play = q.get('play') ?? 'low-sun-motel:3:48'
if (play === 'shuffle') { S.queue = [item('shuffle', 'Everything', shuffled(albums.flatMap(a => a.songs)).slice(0, 80), null, 11, 74)] } else if (play !== 'none') { const [id, at = 0, pos = 0] = play.split(':'); S.queue = [ofAlbum(byId(id), +at, +pos)] }
if (play !== 'none' && S.sit !== 'first') S.queue.push(ofAlbum(byId('blue-hour-ledger-remastered'), 1, 72), item('playlist', DATA.playlists[1].name, playlistSongs(DATA.playlists[1])), ofAlbum(byId('northbound-eventually')))
if (S.sit === 'first' || S.sit === 'connect' || S.sit === 'unreachable') S.queue = []
const go = q.get('go')
if (go) { if (/^(album|artist|playlist):/.test(go)) { S.tab = 'albums'; S.stack = [go] } else if (go.startsWith('search:')) { S.tab = 'search'; S.find = go.slice(7) } else S.tab = go }
if (q.has('np')) S.np = true
if (q.has('table')) S.table = true
if (q.has('over')) S.over = q.get('over')
if (q.has('bare')) document.body.classList.add('bare')
for (const id of ['dev', 'theme', 'text', 'sit']) { const el = $('#' + id); el.value = S[id]; el.onchange = () => { const was = S.sit; S[id] = el.value; if (id === 'sit') { S.over = null; S.np = false; if (['first', 'connect', 'unreachable'].includes(S.sit)) { S.queue = []; S.stack = []; S.tab = 'lately' } else if (!S.queue.length && was !== S.sit) S.queue = [ofAlbum(byId('low-sun-motel'), 3, 48)] } draw() } }
draw()
if (q.has('y')) $('.dev .scroll').scrollTop = +q.get('y')
