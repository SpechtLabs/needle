# Questions for the owner

Each one has a default that's already built or planned, so nothing waits for an answer.

1. **Should needle switch the Mac's output to the song's sample rate?** Default: yes, while it plays, and back afterwards. Otherwise macOS resamples, and "exactly as the file is" ends at the system mixer. The alternative is to leave the device alone, as Apple Music does, and show "resampled to 48 kHz". Other apps' sound goes through the same device either way.
2. **What does it play away from home?** Default: Opus. Unlike AAC, it says how much padding it has, so albums stay gapless. MP3 is the fallback for servers without Opus.
3. **Which design direction?** Answered on 29 December 2026: Set list. The playlist keeps two thirds of the page while something is searched and all of it otherwise. The Mac layout is settled, and so is the redrawn iPad (`concepts.html`, "iPad, drawn again"). All three are built.
4. **What happens when the queue runs out?** Default: the music stops. The alternative is to go on with songs from the library.
5. **Where does the history come from?** Default: needle counts by itself, on each device, and starts with an empty page. Once writing to the server is allowed, plays could be reported there and all devices would share one history.
6. **Where do playlists live?** Answered on 2026-12-29: on the Navidrome server, so every device has them. Since 2026-12-30 hearts (as stars), ratings and plays are written too. Everything else stays off, and tests write only to the mock.
7. **Who suggests songs for a playlist?** Default: nobody, until it's switched on in the settings. There it's Apple's model on the device, or Claude or a server of your own by address and key. The whole library goes along in one request, so there's no MCP server to run. `docs/design.md` has the reasons.
8. **A player in the browser?** The owner wants one, in a repository of its own (`needle-web-player`), as a container next to Navidrome. A first version works on this Mac against an invented library; it hasn't met a real Navidrome yet. It has no repository on GitHub. Default: it stays local until you say it may go there.
9. **CarPlay?** Default: not yet. Apple has to grant an entitlement for audio apps to a developer account, so the request is worth sending early if it's wanted.
10. **Plays and favourites while offline?** Answered on 2026-12-30: plays and ratings are written to Navidrome, and so are favourites. A heart given in needle is written to Navidrome as a star, and taking it away removes the star. Offline, all of it waits. Playlists changed offline are sent later, and changes from two devices are merged: what either side added or removed counts, and this device's order wins.
11. **Signing for real devices.** Widgets and the app share a folder through an app group. On a real iPhone or iPad that needs a developer team in Xcode; the simulator and this Mac don't.
12. **iPhone Duo: a newer Xcode?** Done on 2026-12-31: this Mac has Xcode 27.3 and the simulator, and TestFlight builds are made with it. GitHub's Macs still have 26.x, which only matters for the Mac's disk image.
