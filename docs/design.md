# needle: the design

> Rejected on 2026-12-29. This design is built around whole albums; a new one, built around songs and playlists, will replace it. The parts on playback, quality, cache and downloads still hold.

needle plays the music from your own server on a Mac, an iPhone and an iPad. It's the third of a family: sleeve sorts the music, jacket fills the iPod, needle plays it.

This document says what needle does, how it looks and behaves, and why. The evidence is in [research.md](research.md); IDs such as P12 point there. How sound gets from the file to the output is in [playback.md](playback.md). The clickable version is `prototype/index.html`.

## The one idea

**Every record is a strip drawn to scale, and an orange needle stands where the music is, or a notch where it last was.**

On vinyl you can see the songs as bands and put the needle down on any of them. No player shows that. needle draws each record as one strip, each song as wide as it is long. The strip is the scrubber, the place where you stopped last week, and the row in the queue.

It's also the family's device. sleeve has a bar whose parts add up to every file you dropped, jacket has one that shows the iPod after the next sync, and needle has the record.

Orange means "the needle is here" and nothing else. It appears once per strip, and it's a shape as well as a colour. Buttons are ink. What's downloaded, what's selected and what went wrong never use it.

## How it was chosen

Three directions were drawn (`prototype/directions.html`), and somebody who hadn't drawn them judged them against the research.

| Direction | Verdict | What stays of it |
|---|---|---|
| **Bands**: the record as a strip to scale | Leads. The only idea that still does a job in week three | The strip, the enlarged band over it, the strip in the Mac's toolbar |
| **Obi**: the untouched cover with a paper strip beside it | The prettiest and the weakest idea: a layout rule in a costume. Upright type fails for Japanese titles and large text | Two rules: a cover is never cropped, dimmed or printed on, and the sound is told in a sentence |
| **Pile**: a pile of records in place of the queue | A real structure, dressed as nostalgia. It has no answer for singles and shuffle | The queue as records, always open on the Mac. Whatever is queued gets fetched |

It stays one idea because queue, history, resuming and the toolbar are all drawn with the same strip.

Thrown out: paper, serif and stamp, coloured spines, new words for Play and Queue, status dots on every row, and written notes about an album. The tags don't hold what such notes would claim.

## Screens

### Album

- The cover comes first: whole, square corners, nothing on it. A cover that isn't square keeps its shape.
- Then the title, the artist and one line of facts: "2006, 11 songs, 32 minutes. FLAC, 16 bit, 44.1 kHz. On this iPhone."
- **Play** and **Shuffle**, then the strip, then the songs in a system list.
- If you stopped somewhere, the strip has a notch there and the button says "Resume Tide Tables".
- A box set has one strip per disc, all to the same scale, so a short disc is a short strip.
- An album with one song gets a page of its own: a large cover, one band and no list. Real libraries have many of these, so it's no exception.

### Now Playing

- The cover, as wide as it gets. The song's title and "Song 4 of 11".
- **The lens**: the band of the current song, enlarged to full width, above the strip of the whole record. Two thin lines show which part is enlarged.
- Transport, the sound line, and a row with what's next, the output and the queue.
- The album's name leads back to the album.

### Moving between them

On the phone and the iPad the cover grows, the strip slides down, and the playing band rises out of it to become the scrubber. On the Mac the content cross-fades and the strip in the toolbar stays where it is. With Reduce Motion everything cross-fades.

Skipping has no animation. It's the most frequent action there is (L3), so it happens at once.

### The strip's rules

A strip shows a lot in little height, so touching it has to be safe.

- Bands aren't buttons. You press, a magnifier shows the song and the time under your finger, you drag, and letting go drops the needle there. A short tap does nothing.
- "Back to 1:12" stands next to the time until the next action, for the drop you didn't mean.
- A light tick is felt when a drag crosses into another song.
- VoiceOver gets two adjustable elements: one moves by song, the other by 15 seconds.
- Bands and gaps have at least 3:1 contrast to the background. Numbers in the strip appear where they fit at 11 points or more, otherwise not at all.
- Bands narrower than 3 points are drawn at 3 points. Then the strip isn't exactly to scale, and that's the one liberty it takes.

### Where the transport lives

| Device | Place |
|---|---|
| iPhone | The system's slot above the tab bar (`tabViewBottomAccessory`): cover, song, pause, next. No strip, it would be too small to read |
| iPad | The same slot. With a wide window, the queue is a column on the right |
| Mac | The toolbar, with the strip of the record that's playing. Below 700 points it shows the title and the time only |

### Lately, albums, search

- **Lately** opens first. It has the records heard last, newest on top, each cover with its strip and its notch. That's the stack beside the player, the oldest piece of collection furniture there is (L2). Below it is one row of records left alone for longest, and a button that plays one of them.
- **Albums** is a grid of covers. The Mac can also show a table.
- **Artists** and **Playlists** are lists. Search looks through artists, albums and songs at once, without the server.

### The queue

The queue holds records, not a hundred songs. Each row is a cover, a title and its strip. Opening a row shows its songs. A shuffle is one row, "80 songs, shuffled", and a playlist is one row too.

Three actions, in Apple's words: **Play**, **Play Next**, **Play Later**. Play doesn't throw anything away. The record it interrupts stays underneath with its notch, and continues afterwards. When the queue runs out, needle plays a record you've left alone for a long time; that can be switched off.

### Offline

There's no Downloads place, because it would be a second, poorer library (P13). The whole library is always there to browse and search. What isn't on the device is grey, and says so when you tap it.

The state is written in words in the facts line: "On this iPhone", "Arriving, 4 of 11", "Kept on this iPhone". "Keep on This iPhone" is in the album's menu.

### Sound

One line under the transport says what's playing, led by a mark with three stops: the file, what the server sent, what the output does. The line between two stops is solid where nothing changed and broken where something did.

- "FLAC, 16 bit, 44.1 kHz. Sent as it is."
- "Opus, 128 kbit/s, because you're on mobile data. Your file is FLAC."

A tap opens the three stops with their details. The line only claims what needle knows. It can't see which codec the headphones use, so it says "Bluetooth compresses it again". It never says low, high or best (P9).

## Look

- **Type.** SF Pro only. Artist names in heavy condensed capitals, as on sleeve's spines. Times in tabular figures. Nothing under 11 points.
- **Colour.** The system's backgrounds and label colours. The needle is `#D94E00` in light and `#FF8A47` in dark, with an ink edge so that it's visible on every band.
- **Covers** have square corners, because sleeves are square. There are no shadows under them and no blurred copies behind.
- **Glass** belongs to the bars, where the system puts it. Nothing in the content is glass (A1).
- **Motion.** Only the needle moves, and the one transition above.

## Large text and other needs

At the large sizes the album page and Now Playing put things below each other, the transport stays full size, and long titles take as many lines as they need. The strip keeps its height, since the song list below it says the same in words. Every action in a gesture is also in a menu. On the Mac everything works from the keyboard, with Music's shortcuts where they exist.

## Quality, cache and downloads

- **At home** needle plays the file, byte for byte. On the Mac it also sets the output to the song's sample rate while it plays.
- **On a network that costs money** it asks for Opus at 192 kbit/s. **In Low Data Mode** it's 96. If the measured speed can't carry the copy, it takes a smaller one.
- **An MP3 stays an MP3.** Encoding it again saves little and loses more.
- **What's on the device wins.** A cached original plays on mobile data too, and the sound line says why: "from this iPhone".
- **Fetching ahead.** The next three songs at home, one on the road. On free networks also the records heard last, whole records only.
- **Room.** What you keep stays. The rest may take 20 GB and leaves in the order in which it was last heard.
- **A lost connection** never stops music that's here. If the next song isn't, needle goes on to the next one that is, and marks what it passed over.

## What needle leaves out

No equaliser, visualiser, lyrics view, social features, radio or recommendations from outside. No writing to the server: no scrobbles, stars, ratings or playlists, until the owner says so. History starts on the day needle is installed and stays on the device. A server that knows play counts can fill in the rest.

## What was taken and rejected from other players

| From | Taken | Rejected |
|---|---|---|
| Apple Music | The slot for the mini player, the names of the actions, the shortcuts | A lossless badge that says nothing about the output; queue rules nobody can see |
| Plexamp | Fetching ahead for tunnels; showing the stream that's playing | Rounding an album up to its best song; two settings screens for one decision |
| Roon | The path of the sound, one tap away | Traffic-light colours and "low quality" |
| Longplay, Albums | Whole records in the queue; bringing back neglected ones | Albums only |
| Doppler | The Mac window with the queue always in view | Copying music to each device by hand |
| Swinsian | Matching the output's sample rate; a dense table | The look of 2006 |
| Marvis | Dragging a record onto the queue | A home screen you have to build first |
| Cassette, play:Sub | Going on where you stopped; a cache that looks after itself | |
