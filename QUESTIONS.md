# Questions for the owner

Each one has a default that's already built or planned, so nothing waits for an answer.

1. **Should needle switch the Mac's output to the song's sample rate?** Default: yes, while it plays, and back afterwards. Otherwise macOS resamples, and "exactly as the file is" ends at the system mixer. The alternative is to leave the device alone, as Apple Music does, and show "resampled to 48 kHz". Other apps' sound goes through the same device either way.
2. **What does it play away from home?** Default: Opus. Unlike AAC, it says how much padding it has, so albums stay gapless. MP3 is the fallback for servers without Opus.
3. **Which design direction?** Open again. The first choice, Bands, was built around whole albums and is rejected. New concepts are on the way.
4. **What happens when the queue runs out?** Default: the music stops. The alternative is to go on with songs from the library.
5. **Where does the history come from?** Default: needle counts by itself, on each device, and starts with an empty page. Once writing to the server is allowed, plays could be reported there and all devices would share one history.
6. **Where do playlists made in needle live?** Default: on the device that made them, because the server is read only for now. That means the Mac doesn't see a playlist made on the phone. The alternative is to let needle create and change playlists on Navidrome, and then every device has them.
