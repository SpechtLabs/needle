# Questions for the owner

Each one has a default that's already built or planned, so nothing waits for an answer.

1. **Should needle switch the Mac's output to the song's sample rate?** Default: yes, while it plays, and back afterwards. Otherwise macOS resamples, and "exactly as the file is" ends at the system mixer. The alternative is to leave the device alone, as Apple Music does, and show "resampled to 48 kHz". Other apps' sound goes through the same device either way.
2. **What does it play away from home?** Default: Opus. Unlike AAC, it says how much padding it has, so albums stay gapless. MP3 is the fallback for servers without Opus.
