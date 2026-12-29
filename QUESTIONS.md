# Questions for the owner

Each one has a default that's already built or planned, so nothing waits for an answer.

1. **Should needle switch the Mac's output to the song's sample rate?** Default: yes, while it plays, and back afterwards. Otherwise macOS resamples, and "exactly as the file is" ends at the system mixer. The alternative is to leave the device alone, as Apple Music does, and show "resampled to 48 kHz". Other apps' sound goes through the same device either way.
2. **What does it play away from home?** Default: Opus. Unlike AAC, it says how much padding it has, so albums stay gapless. MP3 is the fallback for servers without Opus.
3. **Which design direction?** Open again. The first choice, Bands, was built around whole albums and is rejected. Two new concepts are in `docs/prototype/concepts.html`: Set list (recommended) and Two lists. The app's screens wait for this answer.
4. **What happens when the queue runs out?** Default: the music stops. The alternative is to go on with songs from the library.
5. **Where does the history come from?** Default: needle counts by itself, on each device, and starts with an empty page. Once writing to the server is allowed, plays could be reported there and all devices would share one history.
6. **Where do playlists live?** Answered on 2026-12-29: on the Navidrome server, so every device has them. Everything else needle could write (plays, stars, ratings) stays off, and tests write only to the mock.
