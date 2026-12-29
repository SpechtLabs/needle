# Progress

needle is a music player for Mac, iPhone and iPad that plays from a Navidrome server. This file says where the work stands.

## Works

Everything below is in `Core/`, a Swift package without third-party code. `mise run test` runs 98 tests in about 20 seconds; the package also builds for the iOS simulator.

- `OpenSubsonic`: the client. Three ways to sign in. Read only unless told otherwise: every call that writes throws before a request leaves.
- `Storage`: songs as files that can be read while they arrive. Resumes after a break, keeps what was asked for, trims the rest to a limit.
- `Playback`: decoding, the gapless player, and the choice of quality. Tested sample by sample across song joins, through breaks, offline, and with the system's renderer (silent).
- `Library`: catalogue on the device, search without a server, covers, listening history, and what to load by itself.
- `AppCore`: ties it together. The queue (current song, songs added by hand, rest of the playlist or album), playlists, session restore, lock screen, output device, the sound path. No views.
- Playlists live on the server. Changes show at once, are sent when the server can be reached, and merge when two devices changed the same playlist. The app may write playlists and nothing else; the default, also for live tests, is to write nothing.
- `MockServer`: a Navidrome with 32 invented albums (`MockNavidrome`), and the HTTP server under it that can be slow or break off.
- `playback-proof`: the measurements in `docs/playback.md`.

`NEEDLE_LIVE_SERVER=<address> swift test --filter LiveTests` reads a real server and fetches one song twice, once as Opus. On 2026-12-29 the owner's whole library came in 1.4 seconds and a FLAC played after 0.11.

## Under way

The first design put whole albums at the centre, and the owner rejected it on 2026-12-29: they listen to playlists and pick single songs. So the design starts over:

- New research into building playlists, queues and finding songs: done, in `docs/research.md`.
- New concepts in `docs/prototype/concepts.html`: two after a critique and a rework, a third dropped. They wait for the owner's choice; B (Set list) is recommended. No work on the app's screens before that.
- `docs/design.md`, `docs/prototype/directions.html` and `docs/prototype/index.html` still show the rejected design.
- `App/needle` holds screens for the rejected design, uncommitted. They don't build against the new queue.

## Good to know

- Simulators `needle-iPhone` and `needle-iPad` belong to this project. SM-iPhone and SM-iPad don't: leave them alone.
- The real server is read only: no scrobbles, stars, ratings or play reports. The app may write the playlists somebody makes in it; tests never write there.
- Nothing is published or pushed.

## Untested

Writing playlists to a real Navidrome. Only the mock has seen it, and the mock follows my reading of the API.

AirPlay, Bluetooth, CarPlay, USB converters, real mobile networks, a real phone. What leaves the loudspeaker was never recorded.

Written but never run: switching the Mac's output to the song's sample rate, the keychain, and everything on the lock screen. Tests leave those off.
