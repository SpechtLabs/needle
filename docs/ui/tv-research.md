# needle on Apple TV: what tvOS allows, and how the remote is used

Written on 30 December 2026 for the three drawn concepts in `prototype/tv/index.html`. Nothing here is built yet.

Each claim says how far I got with it. *Read* means I read the page myself, or a helper agent fetched it and reported what it says; those are marked *read by a helper*. *Snippet* means I only saw a search engine's summary of it. *Not verified* means I found nothing I'd trust, and it needs a real Apple TV. I had no device and no simulator, so every statement about how the remote feels is from documents.

tvOS 27 came out this autumn. Apple's guidelines read the same for 26 and 27 in the parts used here; where 27 differs, it says so.

## The remote

**What an app gets.** Six kinds of press: select, menu (the Back button), play/pause, and the four arrows ([UIPress.PressType](https://developer.apple.com/documentation/uikit/uipress/presstype), *read*). Swipes arrive as focus movement. The TV button, the Siri button, volume, mute and power aren't in that list, so an app can't take them; that last step is my conclusion from the list, not Apple's sentence.

**Two remotes.** The silver one (2021 and later) has a ring you press at four sides and a touch-sensitive middle. The black one (2015) has only a glass touch surface: you tap or press near an edge for a direction, and swipe ([Navigate Apple TV](https://support.apple.com/guide/tv/atvbe55a4b4e/tvos), *read*). Holding a direction to scroll fast, and circling a finger on the ring for fine control, are for the silver one only (same page).

**What Apple asks for** ([Remotes](https://developer.apple.com/design/human-interface-guidelines/remotes), *read*):

- Standard gestures for standard things. People expect the remote to behave the same in every app that isn't a game.
- Tell a press from a tap. A tap happens by accident when somebody picks the remote up or hands it over, so nothing important should hang on one.
- Back opens the parent of the screen. At the top of an app the parent is the Home Screen. Holding Back goes to the Home Screen from anywhere.
- Play/Pause plays and pauses while music or video runs.

**What Apple's own Music app does** on its Now Playing screen ([Control music playback](https://support.apple.com/guide/tv/atvbef12564e/tvos), *read*): a press left starts the song over, a press right skips to the next one, the centre or Play/Pause pauses. To move within a song you first show the playback controls and then go left or right in the timeline, or circle on the ring. The queue is a row of songs you travel along and select from. A long press on a song opens a menu with Play Next and Play Last.

So left and right for skipping isn't something needle would be inventing. It's the habit people with an Apple TV already have.

**Where it's thin.** SwiftUI's `onMoveCommand` fires for an arrow key or a tap at the edge of the remote ([doc](https://developer.apple.com/documentation/swiftui/view/onmovecommand(perform:)), *read*) and doesn't say whether it was a swipe, a tap or a press. Developers report that on tvOS 18 it missed presses from the silver remote's ring ([forum](https://developer.apple.com/forums/thread/794820), [forum](https://developer.apple.com/forums/thread/764582), *snippet*). To skip only on a real press, needle would handle presses in UIKit, and on the black remote also ask where the thumb was when the surface clicked ([forum](https://developer.apple.com/forums/thread/17857), *snippet*). *Not verified* on a device. The circling gesture has no public API that a helper could find; a forum question about it has no answer ([forum](https://developer.apple.com/forums/thread/696786), *read by a helper*). The concepts don't use it.

Apple's own advice for custom players maps left and right to skipping and up and down to the transport bar and an info panel ([Support directional remotes](https://developer.apple.com/news/?id=33cpm46r), *read by a helper*). A full-screen view that takes the directions itself is therefore a known pattern, not a trick.

## The focus system

tvOS moves a focus from item to item and the app says what's focusable; only the focus engine moves it ([About focus interactions](https://developer.apple.com/documentation/uikit/about-focus-interactions-for-apple-tv), *read*). Apple's reasons for staying inside it: the same behaviour in every app, and every input method works without extra code, now and later (same page). Its design rule is that focus doesn't move unless the person moved it ([Focus and selection](https://developer.apple.com/design/human-interface-guidelines/focus-and-selection), *read*).

A screen that reads presses itself gives that up for that screen. VoiceOver on Apple TV speaks what the focus lands on and has its own gestures on the touch surface, a rotor among them ([Use VoiceOver](https://support.apple.com/guide/tv/atvbfa4ff6cd/tvos), *snippet*). A player with nothing to focus is silent to it. That's why concept 1 has a second layout with real buttons, and why concepts 2 and 3 were drawn at all: they never leave the focus system.

## Typing, dictation, signing in

- With the remote, tvOS shows a keyboard in one line ([Virtual keyboards](https://developer.apple.com/design/human-interface-guidelines/virtual-keyboards), *read*).
- When a text field appears, an iPhone or iPad nearby that's signed in to the same Apple Account offers its own keyboard in a notification ([Apple TV guide](https://support.apple.com/guide/tv/atvb827791d6/tvos), *read*). People report that it sometimes doesn't come ([thread](https://discussions.apple.com/thread/254969176), *snippet*).
- Holding the Siri button dictates into a field. Passwords can be spelled letter by letter, and dictation isn't offered in every region ([Apple TV guide](https://support.apple.com/guide/tv/atvb16053d68/tvos), *read by a helper*).
- Finding the iPhone on the local network needs no permission prompt on tvOS ([TN3179](https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy), *read by a helper*).
- The keychain doesn't travel. An app can mark an item as synchronizable on tvOS, but tvOS doesn't sync an app's keychain through iCloud ([kSecAttrSynchronizable](https://developer.apple.com/documentation/security/ksecattrsynchronizable), *read*). The iPhone's saved server password won't be there.
- iCloud's key-value store exists on tvOS ([NSUbiquitousKeyValueStore](https://developer.apple.com/documentation/foundation/nsubiquitouskeyvaluestore), *read*). It could carry the server's address, not a secret.

**So:** the drawn sign-in lets an iPhone that's already signed in hand the Apple TV what it needs, after scanning a code or entering four digits. That's my design, not an Apple feature, and it needs a matching screen in the iPhone app. Typing stays as the second way, helped by the iPhone keyboard and dictation.

## Top Shelf

An app in the top row of the Home Screen can show its own content above the row. An extension supplies items, either as a row of focusable pictures or as a full-screen carousel, and each item carries a URL that opens the app; an item can have a play action and a separate one that only shows it ([Top Shelf](https://developer.apple.com/design/human-interface-guidelines/top-shelf), [TVTopShelfAction](https://developer.apple.com/documentation/tvservices/tvtopshelfaction), *read*). Apple asks for content people can jump into, and a static picture as a fallback.

**So:** the playlists put on last fit there, and pressing one could start it before needle's own screen has appeared. Not drawn. Picture sizes: *not verified*.

## Music in the background, and the screen saver

- "Audio" is a background mode on tvOS ([Configuring background execution modes](https://developer.apple.com/documentation/xcode/configuring-background-execution-modes), *read*). Music can go on after Back at the top level.
- The system starts a screen saver after a number of idle minutes that the owner sets. A switch, Show During Music and Podcasts, decides whether it also comes while music plays ([Adjust screen saver settings](https://support.apple.com/guide/tv/atvbfa999b99/tvos), *read*).
- Apple says most apps, audio apps included, should leave the idle timer alone ([isIdleTimerDisabled](https://developer.apple.com/documentation/uikit/uiapplication/isidletimerdisabled), *read*). Developers report that switching it off works in some tvOS versions and not in others ([forum](https://developer.apple.com/forums/thread/684097), [forum](https://developer.apple.com/forums/thread/93742), *snippet*).
- After a short idle time while audio plays, tvOS shows a full-screen Now Playing picture of its own, fed by what the app reports to the system ([WWDC22, session 110338](https://developer.apple.com/videos/play/wwdc2022/110338/), *read by a helper*). How that looks over needle's resting picture, and when it comes: *not verified*, and it could make needle's own resting picture unnecessary.

**So:** needle can't decide whether the screen saver comes. It needs a resting picture of its own that's safe to leave on for hours, and it shouldn't fight the system when the owner wants the screen saver.

## Storage

Apple's programming guide for tvOS says an app has 500 KB that surely stays (user defaults), that everything else must be something the system may delete when space is low, and that the cache directory isn't cleared while the app runs ([App Programming Guide for tvOS](https://developer.apple.com/library/archive/documentation/General/Conceptual/AppleTV_PG/index.html), *read*). That guide is archived and old. I found no newer statement from Apple, so whether the limits still hold: *not verified*. A developer found the caches survived restarts in practice ([list](https://groups.google.com/g/mobile-couchbase/c/l4LrwhsoN5A), *snippet*).

**So:** no Downloaded on the Apple TV. What must survive is small: the server, the last playlist, the place in it, the queue, and the colour of the last sleeve's edge, so the first screen is right before anything is fetched. The copy of the library and the cached songs are a convenience that may be gone.

## Sound

- Up to tvOS 26 the Apple TV put everything out at 48 kHz, whatever the file was ([Apple community](https://discussions.apple.com/thread/251731905), [developer forum](https://developer.apple.com/forums/thread/858277), *snippet*). A 44.1 kHz FLAC is resampled on the way to HDMI.
- tvOS 27 brought Hi-Res Lossless for Apple Music on the Apple TV 4K ([MacRumors](https://www.macrumors.com/2026/06/10/tvos-27-apple-music-hi-res-lossless-audio-apple-tv/), *snippet*; Apple's [lossless page](https://support.apple.com/en-us/118295), *read*, names the 3rd generation and an HDMI connection to a receiver). A streaming company asked on Apple's forum whether other apps get that path and which settings it needs. I found no answer. *Not verified*.
- An app can ask the audio session for a sample rate, in a range Apple calls device dependent and typically up to 48 kHz ([setPreferredSampleRate](https://developer.apple.com/documentation/avfaudio/avaudiosession/setpreferredsamplerate(_:)), *read*). Whether the Apple TV honours 44.1: *not verified*.
- To HomePods or over AirPlay: sources contradict each other on whether lossless or AAC goes over the air ([thread](https://discussions.apple.com/thread/252792322), [thread](https://discussions.apple.com/thread/254803259), *snippet*). *Not verified*.

**So:** the sound line on the TV says both halves and claims only what needle can read from the system: "FLAC, 44.1 kHz, 16 bit · played at 48 kHz". If a later test shows the Apple TV can follow the file's rate, the second half goes away.

## Size, type, colour

- Design for 1920 by 1080 points. Keep content 60 points from top and bottom and 80 from the sides, because TVs crop ([Layout](https://developer.apple.com/design/human-interface-guidelines/layout), *read*).
- Type: 29 points is the default and 23 the smallest. The built-in styles run from 23 (Caption 2) to 76 (Title 1). SF Pro is the system font ([Typography](https://developer.apple.com/design/human-interface-guidelines/typography), *read*). tvOS 27 added a Text Size setting up to the accessibility sizes, and Apple asks apps to use text styles and fewer columns at those sizes ([WWDC26, session 221](https://developer.apple.com/videos/play/wwdc2026/221/), *read by a helper*). The concepts are drawn at the standard size only.
- A focusable control is 66 by 66 points by default, 56 at least ([Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility), *read*).
- People sit 8 feet away or more ([Designing for tvOS](https://developer.apple.com/design/human-interface-guidelines/designing-for-tvos), *read*).
- Liquid Glass in tvOS 26 needs an Apple TV 4K of the 2nd generation or later; older boxes run tvOS 26 with the old look ([MacRumors](https://www.macrumors.com/2025/06/09/tvos-26-liquid-glass-redesign-older-models/), *snippet*). The concepts use no glass.
- Reduce Motion stops the movement of icons and posters ([Accessibility features](https://support.apple.com/guide/tv/atvbaeff85db/tvos), *snippet*).
- OLED makers name static pictures, logos and menus as the cause of image retention, and advise against bright still images ([Sony](https://www.sony.co.uk/electronics/support/televisions-projectors/articles/00173479), *snippet*).

The concepts' smallest type is 24 points, used only for the sound line. Song titles in lists are 32 to 58, the playing song 72 to 150.

## What people say about music on an Apple TV

- Apple Music's screen saver often doesn't start while its Now Playing screen shows, and two people blame it for marks on an OLED ([thread](https://discussions.apple.com/thread/254735315), [thread](https://discussions.apple.com/thread/252483086), *snippet*). Another asks for the cover to move by itself ([thread](https://discussions.apple.com/thread/255615221), *snippet*).
- Spotify's old Apple TV app had no queue, no lyrics and no dark mode, and its users said so for years; the rebuilt one was welcomed for having a queue at all ([idea thread](https://community.spotify.com/t5/Live-Ideas/Apple-TV-Spotify-app-in-desperate-need-of-an-update/idi-p/6087869), [TechRadar](https://www.techradar.com/audio/spotify/never-thought-id-see-the-day-spotify-users-are-pleasantly-surprised-with-its-latest-apple-tv-update-but-one-issue-still-remains), *snippet*).
- A swipe that skipped two songs where one was meant, in Apple Music after tvOS 16 ([thread](https://discussions-jp-prz.apple.com/thread/254358223), *snippet*).
- Plexamp has no Apple TV app. Plex's staff name moving by direction as one reason it's a big job ([forum](https://forums.plex.tv/t/plexamp-for-tvos/882093), *snippet*).
- Players for Navidrome on Apple TV exist, SubSwift and melia among them ([App Store](https://apps.apple.com/us/app/subswift/id6504658929), *snippet*). I haven't seen them run.

**So:** seeing what's next, and a screen that's safe to leave on, are what people miss most. Both are cheap to get right.

## How the remote is used

This is the model behind concept 1, The sleeve, which I recommend. Concepts 2 and 3 use the focus system only; their keys are under each drawing.

"Press" is a click: on the ring's edge, or on the black remote's surface with the thumb near that edge. A touch without a click never changes the sound.

| Input | Player | What's next | Playlists, Search | Menu | Resting picture | Text field |
|---|---|---|---|---|---|---|
| Thumb rests, or any swipe | Controls show | Scrolls, moves the focus | Scrolls, moves the focus | Moves the focus | Controls come back | The system's |
| Press left | Song starts over; within 3 s, the song before | Back to the player | Nothing | Nothing | Wakes | The system's |
| Press right | Next song | Nothing | Nothing | Nothing | Wakes | The system's |
| Left or right, held | Winds back or forward while held | Nothing | Nothing | Nothing | Wakes | The system's |
| Press up | Playlists | Row above; from the top row, the player | Row above | Row above | Wakes | The system's |
| Press down | What's next | Row below | Row below; below the last, the player | Row below | Wakes | The system's |
| Centre | Play or pause | Plays that song | Plays that playlist or song | Does it | Wakes | Opens the keyboard |
| Centre, held | Menu: heart, add to a playlist, shuffle, repeat | Menu: play next, add to queue, heart, add to a playlist | Menu: from the start, shuffle, add all to queue | Nothing | Wakes | The system's |
| Back | Home Screen. Music plays on | The player | The player; from Search, Playlists | Closes it | Wakes | Closes the keyboard |
| Back, held | Home Screen (system) | same | same | same | same | same |
| Play/Pause | Play or pause | same | same | same | same, and stays resting | same |
| Siri button | Siri (system) | same | Dictates into Search | same | same | Dictates |
| TV button, volume, mute, power | The system's | same | same | same | same | same |
| Circle on the ring | Not used | Scrolls (system) | Scrolls (system) | Not used | Not used | The system's |

Checked against the three worries:

1. **Skipping and winding.** They don't share a gesture. A press skips, a held press winds, and a swipe does neither. Apple's own player puts winding behind a first step for the same reason. The price: no fine positioning within a song. For three-minute songs I think that's right.
2. **Skipping and the focus.** On the player nothing else can take the focus, so left and right are free. In every list they belong to the focus again and never skip. Play/Pause works everywhere, so the sound can always be stopped without looking.
3. **Back.** The player is the top. Back there leaves needle, as Apple asks, and the music goes on. From any other page Back leads to the player in one or two steps.
4. **Both remotes.** The black one has no ring, so a direction is a click with the thumb near an edge, and a click in the middle is the centre. While the thumb rests there, the drawn ring lights that side, so the press is shown before it happens. This is the part most in need of a test on a device.

With VoiceOver or Switch Control on, the player shows six real buttons instead of the ring, and they don't hide. It's drawn as "With VoiceOver".

## Motion and rest

- Controls go five seconds after the last touch while music plays. Paused, they stay.
- After three minutes without a touch, the resting picture: the sleeve and the title, dimmed, drifting slowly across the screen, on the deepened colour of the sleeve. A new song changes the picture anyway.
- With Reduce Motion nothing drifts. The picture takes a new place when the song changes.
- If the owner lets the system's screen saver come during music, it comes on its own schedule, and needle doesn't stop it.

## Still open

- Every statement about the black remote's edge presses, missed ring presses and the circling gesture.
- Whether the storage limits of 2015 still hold.
- 44.1 kHz out of an Apple TV on tvOS 27 from an app that isn't Apple's, and what goes to HomePods.
- Whether the system's screen saver shows needle's song.
- How needle's resting picture and the system's own Now Playing picture meet.
- The layouts at tvOS 27's larger text sizes, which aren't drawn.
