# Progress

needle is a music player for Mac, iPhone and iPad that plays from a Navidrome server. This file says where the work stands.

## Works

Everything below is in `Core/`, a Swift package without third-party code. `mise run test` runs 108 tests in about 20 seconds; the package also builds for the iOS simulator.

- `OpenSubsonic`: the client. Three ways to sign in. Read only unless told otherwise: every call that writes throws before a request leaves.
- `Storage`: songs as files that can be read while they arrive. Resumes after a break, keeps what was asked for, trims the rest to a limit.
- `Playback`: decoding, the gapless player, and the choice of quality. Tested sample by sample across song joins, through breaks, offline, and with the system's renderer (silent).
- `Library`: catalogue on the device, search without a server, covers, listening history, and what to load by itself.
- `AppCore`: ties it together. The queue (current song, songs added by hand, rest of the playlist or album), playlists, session restore, lock screen, output device, the sound path. No views.
- Playlists live on the server. Changes show at once, are sent when the server can be reached, and merge when two devices changed the same playlist. The app may write playlists and nothing else; the default, also for live tests, is to write nothing.
- `Suggestions`: asks a language model for songs that fit a playlist and checks the answer.
- `MockServer`: a Navidrome with 32 invented albums (`MockNavidrome`), and the HTTP server under it that can be slow or break off.
- `playback-proof`: the measurements in `docs/playback.md`.

`NEEDLE_LIVE_SERVER=<address> swift test --filter LiveTests` reads a real server and fetches one song twice, once as Opus. On 2026-12-29 the owner's whole library came in 1.4 seconds and a FLAC played after 0.11.

### The Mac app

`mise run app:mac` builds it. The design is Set list, described in `docs/design.md`.

- Pages for playlists, Up next, search, songs, albums, artists, one album and one artist. A new playlist starts with its name.
- The line under a playlist and the queue, with every key in the design's table, undo, listening into a song, and suggestions.
- Checked in the demo with invented music: pictures of each page in light and dark, and key events sent through the app's own event queue. Those covered typing with a space, Return, Command-Return, Shift-Return, Option-Return, Option-Space, Shift-Down, Escape, Command-Z, Command-F and Command-L.

Staging for pictures: `needle -demo YES -open "playlist:Sunday" -do "type:salt;enter" -theme dark`.

### The iPhone and iPad app

`mise run app:ios` builds it for the simulator. Same pages and rules as on the Mac, laid out for touch.

`mise run test:touch` runs `App/TouchTests` on `needle-iPhone` and `needle-iPad`, with real touches in the demo: adding a song and taking it back, removing by swipe, moving songs in a playlist and in the queue, the player, search, a new playlist, the iPad on its side, and accessibility text size. All pass. Pictures of these states were looked at, the main ones in dark as well.

### Now Playing

The full-window player is on all three. Escape on the Mac was checked with a key event.

## Good to know

- Simulators `needle-iPhone` and `needle-iPad` belong to this project. SM-iPhone and SM-iPad don't: leave them alone.
- The real server is read only: no scrobbles, stars, ratings or play reports. The app may write the playlists somebody makes in it; tests never write there.
- Nothing is published or pushed.

## Untested

On the Mac: VoiceOver, typing Japanese, and a library as large as the real one on the Songs page.

On iPhone and iPad: VoiceOver, a hardware keyboard, dragging songs between columns, and any real device.

Tested with the real pointer on the Mac: moving songs in a playlist and in the queue, dropping a song on a playlist in the sidebar, and the full-screen player with Escape. The controls fading while music plays in full screen hasn't been watched yet.

Suggestions from a real model. The answers in tests and pictures are prepared ones. Apple's model has never run either, because Apple Intelligence is off on this Mac. `NEEDLE_MODEL_KEY=<key> swift test --filter aRealModel` asks Claude with the invented library.

Writing playlists to a real Navidrome. Only the mock has seen it, and the mock follows my reading of the API.

AirPlay, Bluetooth, CarPlay, USB converters, real mobile networks, a real phone. What leaves the loudspeaker was never recorded.

Written but never run: switching the Mac's output to the song's sample rate, the keychain, and everything on the lock screen. Tests leave those off.
