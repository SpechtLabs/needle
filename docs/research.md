# needle: UX research, second round

Written on 2026-12-29. It replaces the first round, which git keeps. The first round assumed that people sit down with whole albums, and the design that came of it made the album the unit of everything. The owner looked at the prototype and wrote:

> This is not how one listens music. I typically listen to playlists not albums. I look up individual songs I want to play next. I want to either build a playlist or build an ad-hoc queue of songs with "play next" (inserts at the top of the stack) and "add to queue" (inserts at the bottom of the stack). If a playlist is going, or an album? The order is: currently playing / -------- / play next marker / add to queue marker / -------- / rest of playlist or album

That message outranks everything below. Albums stay supported; they're one more thing you can start.

**How to read this.** What a source says is plain text with a link. *(read)* means I read the page's text, *(snippet)* means I only saw a search engine's summary. What I conclude starts with **So:**. If you have five minutes, read sections 11 to 13: the tasks, the testable requirements with the exact queue rules, and the decisions that are yours. This document proposes no screens.

**What the library says today** (counted read-only): a few hundred albums and a few thousand songs. The app's sign-in sees no playlists, plays, stars or ratings. Many song titles occur more than once, some songs have several artists, a good number of titles aren't in Latin script, and the longest is far wider than any row. So playlists start from nothing and get made in needle, and there's no history to lean on. Since this document's first version the owner has decided that playlists are written to the Navidrome server, so every device has them. Nothing else is written: no stars, ratings, plays or scrobbles.

## 1. What the first round had in front of it and didn't use

Its own table held the answer. Kamalzadeh, Baur and Möller's [survey of 222 people with owned collections](https://archives.ismir.net/ismir2012/paper/000373.pdf) *(read)* found that the preferred way to start listening was "a prepared playlist or folder of songs" (29%), ahead of picking an artist, album or genre (22%) and shuffle (19%). The same paper cites an older study in which "I search for a single song" was the second most liked way to play, says the median respondent kept 2 to 4 playlists, and ends on a line that describes the owner's queue: "there seems to be an inherent impulsiveness in the choice of music. That is, at any point during a session of listening, the listener might want to steer the experience to a new direction." Deezer's [survey](https://newsroom-deezer.com/2020/01/over-half-admit-to-listening-to-less-albums-in-last-five-years/) in that table had almost 40% favouring playlists against 9% for albums.

The first round read these and built on the second-place answer. The sample is old and mostly engineers, which happens to resemble this owner more than it resembles the public.

## 2. Building a playlist

After the first version of this document the owner decided: "The playlists should be written to the Navidrome server. But the UX for building a playlist should be a top notch experience." So this is the centre of the research, and section 3 covers what writing to the server brings with it.

### How people build one

Cunningham, Bainbridge and Falconer ([ISMIR 2006](https://archives.ismir.net/ismir2006/paper/000085.pdf), *read*; 13 interviews plus forum posts, small and old) describe the path. It starts with an occasion or a mood and a few songs that "pop into the head". Then comes a walk through the collection for candidates. One contributor: "I always pick twice as much music as I need [...] then force myself to start winnowing things down." Arranging follows, and it can take "anywhere from an hour to a week". Personal playlists get reused many times and therefore mostly play shuffled, though three people wanted pairs of songs kept together. People keep notes on paper because the software has no place for them. One participant couldn't remove a single wrong song on her player and had to delete the whole list.

In Kamalzadeh's survey mood was the top factor in making playlists. Android Central describes the other common way in: "Trying to build a playlist by adding songs to the queue and seeing how they sound in the mix?" ([article](https://www.androidcentral.com/spotify-add-queue), *read*).

### Who does each part best, and where they fail

| Part of the path | Best I found | Where others fail |
|---|---|---|
| Keeping the playlist in view while you look for songs | iTunes 11's Add To, which put the playlist in a column on the right while you browsed the library and dragged into it ([reviews](https://www.engadget.com/2013-02-07-itunes-101-making-playlists-in-itunes-11.html), *snippet*; [OSXDaily](https://osxdaily.com/2012/12/03/make-new-playlists-add-songs-to-existing-playlists-easily-with-itunes-11/), *read*). Music's Open in New Window, which a user describes as their way to build playlists and variations of them. Swinsian lists "Separate playlist windows" ([site](https://swinsian.com/), *read*) | Open in New Window broke in macOS 26 ([Apple community](https://discussions.apple.com/thread/256160510), *snippet*). On phones nobody keeps the playlist in view |
| Adding many songs without losing your place | A selection on the Mac. Music has a key for it, "Create a playlist from a selection of songs", Shift-Command-N ([shortcuts](https://support.apple.com/guide/music/mus1019/mac), *read*) | Spotify on a phone: "every time I try to add a song to my Spotify playlist it puts me back to the search screen again. Then I have to put in the same artist again" ([thread](https://community.spotify.com/t5/Android/Having-Trouble-Efficiently-Creating-Playlists/td-p/4896792), *read*). And: "you have to click 4-5 times through the pop up menus for each song" ([idea](https://community.spotify.com/t5/Live-Ideas/Select-multiple-songs-to-add-to-a-playlist-at-once-from-anywhere/idc-p/7012510), *read*) |
| Hearing a song before deciding | DJ software. In rekordbox "you just click around the waveform in the preview player", without loading the song and without it counting as played ([quoted on Serato's forum](https://serato.com/forum/discussion/1564574), *read*). djay previews from the library list "while keeping the music moving" ([manual](https://help.algoriddim.com/user-manual/djay-ios/music-library/advanced/previewing), *read*) | The same quote on doing it the slow way: you "settle" for a song "because I got bored repeatedly loading tracks". I found no listening app that previews without replacing what plays |
| Adding the song that's playing | Apple Music in iOS 26.4: one song, several playlists ticked in one go ([MacRumors](https://www.macrumors.com/how-to/ios-add-songs-multiple-playlists-music/), *read*) | A user with 600 playlists found the picker tedious ([Apple community](https://discussions.apple.com/thread/4596992), *snippet*) |
| Knowing what's already in | Nothing I could confirm. Spotify reportedly swaps its plus for a tick (search summary), which shows the need more than a way to meet it | Reports conflict on whether Apple and Spotify warn about duplicates at all |
| Ordering | Music on the Mac treats the playlist's own order as one sort among others, and dragging works only in that one ([Apple community](https://discussions.apple.com/thread/253323607), *snippet*). Spotify's guide states the same rule (*read*) | Music on the Mac stopped scrolling the list while you drag past its edge ([Apple community](https://discussions.apple.com/thread/256141210), *snippet*). A Spotify user with hundreds of songs: "Seems crazy to me that I have to scroll to the bottom of my playlist to play the track I just added" |
| From the queue to a playlist | Symfonium and YouTube Music save a queue | Spotify and Apple don't (section 4) |
| Keys | A foobar2000 interface: Enter plays, Ctrl+Enter queues, from the search box ([Columns UI](https://columns-ui.readthedocs.io/en/stable/playlist-view/keyboard-shortcuts.html), *read*) | foobar2000 has no built-in key for "send to this playlist" ([forum](https://hydrogenaudio.org/index.php/topic,112826.0.html), *snippet*); MusicBee's wiki names dragging and the context menu only (*snippet*) |

I couldn't read the manuals of rekordbox, MusicBee or Swinsian; what's above is their sites, forum quotes and search summaries.

### What a top experience takes

**So: one playlist is the target.** The slow part everywhere is naming the playlist again for every song. iTunes 11, the separate window and Swinsian all solve it the same way: you say once where songs go, and then every song is one action away. While a playlist is the target, each song row anywhere in needle adds to it in one step and shows whether the song is already in. The target stays the target until the owner ends it, across search, albums, artists, the queue and a restart.

**So: the playlist stays in view where there's room.** On the Mac and a wide iPad it sits beside the library, so a song lands where you drop it and you see the list grow. On the phone there's no room for two lists, so a bar names the target and counts what went in, one tap away from the list itself.

**So: adding never moves you.** The query stays, the scroll position stays, the selection moves to the next row. Twenty songs from one artist are twenty presses, or one selection and one press.

**So: a preview is a second, short playback that touches nothing.** The current song, the queue, the source and history stay as they are, and the music comes back at the second it left. With one output the music has to pause for it; DJ tools avoid that only because they have a second output for headphones. The preview needs a way to jump into the middle of a song, since the first ten seconds of many songs say little. This is the one part with no model in a listening app, so the design has to try it on people.

**So: removing is as cheap as adding.** People overpick and cut. One step, several songs at once, undone with one step.

**So: order is yours, and moving is more than dragging.** A drag works for ten songs. In a list of 300, a drag to the top is a long trip, so "move to top", "move to bottom" and moving a whole selection are needed, and the list scrolls while you drag.

**So: coming back weeks later is a different task.** One song, no target set. From Now Playing or a search row it's "add to playlist", with the playlists used last on top and a field that filters them by typing.

**So: the playlist can carry a note.** The server stores a comment per playlist (section 3), which is the place for "for long drives" that Cunningham's people kept on paper.

### The steps it may take

A step is one tap, click, key or gesture; typing counts as one.

| Part | iPhone | Mac |
|---|---|---|
| New playlist, named, set as target | 3 | 2 |
| Add a song from a list to the target | 1 | 1 |
| Search for a song and add it | 3 the first time, 2 after | 2, with the cursor already in the field |
| Add 20 songs from one list | 20, or 3 with a selection | 3 |
| Preview a song and return to the music | 1, press and let go | 1, a key held or toggled |
| Add the playing song to the target | 1 | 1 |
| Add the playing song to another playlist, weeks later | 3 | 3 |
| Save the queue as a playlist | 3 | 3 |
| Move one song | 1 drag | 1 drag, or 1 key per row |
| Move a selection to the top | 3 | 2 |
| Remove a song; take it back | 1; 1 | 1; 1 |

## 3. Playlists on the server

### What the server can and can't do

From the [OpenSubsonic documentation](https://opensubsonic.netlify.app/docs/endpoints/updateplaylist/) *(read)* and Navidrome's public source ([handlers](https://github.com/navidrome/navidrome/blob/master/server/subsonic/playlists.go), [logic](https://github.com/navidrome/navidrome/blob/master/core/playlists/playlists.go), *read*, the current main branch, which may differ from the installed version). Nothing was sent to the owner's server.

- `createPlaylist` makes a playlist from a name and a list of songs. Called with an existing playlist's ID it replaces that playlist's whole song list.
- `updatePlaylist` changes the name, the comment and the public switch, adds songs at the end, and removes songs by their position.
- There's no call to move a song or to insert one at a place. A new order means sending the whole list again. Symfonium does the same, by clearing and re-adding ([forum](https://support.symfonium.app/t/navidrome-paylist-not-updated-by-symfonium/6789), *snippet*).
- Nothing checks what the list looked like before. A playlist carries a `changed` time and no version, so a device with an old copy that sends a whole list wipes what another device added in between, without an error.
- Removing by position has the same weakness: if the list changed elsewhere, position 12 is another song.
- Duplicates: nothing in the code I read rejects the same song twice. Not tested.
- Covers: the server makes one from up to four album covers. A custom cover can be uploaded in Navidrome's web page only ([options](https://www.navidrome.org/docs/usage/configuration/options/), *read*); the API needle uses has no call for it.
- Only the owner may change a playlist. OpenSubsonic adds `readonly`, which Navidrome sets for smart playlists, for other people's playlists and for playlists it keeps in step with a file. For those, "clients should hide or disable UI actions that modify the playlist". A smart playlist's songs come from rules: "the list of tracks is read-only" ([docs](https://www.navidrome.org/docs/usage/features/smart-playlists/), *read*).
- New playlists are private. Public ones are visible to every user of the server.

### What goes wrong elsewhere

A Spotify user made a playlist on a plane: "When I turned Spotify back into online mode my playlist had dissappeared." A moderator: "It might not be possible to retrieve the original playlist you've created in Offline mode" ([thread](https://community.spotify.com/t5/Android/Closed-ongoing-issue-Offline-changes-to-playlists-disappear-when/m-p/5310627), *read*). Another reordered a playlist on a laptop in the air; after landing, the phone came online and "the playlist on my computer reverted to the old version that was on my Android phone" ([thread](https://community.spotify.com/t5/Your-Library/2nd-Device-Overwrites-Playlist/m-p/5322717), *read*). An Apple Music user reports added songs that vanish after reopening the playlist ([thread](https://discussions.apple.com/thread/256302374), *snippet*).

**So:** both failures are the same one. The app treated its last full copy as the truth and sent it. With this API needle can make exactly that mistake, because the only way to reorder is to send everything.

**So:** the device keeps what the owner *did* (added this song, removed that entry, moved these, renamed), and the last list it got from the server. To sync it fetches the server's list, applies the pending changes to that, and writes the result. Songs added on two devices then both survive. A change that only adds at the end goes out as an add, which can't overwrite anything.

**So:** two devices writing within the same few seconds can still collide, since the server offers no way to say "only if unchanged". needle reads the playlist back after each write and repairs it if something is missing. That's a limit of the API and the document shouldn't hide it.

**So:** what the owner sees is their change, at once, online or not. A playlist with changes that haven't gone out says so in words in one place, and says nothing when it's in step. A failure that isn't about the network (the playlist was deleted elsewhere, or it's read-only) is said plainly, and the local copy is kept until the owner decides.

**So:** a playlist that can't be edited still plays, queues and downloads like any other. It says whose it is or that it's a smart playlist, the editing controls are absent, and "Duplicate" makes an own copy that can be changed.

**So:** deleting is the one action with no way back on the server. It asks first. Undo can rebuild the playlist from the device's copy, as a new one.

## 4. The queue

### How others do it, against the owner's order

The owner's order has three parts: the song that's playing, then the songs they added by hand, then the rest of whatever was started. I'll call the middle part the **queue** and the last part the **source**.

| Player | What it does | Fits? |
|---|---|---|
| Spotify | Three sections: Now playing, "Next in queue" for what you added, "Next from" for the playlist. Added songs "have priority" ([Spotify's explainer](https://community.spotify.com/forum/en/kb/articles/807-how-does-the-play-queue-work), *read*) | The same three parts, which shows the order works at scale. Nothing else here is worth copying: there's one action only, Add to Queue. A request for a second one is still a "Live Idea", and one commenter counts eleven years of asking ([thread](https://community.spotify.com/t5/Live-Ideas/Queue-Queue-to-Next-or-Last/idi-p/120484), *read*) |
| Apple Music | One list. Play Next goes "right after the song that's playing", Add to Queue goes to "the bottom of your music queue" ([iPhone](https://support.apple.com/en-us/109336), *read*, March 2026). On the Mac: "When the album finishes, Music resumes playing the playlist" ([Mac guide](https://support.apple.com/guide/music/musb1e6d1c76/mac), *read*) | Half. Play Next fits. Add to Queue lands behind the rest of the playlist, so a song added during a 300-song playlist plays hours later |
| Plex, Plexamp | Play Next goes after the current song, a second one in front of the first. Add to Up Next goes "at the end of customizations you've already made". Where that is depends on whether you started the album with its Play button or by tapping a song in it ([Plex's article](https://support.plex.tv/articles/202188298-play-queues/), *read*) | The right rule, hidden behind a distinction the article itself says behaves "subtly differently" |
| Amperfy | Its code keeps a user queue and a context queue, each with insert and append ([source](https://github.com/BLeeEZ/amperfy/blob/master/AmperfyKit/Player/PlayQueueHandler.swift), *read*) | Yes in the model. I didn't see the app |
| foobar2000 | A playback queue apart from the playlist that plays first; afterwards the playlist goes on ([Hydrogenaudio](https://hydrogenaud.io/index.php/topic,112840.0.html), *snippet*) | Yes in the model. Seeing the queue needs an add-on |
| Symfonium | Play next and Queue. Starting something new makes a new queue and keeps the old one, up to 15. A queue can be saved as a playlist ([docs](https://docs.symfonium.app/wiki/other/multiple-media-queues/), *read*) | A different answer to a lost queue: keep them all |
| Roon | A developer on requests for more verbs: "we've gone down this road before… it gets crazy", followed by six of them ([forum](https://community.roonlabs.com/t/new-queue-options/210837), *read*) | A warning. Two adding verbs and Play are enough |
| Doppler | Play Next and Play Later in the context menu, Clear in Up Next ([docs](https://brushedtype.co/docs/doppler/add-to-queue), *read*) | Unknown. The docs don't say where Play Later lands |

Tidal, YouTube Music, Swinsian and Narjo: I found nothing I could read that states their rules.

### What people get angry about

- **One wrong tap destroys the queue.** "I accidentally tap on a song title and it plays [...] Then my whole queue that I've spent all night adding to disappears!" Another in the same thread: "No 'control-z' function so massive time lost." A third: tapping the last song in the queue "DELETES all songs before it" ([Spotify community](https://community.spotify.com/t5/iOS-iPhone-iPad/Queue-lost-when-accidentally-selecting-a-song/td-p/4975465), *read*). Apple and Jellyfin have the same thread ([Apple](https://discussions.apple.com/thread/255735718), *snippet*; [Jellyfin](https://forum.jellyfin.org/t-change-clicking-on-song-behavior-in-search), *read*). Apple's answer is a question: play something outside the queue and "you'll see an option to clear your music queue" (iPhone page above).
- **Starting another playlist clears it.** "I usually queue up a few songs and then go to another playlist to continue after those are over" ([Spotify community](https://community.spotify.com/t5/Android/Queue-clears-out-when-playing-another-playlist/td-p/5899128), *read*).
- **A song brings its album along.** In Plexamp, playing one search result queues the rest of its album. Told to use Play Next, a user answers that the three-dot menu for it is "annoying and forgettable" ([forum](https://forums.plex.tv/t/plexamp-queue-behavior/905508), [forum](https://forums.plex.tv/t/plexamp-is-perfect-except/919083), *read*).
- **Played songs vanish.** In Spotify a queued song is gone once it has played, and Previous doesn't go back to it ([Android Central](https://www.androidcentral.com/spotify-add-queue), *read*).
- **You can't see all of it, or reach it.** Plexamp shows about a dozen upcoming songs; people with "huge playlists" can't remove one further down ([forum](https://forums.plex.tv/t/revamp-plexamps-up-next-section/764584), *read*). In Spotify the queue button exists only on the Now Playing screen (thread above).
- **It can't be kept.** Saving the queue as a playlist has been asked of Spotify for years ([idea](https://community.spotify.com/t5/Live-Ideas/Queue-Playlist-from-current-Queue/idi-p/1586088), *read*) and of Apple ([thread](https://discussions.apple.com/thread/254711041), *snippet*). YouTube Music has it ([TechRadar](https://techradar.com/news/youtube-music-is-bringing-an-incredibly-useful-feature-to-android), *read*).

**So:** the owner's order is sound, and it's the one model that answers the oldest complaint in this field. Because Add to Queue goes to the bottom of your own songs and not to the end of everything, several songs added in a row play in the order you added them and still play before the playlist goes on. Spotify's users have asked for exactly that for more than a decade.

**So:** nearly every complaint is about losing something without having asked. The rules in section 12 follow from one sentence: nothing you added goes away unless you remove it, and every change can be taken back.

**So:** tapping a song has to mean one predictable thing. My reading of the owner's message is that a song found by search is an interjection. It plays, and what was going on continues afterwards. A song tapped inside a playlist starts that playlist from there.

## 5. Finding one song and doing something with it

- Spotify's researchers found that 65% of music searches are "focused": the person wants one particular thing. Focused searchers type longer queries, take longer, and pick results further down the list ([Li et al., WWW 2019](https://pchandar.github.io/files/papers/Li2019.pdf), *read*). Streaming users, a vendor's own study.
- Apple: "If search is important, give it a primary position", and search as people type. A search tab can open straight into the field with the keyboard up, which Apple recommends "to help people quickly find what they need" ([Searching](https://developer.apple.com/design/human-interface-guidelines/searching), [Search fields](https://developer.apple.com/design/human-interface-guidelines/search-fields), *read*).
- Acting on a result. Symfonium has a swipe each way for Play next and Queue (docs). Apple: a context menu is "hidden by default, so people might not know it's there", so its items must exist in the main interface too ([Context menus](https://developer.apple.com/design/human-interface-guidelines/context-menus), *read*).
- Keyboard. A foobar2000 interface gives the search box Enter for play, Ctrl+Enter for the queue, and the arrow keys to move through results while the cursor stays in the field ([Columns UI](https://columns-ui.readthedocs.io/en/stable/playlist-view/keyboard-shortcuts.html), *read*). Spotify's desktop users have an open request for a queue key ([idea](https://community.spotify.com/t5/Live-Ideas/Desktop-Keyboard-Hotkey-to-queue-Track-s/idi-p/57441), *read*). Apple's Music lists Command-F for search and no key at all for Play Next ([shortcuts](https://support.apple.com/guide/music/mus1019/mac), *read*); it offers dragging a song "to the top center of the Music window" (Mac guide).
- Spotlight in macOS 26 runs actions that apps supply through App Intents, with short typed codes for them ([Apple newsroom](https://www.apple.com/newsroom/2025/06/macos-tahoe-26-makes-the-mac-more-capable-productive-and-intelligent-than-ever/), *snippet*).

**So:** search is this person's main tool and gets the best place on every device. Results lead with songs. With 416 repeated titles, a row needs artist, album and length to tell two songs apart, and the search has to match words across title and artist together.

**So:** the adding actions sit on the result row, and using one changes nothing else. The query stays, the list stays, the music goes on. Then adding five songs is five times "type, act".

**So:** on the Mac the whole thing works without the mouse. No studied convention exists for the keys, so the design has to choose them and show them in the menus.

I found no study on telling apart same-titled songs in results, and none on how people queue from search on a phone. Both conclusions are mine.

## 6. The start screen

Evidence is thin here. I found no study of start screens for a personal library. What there is: people start with a prepared list and want few decisions (Kamalzadeh); Apple says "Restore the previous state when your app restarts so people can continue where they left off" ([Launching](https://developer.apple.com/design/human-interface-guidelines/launching), *read*); and the first round found that the pile of recently used things is the oldest piece of collection furniture.

**So, on day one:** there are no playlists and no history, and hundreds of albums the owner doesn't browse by. What's true and useful then is search, the whole library to walk through, and one sentence on how a playlist comes to be. Shelves for things that don't exist yet would be decoration.

**So, after three months:** the same screen, now led by where the music stopped and by the owner's playlists, most recently played first. Each part appears when it has content.

## 7. Now Playing in a mixed playlist

Thin again. No study; one [forum thread](https://en.community.sonos.com/controllers-music-services-229131/how-do-i-identify-what-apple-music-playlist-is-playing-6928138) *(snippet)* of someone who couldn't tell which playlist was playing. From the first round: mobile listeners skip about half of all plays ([Lamere](https://musicmachinery.com/2014/05/02/the-skip/)), so the next song is always near.

**So:** in a playlist the cover, the artist and the title all change every four minutes. They are the content. The album becomes a detail you can follow. Three questions need an answer without a tap: what is this, what's it playing from, and what comes next.

**So:** the progress bar is the system's kind: one line, time gone on the left, time left on the right. The owner's first question about the old prototype was what its bar was. Any control that draws that question has failed.

**So:** the honest sound line matters more than before, since a mixed playlist can go from FLAC to MP3 between two songs. The library has no loudness tags, so needle can't even out volume between albums and shouldn't pretend to.

## 8. iPhone, iPad and Mac

| | iPhone | iPad | Mac |
|---|---|---|---|
| Finding a song | Search tab that opens with the keyboard up | The same, or Command-F with a keyboard | Command-F, arrows, a key per action |
| Adding | A control on the row, a swipe as the shortcut, the menu as the full list | Those, plus dragging into the queue | Keys, the context menu, dragging; several rows with Shift and Command |
| Seeing what's next | One step from the mini player | Beside the content when the window is wide | Can stay open beside the search results |
| Taking it back | Undo offered where the change happened; the system's undo gestures | Both | Command-Z, named in the Edit menu |
| Building playlists | A bar names the target; every row adds in one tap | The target beside the library, dragging between them | The target beside the library, keys, selections, dragging |

Apple on undo: "Let people undo multiple times", and on the Mac people "expect to find undo and redo at the top of the Edit menu" ([Undo and redo](https://developer.apple.com/design/human-interface-guidelines/undo-and-redo), *read*). The rules and the words are the same on all three devices. What differs is the hand.

Siri and Spotlight really help in two places: "play my playlist" when the hands are busy, and Play Next from the Mac's Spotlight without bringing needle forward. Neither is needed on day one.

## 9. Taste: Apple Music's flows without its clutter

The owner on the two big players: "I hate and I mean passionately hate the Spotify UI and UX. [...] It's so tasteless. The Apple Music UX is better buy the ui is so cluttered." They didn't say which parts are cluttered. Everything below about *what* the clutter is, is my reading and not their words.

So Spotify appears in this document as a witness: its help pages state rules and its forum holds complaints. No screen or flow of needle should be modelled on it. Apple Music is the nearer reference for how things work (the action names, the mini player, the queue that resumes the playlist, ticking several playlists), and the thing to avoid is how much stands on its screens.

Sourced evidence for the clutter is thin. TechRadar reports on the iOS 26.4 redesign under a headline that has users "begging for simplicity" ([article](https://www.techradar.com/audio/apple-music/apple-musics-5-new-upgrades-are-just-what-the-platform-needs-to-one-up-spotify-but-its-new-ui-has-users-begging-for-simplicity), *read*). 9to5Mac: since pages take their colours from the cover, "screens can be very bright at night" ([article](https://9to5mac.com/2026/03/31/the-new-adaptive-apple-music-design-draws-complaints-from-dark-mode-users/), *read*). Mac users object to the "huge unused blank space" and to controls that moved ([Apple community](https://discussions.apple.com/thread/256141210), *snippet*).

The rest is an inventory from my knowledge of the app, held against the 12 tasks in section 11. I didn't run Apple Music for this, so the next agent should check it against screenshots.

| Screen | What stands there that the 12 tasks don't need |
|---|---|
| Tabs and sidebar | Home, New, Radio and the Store serve a subscription catalogue. For an own library they're three or four places with nothing of the owner's in them |
| Search | A wall of category tiles before you type, a switch between the catalogue and the library, and results that lead with a mixed "top results" block |
| Song row | Besides cover, title and artist: a favourite star, a download or cloud mark, an explicit mark and a "more" button, on every row whether or not they say anything |
| Playlist page | Cover-tinted page colours, a description, sharing and collaboration controls, and suggested songs under the list |
| Queue | History, the queue and AutoPlay in one scroll, with a row of mode buttons on top |
| Now Playing | Star, "more", lyrics, output, queue and volume all permanent, around artwork that may move |

**So:** the clutter has two sources. One is the catalogue business, which needle doesn't have, so those parts simply don't exist here. The other is marks and buttons that are shown always and mean something rarely. The second kind is the one needle could repeat without noticing: its own candidates are the sound format, the "on this device" state, the sync state and the "in the target" mark.

**So:** the rule that follows is about rest and exception. A row at rest shows what identifies the song. A mark appears when it says something that isn't the normal case. Controls that aren't one of the 12 tasks live in the menu. Section 12 turns this into checks.

## 10. What holds from the first round, and what falls

**Holds.** Honest sound in neutral words, which now changes per song. Offline: the disk before the server, no separate Downloads place, the library always there to browse; fetching ahead now follows the real order, queue first. Native first, with Apple's rules for glass, tab bars, sidebars, menus and the accessibility findings. The family traits: one accent with one meaning, plain sentences, system controls, evidence over decoration. The slop list. No panels for credits or lyrics the tags don't have. Read-only towards the server, with playlists now the one exception. The session survives a restart. Skipping is instant and has no animation. Every gesture also lives in a menu.

**Falls.** The strip drawn to scale, in every role it had. The queue that holds records instead of songs. "Lately" as a stack of records, as the start. The album page and its transition as the heart of the app; the album page stays, as an ordinary place. The special page for one-song albums. "Play Later", and the interrupted record that waits underneath. Playing a neglected record when the queue runs out, as a default. And the test for "one strong idea": whatever it becomes, it can't be something the owner has to ask about.

## 11. The tasks, by how often

The order is my estimate, since there's no usage data yet. A step is one tap, click, key or gesture; typing a query counts as one. The steps of building a playlist are in section 2.

| # | Task | iPhone | Mac |
|---|---|---|---|
| 1 | Skip, pause, go on | 1, also from the lock screen | 1, media keys |
| 2 | See what's next | 1 | 0, it's visible |
| 3 | Open the app and go on where it stopped | 1 | 1 |
| 4 | Start a playlist, in order or shuffled | 2 | 2 |
| 5 | Find a song and play it next | 4 | 3 |
| 6 | Add another song right after | 3 each | 2 each |
| 7 | Add the playing song to a playlist | 1 with a target, else 3 | 1 with a target, else 3 |
| 8 | Sit down and build a playlist: dozens of songs | 1 per song from a list, 2 per searched song | 1 per song, 3 for any selection |
| 9 | Hear a song before deciding | 1 | 1 |
| 10 | Take back a slip | 1 | 1 |
| 11 | Move or remove something, in the queue or a playlist | 1 each | 1 each |
| 12 | Save the queue as a playlist | 3 | 3 |

## 12. Requirements

Each one can be checked by a test or by watching someone use the app.

### The queue rules

<!-- markdownlint-disable MD029 -->

Four things exist. **Current** is the loaded song. The **queue** holds songs added by hand. The **source** is the playlist or album that was started, with a place in it; there's at most one. **History** is what played, in the order it played.

1. **Order.** Current, then the queue from top to bottom, then the source from its place. No setting changes this.
2. **Play Next** puts the song at the top of the queue. Two in a row: the later one plays first.
3. **Add to Queue** puts it at the bottom of the queue, which is still before the source.
4. **Several at once** (a selection, an album, a playlist) go in as one block, in the order shown. One undo removes the block.
5. **Adding never changes the sound.** It doesn't start, stop or interrupt. If nothing is loaded, the first added song becomes current and waits at 0:00.
6. **Play on a playlist or album, or on a song inside one:** that song plays now and the list becomes the source from there. The old source goes and remembers its place, so it can be resumed. The queue stays.
7. **Play on a song anywhere else** (search, history, an artist's songs): it plays now, and queue and source stay as they were.

A queue song leaves the queue when it starts and joins history. Source songs stay in their list; only the place moves.

8. **Tapping a song in the queue** plays it and takes only that one out. The songs above it stay.
9. **Tapping a later song in the source** moves the place there. Nothing is removed from the playlist, and the queue plays after the tapped song.
10. **Next** takes the top of the queue, otherwise the next source song, otherwise music stops.
11. **Previous** restarts the song after 3 seconds. Before that it goes back one step in history, and the song you left returns to the front of where it came from. At least 200 steps.
12. **Shuffle** acts on the source only, on the songs after the place. The queue never shuffles. The shuffled order is fixed when made and shown as it will play, each song once per pass. Switching it off continues in list order after the last source song that played.
13. **Repeat all** starts the source again at its end. Queue songs don't repeat. **Repeat one** holds the current song until Next or until it's switched off.
14. **Editing what's next.** Queue songs can be dragged and removed. Dragging a source song into the queue, or Play Next on it there, moves it, so it plays once in this pass. Removing a source song from what's next skips it for this pass. None of this changes the saved playlist. Changes to the playlist itself show in what's next at once.

Then the promises.

15. **Nothing clears the queue except Clear.** Clear leaves current and source alone.
16. **Undo.** Add, remove, move, Clear and a Play that replaced the source can each be undone, at least 20 steps back. Undoing a Play returns to the interrupted song at the second it was cut.
17. **It survives.** Current and its position, queue, source and place, shuffled order and history are there after quitting, a crash and a restart, with or without a network.
18. **It's all visible.** The whole queue and the whole rest of the source can be scrolled, with counts and total time, and the line between them names the source. Reachable in one step from every screen.
19. **The end.** When the queue is empty and the source is over, music stops. needle plays nothing the owner didn't choose unless they switch that on.

A test case: playlist p1 to p9 is at p3. Play Next A, Play Next B, Add to Queue C gives B, A, C, p4. Tapping p7 gives p7, then B, A, C, p8. Previous within 3 seconds gives p3, then B, A, C, p7.

<!-- markdownlint-enable MD029 -->

### Search and acting on a song

- Search opens in one step from anywhere, with the cursor in the field.
- Results come from the copy on the device as each letter is typed, without the network, in under 100 ms for this library.
- Songs come first. Words match across title, artist and album in any order, ignoring case and accents.
- Two songs with the same title look different in the list without opening either: all artists, album, length.
- Play, Play Next, Add to Queue and Add to Playlist work from the row. Afterwards the query, the list, the keyboard focus and the music are unchanged.
- Each add says where the song went and offers Undo, and a queued song is marked as queued in lists.
- On the Mac all four work from the search field by keys alone. On the phone none of them is only behind a long press.

A very long title, or one in another script, never pushes the artist or the length off the row.

### Building a playlist

- A new playlist needs a name and nothing else. It exists at once, online or not, and becomes the target.
- While a target is set, every song row in the app adds to it in one step, and Now Playing does too. Rows of songs already in the target show that.
- The target is named on screen wherever songs are listed, with its count, and ends only when the owner ends it. It's still set after a restart.
- On the Mac and a wide iPad the target's list can stay beside the library. A song dropped into it lands at that place.
- After an add, the query, the scroll position and the keyboard focus are unchanged, and the music hasn't changed either.
- Several rows can be selected and added at once, and an album or the queue can be added whole. Order is kept.
- Without a target, Add to Playlist offers the playlists used last first, filters by typing, and can tick several.

Preview: one action on a row plays that song without changing current, queue, source or history, starting within half a second for a song on the device or the home network. It can jump within the song. Ending it brings the music back at the second it paused.

- Added songs go to the end, unless dropped at a place.
- If the same file is already in, needle says so and asks once for the whole batch. The same title by another artist or from another album isn't a duplicate.
- The playlist's own order is stored. Sorting by title, artist, album, date added or length is a view, and going back shows the own order exactly as it was.
- Moving works by dragging, with the list scrolling under the drag, by keys on the Mac, and by "move to top" and "move to bottom" for one song or a selection.
- Removing takes one step and works on a selection.
- Every edit can be undone, at least 20 steps back per playlist, also after it reached the server.
- A field filters within the playlist, one action jumps to the playing song, and a song's menu lists the playlists it's in.

Save Queue as Playlist takes current and the queue, in order, and can include what already played. A playlist of 500 songs scrolls without a hitch and shows its count and total time. The comment field can be edited as a note.

### Playlists and the server

- needle calls only the three playlist endpoints that write: create, update, delete. A test proves that no other writing call can leave the app.
- Every edit shows at once and is stored on the device as a change. It doesn't need the server to be reachable.
- A playlist made offline is never dropped. It's sent when the server is back.
- Changes made on two devices are merged: a song added on either is in the result, and a removal on one doesn't bring back on the other. Test with two mock clients that edit while apart.
- A change that only adds at the end is sent as an add. A whole list is sent only after fetching the server's current one and applying the pending changes to it.
- After each write needle reads the playlist back and repairs a lost change.
- A playlist with unsent changes says so in words, in one place. In step, it says nothing.

When a write fails for a reason other than the network, needle names the reason and keeps the local copy until the owner chooses. Read-only playlists (smart ones, other people's, ones the server syncs from a file) play, queue and download; they show no editing controls, say why, and can be duplicated into an own playlist. Deleting a playlist asks first. New playlists are private. Each entry keeps the server's song ID plus title, artist, album and length, so a song can be found again if its ID changes; a song that's gone is shown as missing and never dropped silently. Playlists and their songs kept on the device play without the server.

### What a screen may show

- A song row at rest shows the cover, the title, the artists, the length, and at most one control. On an album page the song's number stands in for the cover. The album's name appears where two rows would otherwise look alike, and as a column on the Mac.
- A row carries a mark only when the mark is true and isn't the normal case: this song is playing; it's already in the target or the queue; it can't be played right now; it's missing on the server. Never more than two marks on one row. There's no mark for "in step with the server" or "lossless". "Downloaded" had none either until the owner asked for one, to see before a flight what will play.
- Every control that's always visible on a screen serves one of the 12 tasks. Take a screenshot, list the controls, name the task for each; what has no task moves into a menu.
- Nothing stands on a screen for a feature needle doesn't have: no stars, ratings, sharing, radio, store or lyrics, and no empty place where one of them would go.
- The top level has no more places than the owner has kinds of things: the library with its playlists, search, and what's playing.
- The page doesn't take its colours from the cover. Light and dark follow the system.
- Before typing, search shows the field and what was searched lately, and nothing to browse.
- The Mac's song lists start with title, artist, album and length. Other columns are a choice.

### Start screen

- Opening the app shows the song, position and queue it was closed with, paused. One press goes on.
- With no playlists and no history it shows only what exists: search, the library, and one sentence on making a playlist. No empty shelves, no greeting, no invented numbers.
- Later it leads with where the music stopped and the owner's playlists, most recently played first.
- A playlist starts in two steps from there.

### Now Playing

- Title, every artist and the cover change at once with the song, without animation on a skip.
- The progress bar is one continuous line with elapsed and remaining time; dragging seeks, and VoiceOver can adjust it.
- It says what it's playing from (the playlist, the album, or the queue) and that leads there.
- The next song's title and artist are visible without opening anything, and it's clear whether it comes from the queue.
- Adding the song to a playlist, and going to its album or artist, take two steps at most.
- The sound line follows each song. A change of format between two songs isn't shown as a fault.
- Someone who has never seen the app can say what every control does. Check this with a person, not a checklist.

It holds at the largest text size with a 170-character title, without a cover, and in a script other than Latin.

### Devices

- The same words and the same rules on all three.
- Mac: every command is in the menu bar with its key. What's next can stay open beside search results. Rows drag into the queue at the place you drop them, and onto playlists.
- iPad: the Mac's keys with a keyboard attached, and dragging between columns.
- iPhone: search, the adding actions and skip are reachable with the thumb of the hand that holds it.
- Lock screen, headphones and media keys follow rules 10 and 11.

Later, and not before the rest works: Play, Play Next and Add to Queue as App Intents for Spotlight and Siri, with songs and playlists indexed on the device.

## 13. For the owner to decide

Decided since the first version: playlists are written to Navidrome. What's left, each with a default so that nothing waits:

1. **Are there playlists somewhere already?** Under another Navidrome user, as M3U files, or in another app. Navidrome keeps imported playlists private to their owner, which would explain the zero.
2. **What does a plain tap on a search result do?** Default: play it now, undoable, with queue and source untouched. While a playlist is the target the visible action on the row is the add, so a tap still plays. Alternative: Play Next, so that a tap never interrupts.
3. **Preview on one output.** Default: the music pauses and returns. Alternative, later and on the Mac only: preview on a second output, such as headphones, while the speakers go on.
4. **Two Play Next in a row.** Default, as you wrote it: the later one plays first.
5. **A new playlist while songs wait in the queue.** Default: they stay and play after its first song. Alternative: ask, as Apple does.
6. **When everything has played.** Default: stop.
7. **Should the queue follow you between devices?** Default: each device has its own. The server has a call for it, and that's a further kind of write.
8. **When the same playlist was reordered on two devices.** Default: the order sent last wins, and no added song is lost. Alternative: ask which order to keep.

## What I couldn't verify

- How Tidal, YouTube Music, Swinsian, Narjo and Doppler order their queues. Their help pages were unreachable or silent on it.
- Amperfy's interface. I read its queue code, not the app.
- Apple's community threads, which need JavaScript. The accidental-tap and saved-queue complaints there are search summaries.
- Whether Apple and Spotify warn about duplicates today. Reports conflict.
- Whether the installed Navidrome behaves like the source I read, which is the current main branch. The mock has to copy that behaviour, and one supervised test against the real server should confirm it before anyone relies on it.
- Whether Navidrome accepts the same song twice in a playlist, and whether it limits how many songs one request may carry. The code suggests yes to the first and a setting for the second.
- The manuals of rekordbox, MusicBee and Swinsian, and iTunes 11's Add To pane, which I know from reviews' summaries.
- Preview in a listening app. No model found; the requirement is my reasoning from DJ tools.
- Whether Navidrome keeps a song's ID when its file moves. The requirement to store more than the ID assumes it may not.
- The Spotlight actions in macOS 26, known from press coverage only. Nothing was run.
- Anything about start screens, Now Playing in mixed playlists, and same-titled songs in results beyond what's cited. Those sections are reasoning from thin evidence, and say so.
- Hagen's 2015 study of personal playlists; I couldn't get its text.
- What exactly clutters Apple Music. The owner didn't list it, the press evidence is thin, and the inventory in section 9 is from my knowledge of the app, not from running it.
- Every step count in sections 2 and 11 is a budget, not a measurement. Nothing was built or installed.
