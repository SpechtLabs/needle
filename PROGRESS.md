# Progress

needle is a music player for Mac, iPhone and iPad that plays from a Navidrome server. This file says where the work stands.

## Works

Everything below is in `Core/`, a Swift package without third-party code. `mise run test` runs 88 tests in about 8 seconds; the package also builds for the iOS simulator.

- `OpenSubsonic`: the client. Three ways to sign in. Read only unless told otherwise: every call that writes throws before a request leaves.
- `Storage`: songs as files that can be read while they arrive. Resumes after a break, keeps what was asked for, trims the rest to a limit.
- `Playback`: decoding, the gapless player, and the choice of quality. Tested sample by sample across song joins, through breaks, offline, and with the system's renderer (silent).
- `Library`: catalogue on the device, search without a server, covers, listening history, and what to load by itself.
- `AppCore`: ties it together. Session restore, lock screen, output device, the sound path. No views.
- `MockServer`: a Navidrome with 32 invented albums (`MockNavidrome`), and the HTTP server under it that can be slow or break off.
- `playback-proof`: the measurements in `docs/playback.md`.

`NEEDLE_LIVE_SERVER=<address> swift test --filter LiveTests` reads a real server and fetches one song twice, once as Opus. On 2026-12-29 the owner's whole library came in 1.4 seconds and a FLAC played after 0.11.

`docs/research.md` is the UX research.

## Under way

- Three design directions in `docs/prototype/directions.html`, then a critique, a choice, and the clickable prototype. No app screens before a direction is chosen.
- Then the app: one SwiftUI target for Mac, iPhone and iPad on top of `AppCore`.

## Good to know

- Simulators `needle-iPhone` and `needle-iPad` belong to this project. SM-iPhone and SM-iPad don't: leave them alone.
- The real server is read only: no scrobbles, stars, ratings, playlists or play reports, also not from tests.
- Nothing is published or pushed.

## Untested

AirPlay, Bluetooth, CarPlay, USB converters, real mobile networks, a real phone. What leaves the loudspeaker was never recorded.

Written but never run: switching the Mac's output to the song's sample rate, the keychain, and everything on the lock screen. Tests leave those off.
