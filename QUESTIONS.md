# Questions for the owner

Each one has a default that's already built or planned, so nothing waits for an answer.

1. **Should needle switch the Mac's output to the song's sample rate?** Default: yes, while it plays, and back afterwards. Otherwise macOS resamples, and "exactly as the file is" ends at the system mixer. The alternative is to leave the device alone, as Apple Music does, and show "resampled to 48 kHz". Other apps' sound goes through the same device either way.
2. **What does it play away from home?** Default: Opus. Unlike AAC, it says how much padding it has, so albums stay gapless. MP3 is the fallback for servers without Opus.
3. **Which design direction?** Default: Bands. Every record is a strip drawn to scale, with an orange needle where the music is. The other two are Obi (an untouched cover with a paper strip beside it that holds all text) and Pile (a pile of records in place of the queue and Now Playing). All three are in `docs/prototype/directions.html`, and `docs/design.md` says why Bands leads and what it took from the others.
4. **What happens when the queue runs out?** Default: needle plays a record you haven't heard for a long time. The alternative is silence. It's a switch in the settings.
5. **Where does the history come from?** Default: needle counts by itself, on each device, and starts with an empty page. Once writing to the server is allowed, plays could be reported there and all devices would share one history.
