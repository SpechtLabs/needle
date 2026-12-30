// Turns the mock server's catalogue and the sleeves into data.js, so that index.html works from a file.
// mise exec -- node docs/ui/prototype/make-data.mjs
import { readFileSync, writeFileSync, existsSync, readdirSync } from 'node:fs'
const here = new URL('.', import.meta.url)
const read = path => JSON.parse(readFileSync(new URL(path, here), 'utf8'))
const catalogue = read('../../../Core/Sources/MockServer/Resources/catalogue.json')
const slug = text => text.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
  .replace(/&/g, 'and').replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '')
const files = readdirSync(new URL('covers/', here)).filter(name => name.endsWith('.svg'))
const map = existsSync(new URL('covers/index.json', here)) ? JSON.stringify(read('covers/index.json')) : ''
const seen = new Set()
const albums = catalogue.albums.map(album => {
  const discs = album.discs ?? [{ tracks: album.tracks }]
  const artist = album.artist ?? album.artists?.[0]?.name ?? album.artists?.[0] ?? 'Various Artists'
  let id = slug(album.title).slice(0, 40) || 'album-' + seen.size
  if (album.version) id += '-' + slug(album.version)
  while (seen.has(id)) id += '-2'
  seen.add(id)
  const base = slug(artist) + '-' + slug(album.title) + (album.version ? '-' + slug(album.version) : '')
  const cover = files.find(name => name === base + '.svg')
  return {
    id, title: album.title, artist, year: album.year ?? null, genre: album.genres?.[0] ?? null, version: album.version ?? null,
    format: (album.format ?? 'flac').toUpperCase(), bits: album.bits ?? 16, rate: (album.rate ?? 44100) / 1000,
    gapless: !!album.gapless, compilation: !!album.compilation, added: album.added, cover: cover ?? null, key: album.key ?? album.title,
    discs: discs.map(disc => ({ title: disc.title ?? null, tracks: disc.tracks.map(({ t, s, a, artist: by }) => ({ t, s, a: a ?? by ?? null })) })),
  }
})
const playlists = catalogue.playlists.map(({ name, songs }) => ({ name, songs: songs.map(song => ({ album: song.album, track: song.track })) }))
writeFileSync(new URL('data.js', here), 'const DATA = ' + JSON.stringify({ albums, playlists }) + '\n')
for (const album of albums) if (!album.cover) console.log('no sleeve:', album.artist, '-', album.title, album.version ?? '')
console.log(albums.length, 'albums,', playlists.length, 'playlists', map ? '(index.json present)' : '')
