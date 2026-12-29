# needle: UX research

Research for needle, a native player (one SwiftUI app for macOS 26, iOS 26 and iPadOS 26) for one person's own library on a Navidrome server: a few thousand songs, mostly FLAC. Written on 2026-12-29, before anything was drawn. It proposes no visual design.

## How to read this

Findings carry an ID (L3, P7, R2, A4, X1) so the closing sections can point back at them. What a source says is plain text with a link. What I conclude from it starts with **So:** and is mine, not the source's.

Two marks on sources. *(read)* means I downloaded the page and read its text. *(snippet)* means I only saw a search engine's summary, so check the wording before reusing it. Apple's pages were read from their JSON. The strength of each source is named where it matters: a study, a survey, a vendor's own numbers, a review, or a forum post.

## 1. How people listen

| ID | Source | Strength | What it says |
|---|---|---|---|
| L1 | Kamalzadeh, Baur, Möller, [A survey on music listening and management behaviours](https://archives.ismir.net/ismir2012/paper/000373.pdf), ISMIR 2012 *(read)* | Survey, 222 people, 73% male, 95% computing or engineering. Old and skewed, but about owned collections: the median was 2,540 songs | To start listening, 29% preferred "a prepared playlist or folder of songs", 22% "picking an artist, album, or genre", 19% "a shuffle on your whole collection". Radio, song after song and recommendations got 8%, 5% and 4%. Familiar songs won for every activity. People wanted control over mood but "prefer a minimal amount of interaction in general". Among the difficulties with their library apps they listed "lack of support in remembering old favourites" |
| L2 | Cunningham, Jones, Jones, [Organizing digital music for use](https://archives.ismir.net/ismir2004/paper/000221.pdf), ISMIR 2004 *(read)* | Ethnography of CD and MP3 collections, qualitative | "The most frequently observed emergent structure is a small stack of CDs that are currently receiving a large amount of use." The last played disc goes on top and the others drift down until the owner prunes the stack. A cover "can be more quickly recognized than its title". Spines "are a sparse source of information, giving only the artist and title". Guests get invited to browse the collection and pick |
| L3 | Paul Lamere, [The Skip](https://musicmachinery.com/2014/05/02/the-skip/), 2014 *(read)* | Spotify's own play data, written up in a blog by an employee. Streaming catalogue, not owned music | 24.14% of plays are abandoned in the first five seconds and 48.6% before the song ends. Mobile listeners skip more (51.1%) than desktop listeners (40.1%) |
| L4 | Deezer, [album listening survey](https://newsroom-deezer.com/2020/01/over-half-admit-to-listening-to-less-albums-in-last-five-years/), 2020 *(read)* | Vendor press release, 8,000 people in four countries | 54% listen to fewer albums than 5 to 10 years ago. 9% favour albums, almost 40% playlists. 36% play an album's tracks in order. 94% call audio quality important for listening to a full album |
| L5 | Sanfilippo et al., [Do the shuffle](https://pmc.ncbi.nlm.nih.gov/articles/PMC7004375/), PLOS One 2020 *(read)* | Study, 397 people who shuffled their own device library | People describe their own tracks by how they sound and by artist, album and genre more than by feelings, and they keep music "because they like it". It cites Heye and Lamont: shuffle was the largest category (35%) among people listening while travelling |
| L7 | [MacRumors thread, 2015](https://forums.macrumors.com/threads/8-4-downloaded-music-stops-playing-when-signal-drops.1896802) *(read)*; [Spotify idea thread](https://community.spotify.com/t5/Live-Ideas/Prioritise-Offline-Playback-When-Connectivity-Is-Poor/idi-p/7011683) *(snippet)*; [Plex forum, 2020](https://forums.plex.tv/t/plexamp-full-offline-controls-and-support/575495) *(read)* | Forum posts. Anecdotes, but the same story on three services | A downloaded album kept stopping on the subway as the signal came and went: "why stop playback if the connection is unavailable?" Spotify users report the app hanging on downloaded music when the connection is poor, with airplane mode as the fix. A Plexamp user asks for a rolling cache of what they played before plus the next tracks fetched ahead: "It's very rare I'd like to bother my personal time on what I would need to download offline on my phone" |
| L8 | Wikipedia, [Gapless playback](https://en.wikipedia.org/wiki/Gapless_playback) *(read)* | Encyclopedia | Gaps annoy listeners where tracks run into each other: "some classical music (opera in particular), progressive rock, concept albums, electronic music, and live recordings with audience noise between tracks" |

**So:** picking an album and "just play something" are both normal ways in, and in the one survey of collections this size (L1) the second is about a fifth of listening. Neither is the edge case.

**So:** the "recently played" pile is the oldest piece of collection furniture there is (L2), and forgetting old favourites is a complaint with a citation (L1). A player for a fixed library has two jobs that pull apart: get me back to the stack, and show me what I've neglected.

**So:** skipping is constant, more so on a phone (L3). Next has to be instant and must never wait for the network. People want little interaction (L1), so the default after any single tap has to be good.

**So:** on a train the failure people report isn't missing music. It's a player that asks the network first when the file is already on the device (L7). Nobody wants to plan downloads.

I found nothing solid on listening at home through good headphones as its own situation: no study, only audiophile forum talk. The nearest facts are L4 (quality matters for whole albums, vendor survey), L8, and the sound-quality complaints in section 2.

## 2. What players get right and wrong

"Cassette" is ambiguous. Navidrome's [apps page](https://www.navidrome.org/apps/) *(read)* lists Cassette, an open-source Subsonic client for iPhone, iPad and Mac, and separately Tape Deck, which plays albums as tapes with turning reels. I took the brief to mean the first; it's the one in the table.

| ID | App | Gets right | Gets wrong, or users complain |
|---|---|---|---|
| P1 | Apple Music | The MiniPlayer above the tab bar is Apple's own model for the iOS 26 tab accessory (see A2). Lossless labels exist | The lossless logo stays on while playing to AirPods ([Apple Community](https://discussions.apple.com/thread/255030220), *snippet*), though Apple's own [support page](https://support.apple.com/en-us/118295) *(read)* says "Bluetooth connections aren't lossless". On the Mac it doesn't switch the output's sample rate to match the file ([Apple Community](https://discussions.apple.com/thread/256138473), *snippet*). Queue: "Play Next" lands in unexpected places and an old queue comes back first ([Apple Community](https://discussions.apple.com/thread/255966163), *snippet*). In macOS 26 the controls moved to the bottom, and Up Next and History became one scrolling list ([Apple Community](https://discussions.apple.com/thread/256135938), *snippet*). TechCrunch on Apple's own iOS 26 press image: "it's difficult to make out the artist's name in its light gray font on a translucent bar" ([TechCrunch](https://techcrunch.com/2025/06/10/love-it-or-hate-it-apples-new-liquid-glass-design-is-getting-mixed-reviews), *read*) |
| P2 | Apple Music Classical | Search by work, composer and recording, which reviewers called a real advance ([TidBITS](https://tidbits.com/2023/03/29/apple-music-classical-mostly-plays-the-right-chords/), *read*). Version 2.0 added album booklets ([MacRumors](https://www.macrumors.com/2024/09/24/apple-music-classical-2-full-album-booklets/), *snippet*) | At launch it was iPhone only and couldn't download for offline use; readers called an iPhone-only first-party app "inexcusable" (TidBITS comments, *read*). The booklets are PDFs you can't export (*snippet*). I didn't check its current state |
| P3 | Plexamp | Pre-caching "because sometimes life brings you through tunnels", loudness levelling, gapless, an album's birthday as a reason to replay it ([plex.tv](https://www.plex.tv/plexamp/), *read*). The badge shows the stream that's really playing: "FLAC 44/16" at home, "Opus 128" on cellular ([forum](https://forums.plex.tv/t/plexamp-music-quality-confusion/696236), *read*) | The same thread: the threshold and the target bitrate live in two settings screens, and a cached FLAC queue kept playing as FLAC on cellular, so the user thought the badge was wrong. Album badges show the highest format of a mixed album; the developer: "not something which is common enough" ([forum](https://forums.plex.tv/t/bug-in-plexamp-the-badge-for-format-bit-depth-and-sample-rate-doesnt-account-for-mixed-formats/918056), *read*). Offline: no search of downloads, the home screen fails without the server, playlists cap at 24 hours of downloads; the developer: "Offline isn't intended for storing your entire library" ([forum](https://forums.plex.tv/t/plexamp-offline-functionality-broken/879294), *read*) |
| P4 | Doppler | For owned files. Albums and artists first, a real Mac app with sidebar, an upcoming-tracks panel on the right, and "common actions are available in a right-click menu throughout the app" ([MacStories, 2021](https://www.macstories.net/reviews/doppler-for-mac-offers-an-excellent-album-and-artist-focused-listening-experience-for-your-owned-music-collection/), *read*) | No server: music is copied to each device with a helper app. I found no statement on how it shows quality |
| P5 | Marvis Pro | Home is built from sections the user defines, each with its own sort rule, and you drag an album onto a drop zone to queue it ([MacStories](https://www.macstories.net/reviews/marvis-review-the-ultra-customizable-apple-music-client/), *read*, an early review) | The reviewer: the Now Playing gesture "feels unrefined", the look is "overly bland". Queue reordering was unreliable (*snippet*). It needs Apple's Music app underneath |
| P6 | Albums | A grid of covers where a tap plays. Listening history, "Insights" that surface albums by how long since you played them, controls tinted from the cover, power features kept in context menus ([MacStories](https://www.macstories.net/reviews/albums-4-0-a-must-have-app-for-music-lovers/), *read*) | The reviewer liked it and still wouldn't make it his main player because he isn't album-only. A great many options |
| P7 | Swinsian | Mac only. Gapless, ReplayGain, "Automatic changing of device sample rate", column browser, mini window, global shortcuts ([swinsian.com](https://swinsian.com/), *read*) | Looks like a version of old iTunes ([Digital Trends](https://digitaltrends.com/computing/best-free-music-players-for-macos), *snippet*). Nothing for the phone |
| P8 | Cassette | "Your session is remembered: reopen the app and carry on where you stopped." "Real offline mode". Custom HTTP headers for servers behind a proxy ([App Store](https://apps.apple.com/us/app/id6763873806), *read*) | Four ratings, so no complaint data yet. The listing doesn't mention network-dependent quality or showing a transcode |
| P9 | Roon, Roon ARC | Signal Path lists every step between file and output, "always just one click away", behind one small light: purple lossless, green high quality, yellow lossy, blue processed on purpose ([Roon](https://blog.roonlabs.com/signal-path), [SoundStage](https://soundstagesimplifi.com/index.php/feature-articles/263-little-colored-lights-drilling-down-in-roon), *read*) | Its words judge: MP3 owners object to "Low quality" as "sniffy audiophile snobbery" ([forum](https://community.roonlabs.com/t/lose-the-pejorative-low-quality-for-mp3-and-similar/31098), *read*). ARC offline: "you're restricted to just viewing the download list", and the Downloads section vanished when the library's storage went offline ([forum](https://community.roonlabs.com/t/roon-arc-offline-not-good-enough/249550), [forum](https://community.roonlabs.com/t/local-downloads-inaccessible-in-arc-when-main-library-offline-ref-0n6bqk/323977), *read*) |
| P10 | Longplay | A wall of covers showing only complete albums. Sort orders with a point of view, such as "Negligence" for forgotten favourites. The queue holds albums, and album shuffle takes over when it ends. A widget of covers that play on tap. Mac: mini player, AppleScript ([MacStories](https://www.macstories.net/reviews/longplay-2-0-an-album-oriented-apple-music-player-with-loads-of-new-features/), [Six Colors, 2025](https://sixcolors.com/post/2025/07/next-album-up-longplay-comes-to-the-mac-at-last/), *read*) | Can't AirPlay from the Mac app. Albums only |
| P11 | Subsonic clients | play:Sub: "Cached audio is upgraded to a better bitrate when available", and "Download music to keep it, or let the cache fill and trim itself" ([App Store](https://apps.apple.com/us/app/play-sub-music-streamer/id955329386), *read*). Narjo: separate streaming and download quality for Wi-Fi and cellular, and "Skip Matching Formats" for transcoding ([App Store](https://apps.apple.com/us/app/narjo/id6748359006), *read*). Amperfy: offline mode, CarPlay, gapless "for appropriate media file formats" ([README](https://github.com/BLeeEZ/amperfy), *read*). Arpeggi: SwiftUI, gapless, MP3 or Opus transcoding (Navidrome apps page, *read*) | Narjo's release notes fix "Content not playing offline when server is not reachable and iPhone is connected to Wi-Fi or Cellular". I found no reviews or forum threads for these four, only their own listings |

### Across the players

**Sound quality (P12).** Three things can differ: the file, the stream the server sends, and what the output can carry. Apple Music labels the first two and ignores the third (P1). Plexamp shows the stream but rounds an album up to its best track (P3). Roon shows all three and is the only one whose display can't flatter (P9), yet its vocabulary annoys people who own MP3s.
**So:** an honest display names all three in neutral words and never rounds up. This library has MP3 and Opus files next to the FLAC, so mixed albums aren't rare enough to ignore. And honesty includes the surprising cases: a cached original playing on cellular (P3) is good news that looks like an error unless the player says why.

**Offline (P13).** Every offline complaint I read has the same shape: the file is on the device and the app still wants the server (L7, P3, P9, P11). The second pattern is a "Downloads" area apart from the library, reduced to a flat list without search (P3, P9).
**So:** offline is the same library with some things unavailable, not a second, smaller app.

**Queue (P14).** Apple's users are confused about where "Play Next" puts things and angry when an old queue returns (P1). Longplay queues whole albums (P10). Marvis makes queueing a drag (P5).
**So:** the queue needs one visible rule for "next" and "last", a clear answer to "does playing something new replace this?", and it must survive a relaunch (P8).

**Gapless (P15).** Plexamp, Swinsian, play:Sub and Narjo all advertise it, and L8 says who suffers without it. It's expected, not a feature. Quality can change inside a queue (P3), so gapless has to hold across that change or the player has to say that it won't.

**Space on iPad and Mac (P16).** Doppler's Mac window shows navigation, content and upcoming tracks at once (P4). Longplay spends the space on covers (P10). An iPhone layout on a bigger screen got Apple called out (P2), and moving the Mac's transport to the bottom drew complaints (P1).

## 3. Away from software

| ID | Thing | What it does for the listener | Source |
|---|---|---|---|
| R1 | Cover | 12.375 inches square. It identifies the record and advertises what's on it; people find a disc by its cover faster than by its title | Wikipedia, [Album cover](https://en.wikipedia.org/wiki/Album_cover) *(read)*; L2 |
| R2 | Spine | Artist and title, readable when records are packed tight; colour helps recognition. A way to scan hundreds without pulling one out | L2 |
| R3 | Gatefold, inner sleeve, liner notes | Room for what doesn't fit the front: lyrics, credits, an essay, sometimes the label's other records. On double albums, one disc in each half. The signed essay is "a custom that has largely died out", except in reissues and box sets | Wikipedia, [Gatefold](https://en.wikipedia.org/wiki/Gatefold), [Liner notes](https://en.wikipedia.org/wiki/Liner_notes) *(read)* |
| R4 | Obi | A paper strip folded over the left edge of Japanese releases. Information sits beside the artwork instead of on it | Wikipedia, [Obi](https://en.wikipedia.org/wiki/Obi_(publishing)) *(read)* |
| R5 | Run-out etching | The matrix number, the cut number ("12345-3" is the third cut of that side), the pressing plant, the cutting engineer's initials, sometimes a message such as "A Porky Prime Cut". It tells you which exact copy you hold and who made it | Wikipedia, [Matrix number](https://en.wikipedia.org/wiki/Matrix_number) *(read)* |
| R6 | Hi-fi displays | A VU meter's needle rises in 300 ms, so it shows an average, and playback gear carries it "for aesthetics". A magic eye shows signal strength so you can tune by sight. A Chord Mojo glows a colour per sample rate; What Hi-Fi calls it "convoluted colour coding" that needs the manual | Wikipedia, [VU meter](https://en.wikipedia.org/wiki/VU_meter), [Magic eye tube](https://en.wikipedia.org/wiki/Magic_eye_tube) *(read)*; [What Hi-Fi](https://www.whathifi.com/reviews/chord-mojo-2) *(read)* |
| R7 | Printed discographies | The Penguin Guide gives each disc its label and catalogue number, the musicians, the month and year of recording, then a review; it marks a "core collection" and the authors' own favourites. A sessionography orders music by recording session instead of by release | Wikipedia, [The Penguin Guide to Jazz](https://en.wikipedia.org/wiki/The_Penguin_Guide_to_Jazz), [Discography](https://en.wikipedia.org/wiki/Discography) *(read)* |
| R8 | Browsing | People scan faces in a wallet and spines in a tower. One participant kept visiting shops although he could phone: "it's important to go and press the flesh" | L2 |

**So, what players lost.** A record answers "what exactly is this, and who made it" on the object itself (R3, R5, R7); players show a title and a year. A shelf offers two scanning speeds, spines for hundreds and faces for a few (R1, R2), where players have one grid. A sleeve keeps the art clean and puts facts next to it (R3, R4), while players print text over a blurred cover. Old hi-fi shows the signal with a physical truth you can read at a glance (R6), and the Mojo proves that the same idea fails once it needs a legend.

**So:** the run-out is the closest physical relative of "FLAC, 96 kHz, original": small, exact, about this copy, and only there for those who look. Two warnings. needle can only show credits and notes the tags really contain, and a needle bouncing to the music is decoration unless it measures something (R6).

For record shop browsing I found nothing better than the lines in L2. A 2003 shop study by Cunningham, Reeves and Britland exists, but I couldn't get its text.

## 4. Apple's platform, 26 releases

Apple's pages now document the 27 SDKs as well. Everything below is marked 26.0 or earlier on its page unless noted. All *(read)*.

### Rules from the Human Interface Guidelines

- A1. [Materials](https://developer.apple.com/design/human-interface-guidelines/materials): Liquid Glass is "a distinct functional layer for controls and navigation elements". "Don't use Liquid Glass in the content layer." Use it "sparingly" on custom controls. The clear variant is only for "visually rich backgrounds", and over bright content Apple suggests "a dark dimming layer of 35% opacity". Standard materials (ultra-thin to thick) remain for the content layer.
- A2. [Tab bars](https://developer.apple.com/design/human-interface-guidelines/tab-bars): on iPhone the bar floats at the bottom. "For tab bars with an attached accessory, like the MiniPlayer in Music, you can choose to minimize the tab bar and move the accessory inline with it when a person scrolls down." Tabs navigate; they aren't actions. On iPad the bar sits near the top and may convert to a sidebar. If content is colourful, "prefer a monochromatic appearance for tab bars".
- A3. [Sidebars](https://developer.apple.com/design/human-interface-guidelines/sidebars): "Extend visually rich content beneath the sidebar." At most two levels. On the Mac, "Avoid putting critical information or actions at the bottom of a sidebar", since people park windows with the bottom edge off screen.
- A4. [Playing audio](https://developer.apple.com/design/human-interface-guidelines/playing-audio): people expect playback to pause when headphones disconnect and to reroute without interruption when they connect. Use the system volume view and route picker, don't repurpose audio controls, and resume after a resumable interruption such as a call. [CarPlay](https://developer.apple.com/design/human-interface-guidelines/carplay): "Don't delay playback until descriptive information completes loading."
- A5. [Live Activities](https://developer.apple.com/design/human-interface-guidelines/live-activities) are for things "that have a defined beginning and end" and "don't exceed eight hours". [Widgets](https://developer.apple.com/design/human-interface-guidelines/widgets) should be glanceable, deep link to the right place, and avoid "app-like layouts".
- A6. [The menu bar](https://developer.apple.com/design/human-interface-guidelines/the-menu-bar): "Always show the same set of menu items", disabled instead of hidden. Don't depend on a menu bar extra; a Dock menu is always there. [Keyboards](https://developer.apple.com/design/human-interface-guidelines/keyboards): keep standard shortcuts, add custom ones only for the most frequent commands. Apple's Music uses Space for play and pause, Command-L to show the playing song and Option-Command-U for the queue ([Music shortcuts](https://support.apple.com/guide/music/keyboard-shortcuts-mus1019/mac)).
- A7. [Designing for macOS](https://developer.apple.com/design/human-interface-guidelines/designing-for-macos) now speaks of "a Mac with a touch display", and [Layout](https://developer.apple.com/design/human-interface-guidelines/layout) says an iPad or mirrored iPhone window can be resized freely. No layout can assume a fixed size.

### SwiftUI and system API

| ID | API as documented | What it gives | Limit |
|---|---|---|---|
| A8 | [`tabViewBottomAccessory(content:)`](https://developer.apple.com/documentation/swiftui/view/tabviewbottomaccessory(content:)), `tabViewBottomAccessory(isEnabled:content:)` | The mini player slot above the tab bar | iOS and iPadOS only, not macOS. The `isEnabled` form is 26.1 |
| A9 | [`tabViewBottomAccessoryPlacement`](https://developer.apple.com/documentation/swiftui/tabviewbottomaccessoryplacement) with `.inline` and `.expanded` | The accessory can show less when it sits inline in the minimised bar. Apple's own example is a music player | |
| A10 | [`tabBarMinimizeBehavior(_:)`](https://developer.apple.com/documentation/swiftui/tabbarminimizebehavior) with `.onScrollDown`, `.onScrollUp`, `.never`, `.automatic` | Tab bar shrinks while scrolling | "Minimizing is supported for tab bars on only iPhone" |
| A11 | [`TabViewStyle.sidebarAdaptable`](https://developer.apple.com/documentation/swiftui/tabviewstyle/sidebaradaptable), `TabSection`, `TabViewCustomization`, `Tab(role: .search)` | One declaration: bottom bar on iPhone, top bar that turns into a sidebar on iPad, "macOS and tvOS always show a sidebar" | For a sidebar only, the guidelines point to `NavigationSplitView` |
| A12 | [`glassEffect(_:in:)`](https://developer.apple.com/documentation/swiftui/view/glasseffect(_:in:)), `Glass` (`.regular`, `.clear`, `.identity`, `.interactive()`, `.tint(_:)`), `GlassEffectContainer`, `glassEffectID(_:in:)`, button styles `.glass` and `.glassProminent` | Glass on custom controls, and shapes that merge and morph | See A1: controls only, sparingly |
| A13 | [`backgroundExtensionEffect()`](https://developer.apple.com/documentation/swiftui/view/backgroundextensioneffect()), `scrollEdgeEffectStyle(_:for:)`, `safeAreaBar(edge:alignment:spacing:content:)`, `ToolbarSpacer` | Artwork mirrored and blurred under a sidebar; legible bars over scrolling content; custom bars that take part in the edge effect | |
| A14 | [`matchedTransitionSource(id:in:)`](https://developer.apple.com/documentation/swiftui/view/matchedtransitionsource(id:in:)) with `navigationTransition(.zoom(sourceID:in:))` | A cover that grows into its album page | The zoom transition's page lists iOS, iPadOS, tvOS, visionOS and watchOS, not macOS |
| A15 | [`MPNowPlayingInfoCenter`](https://developer.apple.com/documentation/mediaplayer/mpnowplayinginfocenter), `MPRemoteCommandCenter` | Lock Screen, Control Center, media keys, headphones, CarPlay | The system draws these. needle supplies metadata and commands |
| A16 | [`MPMediaItemAnimatedArtwork`](https://developer.apple.com/documentation/mediaplayer/mpmediaitemanimatedartwork), keys `MPNowPlayingInfoProperty1x1AnimatedArtwork` and `MPNowPlayingInfoProperty3x4AnimatedArtwork` | Moving artwork on the Lock Screen, new in 26 | Needs a video per album. The system shows the still under Reduce Motion, Low Power Mode or low data |
| A17 | [`AudioPlaybackIntent`](https://developer.apple.com/documentation/appintents/audioplaybackintent), WidgetKit | Play and pause from a widget without opening the app | |
| A18 | `Commands`, `CommandMenu`, [`keyboardShortcut(_:modifiers:)`](https://developer.apple.com/documentation/swiftui/view/keyboardshortcut(_:modifiers:)), `MenuBarExtra`, `Window`, `inspector(isPresented:content:)` | Mac menus, shortcuts, a menu bar item, a single extra window, a trailing panel | `MenuBarExtra` and `Window` are Mac scenes |

**So:** the phone's mini player is a solved system slot (A2, A8 to A10), and fighting it would cost the native feel. The Mac has no such slot. needle has to decide where its transport lives there, and A3 with P1 says where it shouldn't.

**So:** a Live Activity fits album listening badly (A5). The Lock Screen and Dynamic Island already carry Now Playing through A15, so needle's room on the Lock Screen is metadata, artwork and possibly A16, and its own design starts inside the app.

**So:** the cover-to-album zoom (A14) is free on iPhone and iPad and absent on the Mac. The transition between album and Now Playing, which the brief names as a place to go beyond the defaults, needs its own answer per platform.

**Apple Design Award winners** ([2026](https://developer.apple.com/design/awards/), [2025](https://developer.apple.com/design/awards/2025/), *read*, Apple's own citations)

- A19. grug (2026, Delight and Fun): "it's the scribbled design that really pops", down to a "hand-drawn status bar", with "no login, no cloud syncing, nothing extraneous".
- A20. (Not Boring) Camera (2026 finalist): "giant buttons and haptic scroll wheels", and the team's secret is to "ensure the products excel in all other areas too".
- A21. Tide Guide (2026, Visuals and Graphics): adopts Liquid Glass and custom animation "tying nicely into the aquatic theme". Moonlitt (2026, Interaction) is praised for "best-in-class Liquid Glass integration" across five platforms.
- A22. Denim, a playlist cover maker (2025 finalist): "smooth scroll transitions", "custom haptics", depth effects. Vocabulary (2025 finalist): "A subtle example of excellence", carried by consistent illustration and balanced type.
- A23. Guitar Wiz (2026, Inclusivity): VoiceOver speaks pitch and finger positions, plus Dynamic Type, Increased Contrast and Differentiate Without Color.

**So:** the winners don't out-decorate the system. Each has one idea from its own subject, carried into small places (A19, A21), haptics tied to a physical metaphor (A20, A22), and system materials used as intended. No music player is among the 2025 or 2026 entries I read, so there's no award-level model to copy.

## 5. Accessibility

- X1. Large text. The [guidelines](https://developer.apple.com/design/human-interface-guidelines/accessibility) *(read)* ask for text that can grow "by at least 200 percent". Defaults are 17 pt on iOS (11 minimum) and 13 pt on macOS (10 minimum). From [Typography](https://developer.apple.com/design/human-interface-guidelines/typography) *(read)*: "macOS doesn't support Dynamic Type", truncation should stay minimal at large sizes, and layouts should stack when a row gets tight. API: `dynamicTypeSize(_:)`, `accessibilityShowsLargeContentViewer()` for bar items that can't grow.
- X2. VoiceOver. Apple's own example at [WWDC19](https://developer.apple.com/videos/play/wwdc2019/254/) *(read)* is a music player: say "Play", not "Play song". The [App Store's criteria](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/voiceover-evaluation-criteria) *(read)* want concise labels without the control type. The [VoiceOver guidelines](https://developer.apple.com/design/human-interface-guidelines/voiceover) *(read)* add: group related elements, hide decorative images, announce layout changes, support the rotor. API: `accessibilityAdjustableAction(_:)` for a scrubber, `accessibilityRepresentation(representation:)` for custom controls. AppleVis lists lyrics in Apple's Music as not accessible, March 2026 (*snippet*). I found no AppleVis review of any third-party player in section 2.
- X3. Contrast. 4.5:1 up to 17 pt and 3:1 from 18 pt or bold; "Convey information with more than color alone" (guidelines, *read*). Glass and materials change under Reduce Transparency and Increase Contrast (A1). The Apple Music image in P1 shows what happens to grey text on a translucent bar.
- X4. Motion. [Motion](https://developer.apple.com/design/human-interface-guidelines/motion) *(read)*: "Make motion optional", "Let people cancel motion", and "generally avoid adding motion to UI interactions that occur frequently". API: `accessibilityReduceMotion`.
- X5. One hand. Steven Hoober's [street study](https://www.uxmatters.com/mt/archives/2013/02/how-do-users-really-hold-mobile-devices.php) *(read)*: 1,333 observations, 780 people touching the screen, 49% of them with one hand, and people change grip constantly. Old, and phones grew since. Apple: controls of 44 by 44 pt (28 minimum) on iOS and 28 by 28 (20 minimum) on macOS, "Offer alternatives to gestures", and avoid things that vanish on a timer. [WCAG 2.2](https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html) *(read)* sets 24 by 24 CSS pixels as its floor.

**So:** the hard cases are specific to a player. Text over artwork whose colours nobody chose (X3). A Now Playing screen at the largest text size with a very long title (X1). A scrubber and a queue that work without dragging (X2, X5). A quality display that must not rely on colour, which rules out Roon's light and the Mojo's glow as the only signal (P9, R6, X3). Skip, the most frequent action in the app (L3), is exactly where Apple says not to add motion (X4).

## 6. What the library itself holds

Counted over the server's API on 2026-12-29. This decides what a design can lean on.

- **Nothing to read.** No album has a record label or release type. No song has credits, a composer, a work, or ReplayGain values. The songs that were sampled had no lyrics.
- **Dates and genres are there for most.** Most albums have a year, an original release date and a genre. Some have none.
- **Many albums are small.** A good share hold one song or a handful. A few are very long, and some have several discs.
- **Few artists, unevenly spread.** Most have one album, a few have ten or more.
- **Covers.** Nearly all have one. They differ in size, and some are clearly not square.
- **Titles.** Most are short, but some song titles are far wider than any row. A good number use a script other than Latin, or symbols.
- **Sound.** FLAC at 44.1 kHz and 16 bit is the rule. Some songs have 24 bit. Albums rarely mix file types, depths or rates.

**So:** credits, notes and lyrics can only be a bonus where another library has them. What this one does have is covers, titles, lengths, order, dates, formats, and what needle itself remembers about listening.

## 7. Tensions a design has to resolve

1. **The album as an object, against "just play something".** L2, P6 and P10 argue for covers and whole albums. L1 says a fifth of listening starts with shuffle and that people want few decisions; P6's reviewer left an album-only app for that reason.
2. **Telling the truth about sound, against a calm screen.** Three layers can differ (P12). Showing all of them all the time is a dashboard, hiding them is Apple's badge (P1), a colour code needs a legend (R6), and the words can insult a third of the library (P9).
3. **The cover as the hero, against legibility and the glass rules.** R1 and L2 say the cover is how people recognise music. A1 keeps glass off content and asks for dimming over bright images, and X3 with P1 show what text on artwork does.
4. **One app, three devices.** The tab accessory and the zoom transition don't exist on the Mac (A8, A14). The Mac wants menus, shortcuts and several panes at once (A6, P4, P16), and a window is never a fixed size (A7).
5. **Offline without homework.** People won't plan downloads (L7), a separate Downloads place gets forgotten and crippled (P13), and yet the owner asked for downloads and preloading. Automatic and explicit have to live in one library.
6. **A queue that's simple and still predictable.** P14: albums or songs, replace or append, and what "next" means when something is already next.
7. **Depth, against what the tags hold.** Records answer "who made this" (R3, R5, R7). A server knows what the files' tags say. A design built on rich credits would show empty panels for all of this library (section 6).
8. **Feeling, against motion rules.** The brief wants Now Playing and its transition to carry the feeling. X4 forbids motion on frequent actions, L3 says skip is the most frequent, and the system drops animated artwork under Reduce Motion (A16).

## 8. Situations and states a player must handle well

- Opening the app: back to exactly where the music stopped, queue included (P8, L2).
- Picking an album from hundreds, by eye (L2, R1, R2), and starting something without choosing at all (L1).
- Skipping several times in a row with no wait and no stall, on a phone, one-handed (L3, X5).
- A whole album played gapless, across a change of quality mid-queue too (L8, P15).
- Signal lost mid-song, signal flapping in a tunnel, server unreachable while the phone has good internet, server up but its storage offline (L7, P9, P11). Local audio keeps playing in all four.
- Browsing and searching while offline, with everything visible and the unavailable things marked (P13).
- A cached original playing on a poor connection, a transcode playing on a good one, a mixed-format album, an MP3 among FLACs, lossless file into Bluetooth headphones, hi-res file into an output set to a lower rate (P1, P3, P12).
- Headphones pulled out, a phone call, another app taking audio, a new output route (A4).
- Coming back: what I played lately, and what I haven't played in a year (L1, P6, P10).
- Mac: everything from the keyboard and the menu bar, the window small and its bottom edge off screen (A3, A6).
- Largest text with a very long title, VoiceOver through Now Playing and the queue, Reduce Motion, Reduce Transparency, Increase Contrast (X1 to X4).
- No cover, one song, a 40-song box set across several discs (R3), nothing downloaded yet, nothing here yet.

## 9. Worth taking

- The recently played stack as a first-class place, last played on top (L2), and next to it a way to meet neglected albums (P6, P10, L1).
- Roon's structure for sound: one small permanent sign, the full path one step away (P9). Take the structure and not the colour code.
- The run-out as the model for the quality line: exact, about this copy, quiet (R5).
- The sleeve's separation of art and facts: gatefold, inner sleeve, obi (R3, R4).
- Two scanning speeds for the library, spine and face (R2, R1, R8).
- Plexamp's and play:Sub's cache behaviour: fetch ahead, keep what was played, upgrade a cached transcode when a better copy is reachable, trim by itself (P3, P11, L7).
- The session that survives a relaunch (P8), and Longplay's album-level queue with shuffle when it runs out (P10).
- Context menus as the home for power features, on every platform (P4, P6).
- The system's mini player slot on iPhone, with less in it when inline (A8, A9).
- From the award winners: one idea from the subject itself carried into small places, and haptics that belong to it (A19 to A22).

## 10. What to avoid

- A quality badge that describes the file while something else reaches the ears, or that rounds an album up (P1, P3).
- Judging words for formats, and colour as the only carrier of quality (P9, R6, X3).
- A Downloads area that's a second, poorer library, and any path that asks the server before the disk (P13, L7).
- A queue whose rules can't be seen, or that resurrects an old queue (P1, P14).
- The iPhone layout stretched onto iPad or Mac, and critical controls at the bottom of a Mac sidebar (P2, A3).
- Glass on content, text straight on artwork, grey type on translucent bars (A1, P1, X3).
- Meters, reels or needles that measure nothing (R6). Tape Deck already owns the literal cassette.
- Options instead of decisions: thirty section types and thirteen filters are what a reviewer admired and then didn't use daily (P5, P6, L1).
- A Live Activity for ordinary playback (A5), and motion on skip or play (X4).
- Panels that promise credits, notes or lyrics the tags don't have (tension 7).

## What I couldn't verify

- Apple Community threads (the lossless logo on AirPods, the Mac's sample rate, queue behaviour, macOS 26 Music complaints) need JavaScript. I saw search summaries only.
- Apple Music Classical's current state: whether it has a Mac app or offline downloads today.
- How Doppler, Marvis, Albums, Longplay, Cassette, Amperfy and Arpeggi show sound quality in the app. Their pages don't say, and I didn't install anything.
- Real user complaints about the four Subsonic clients and Cassette. I found none, which says more about their size than their quality.
- Any AppleVis review of the third-party players.
- Listening at home with good headphones, and record shop browsing: no solid study found.
- Heye and Lamont (shuffle while travelling, in L5) is cited second-hand.
- Which Now Playing surfaces macOS 26 itself draws for a third-party app. A15 lists macOS, but I didn't test it.
- MacStories reviews of Marvis, Albums and Doppler are several versions old; the apps have changed since.
