# Progress

needle is a music player for Mac, iPhone and iPad that plays from a Navidrome server. This file says where the work stands.

## Works

- `Core/`: `MockServer` (HTTP server on this Mac that can be slow, break off or go without ranges) and `Tones` (signals that can be checked sample by sample).
- The playback measurements and the engine choice, in `docs/playback.md`. Run with `swift run playback-proof`, on the Mac and in an iOS simulator.

## Under way

- UX research (`docs/research.md`). Then three design directions, a critique, and the prototype. No app screens before a direction is chosen.
- The core: client, cache, queue, player, downloads.

## Good to know

- Simulators `needle-iPhone` and `needle-iPad` belong to this project. SM-iPhone and SM-iPad don't: leave them alone.
- The real server is read only: no scrobbles, stars, ratings, playlists or play reports, also not from tests.
- Nothing is published or pushed.

## Untested

AirPlay, Bluetooth, CarPlay, USB converters, real mobile networks, a real phone. What leaves the loudspeaker was never recorded.
