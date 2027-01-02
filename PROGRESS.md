# Progress

needle is a music player for Mac, iPhone, iPad and Apple TV that plays from a Navidrome server. This file says where the work stands.

Since 2027-01-01 what isn't saved is found again on Home, above the playlists, in the sidebar and under the field, and leaving for another page says once where it stays (`Unsaved.swift`; the web player has the same). Apple TV can describe playlists too (`App/TV/Describe.swift`). Looked at on Mac, iPhone, iPad and in the web player, light and dark, on iPhone and iPad also with large text. `ComposerTests`, `TouchTests` and `TVTests` walk through it.

Not tried: speaking into the real remote, since the simulator takes typed words only, and whether German is understood while the Apple TV's language is English. The text entry says "Hold to dictate in English" on an English system.

## The bar with the song

Since 2027-01-02 the bar above the tabs makes room (`App/needle/Touch/PlayerBar.swift`; the web player has the same in `web/src/ui/bar.ts`). Scrolling down folds the tabs, and the bar drops between the two buttons that are left. Paused, it can be swiped down; Home keeps the song, and playing brings the bar back. On an upright iPad the card under the page goes the same way.

Why like this: Apple Music folds its bar too. YouTube Music's old swipe down also emptied the queue, so here the queue stays. In podcast apps people ask for a way to close a paused bar, and others fear losing their place, so Home keeps it.

- The system doesn't say when the tabs are folded, so `TabWatch` looks at which parts of the tab bar are visible. If a later iOS builds it differently, the bar stays above the tabs.
- Each page sets the room for the bar aside itself. Set on the navigation stack it didn't reach the list of a playlist, and the last rows lay under the bar for good.
- With VoiceOver on, the tabs don't fold: iOS 27 leaves folded ones out of the accessibility tree.
- On the outer screen of an iPhone Duo the tabs stand at the side and never fold.

`testBarFolds` and `testBarGoesWhenPaused` check it on iOS 26.2 and 27.3. Looked at on iPhone and iPad in light, on iPhone also in dark, with large text and on its side. Not tried on a real phone.

## The Playlists page

Since 2027-01-01 it starts with the four playlists played last, each with a play button (two by two; on a phone the second pair is a swipe away), then Favorites as a large card in its cover's colour, and then the rest, sorted by name, last played or last changed (`PlaylistsPage.swift`; the web player has the same). `-situation many` fills the demo with eleven playlists. Apple TV keeps its own list.

## Sharing playlists

Somebody can share a playlist with another account on the same server, to listen or to add songs as well. needle's server remembers who shares what, and a plugin inside Navidrome changes the playlist in its owner's name; both are in needle-web-player. The apps' part is `Core/Sources/AppCore/Sharing.swift`, `App/needle/Parts/Sharing.swift` and `App/Common/Faces.swift`. `-situation shared` stages it. Checked with the mock in core, touch and TV tests, and on the server's side with a throwaway Navidrome. Looked at on iPhone, iPad and Mac. The plugin has run on the owner's server since 2027-01-01. Untested: sharing a real playlist there.

The icon is a woodpecker whose beak is the needle; `App/Support/icon/draw.py` draws every version, the web player's too. Looked at in the iPhone simulator in the default, dark, clear and tinted looks, and as a tab icon at 16 pixels. The Apple TV's builds, but nobody has seen it move on a real one.

The large play button of a page pauses what it put on.

## Playlists of other accounts stay out

Navidrome lists everybody's playlists to an admin, and what others made public to everyone. Both players now show only the signed-in account's own. Copies from earlier versions go from the device, with their downloads and anything changed in them, and nothing is sent to the server. Behind a proxy the apps read the account's name from Navidrome's page. Checked with the mock in core tests and a browser check. Untested: the real server behind its proxy, and sign-in with an API key, where the server doesn't tell the name and nothing is left out.

## Works

Everything below is in `Core/`, a Swift package without third-party code. `mise run test` runs its tests in about 20 seconds; the package also builds for the iOS simulator.

- `OpenSubsonic`: the client. Three ways to sign in. Read only unless told otherwise: every call that writes throws before a request leaves.
- `Storage`: songs as files that can be read while they arrive. Resumes after a break, keeps what was asked for, trims the rest to a limit. On iPhone and iPad the system's own transfers bring kept songs, so they go on when needle is suspended or ended.
- `Playback`: decoding, the gapless player, and the choice of quality. Tested sample by sample across song joins, through breaks, offline, and with the system's renderer (silent).
- `Library`: catalogue on the device, search without a server, covers, listening history, and what to load by itself.
- `AppCore`: ties it together. The queue (current song, songs added by hand, rest of the playlist or album), playlists, session restore, lock screen, output device, the sound path. No views.
- Playlists live on the server. Changes show at once, are sent when the server can be reached, and merge when two devices changed the same playlist. The app may write playlists, hearts, ratings and plays, and nothing else; the default, also for live tests, is to write nothing.
- `Suggestions`: asks the server's model for playlists and for songs that fit one, or Apple's model for the latter, and checks the answer.
- `MockServer`: a Navidrome with 32 invented albums (`MockNavidrome`), and the HTTP server under it that can be slow or break off.
- `playback-proof`: the measurements in `docs/understanding/playback.md`.

`NEEDLE_LIVE_SERVER=<address> swift test --filter LiveTests` reads a real server and fetches one song twice, once as Opus. On 2026-12-29 the owner's whole library came in 1.4 seconds and a FLAC played after 0.11.

### The Mac app

`mise run app:mac` builds it. The design is Set list, described in `docs/ui/design.md`.

- Pages for playlists, the queue, search, songs, albums, artists, one album and one artist. A new playlist starts with its name.
- The line under a playlist and the queue, with every key in the design's table, undo, listening into a song, and suggestions.
- Checked in the demo with invented music: pictures of each page in light and dark, and key events sent through the app's own event queue. Those covered typing with a space, Return, Command-Return, Shift-Return, Option-Return, Option-Space, Shift-Down, Escape, Command-Z, Command-F and Command-L.

Staging for pictures: `needle -demo YES -open "playlist:Sunday" -do "type:salt;enter" -theme dark`.

### The iPhone and iPad app

`mise run app:ios` builds it for the simulator. Same pages and rules as on the Mac, laid out for touch.

`mise run test:touch` runs `App/TouchTests` on `needle-iPhone` and `needle-iPad`, with real touches in the demo: adding a song and taking it back, removing by swipe, moving songs in a playlist and in the queue, the player, search, a new playlist, the iPad on its side, and accessibility text size. All passed on 2026-12-30, spread over iPhone 17 Pro, 17 Pro Max, both iPad sizes and the Duo's stage. More than three simulators at once overload this Mac and make tests fail for no reason.

Two reviewers who hadn't seen the app before went through it that night, the second one in four rounds. Its last scores out of ten, for ease and beauty: iPhone 8 and 8, iPad on its side 8 and 8, iPad upright 7.5 and 7.5. Most of what it found after that is fixed too. Left as it is: sleeves keep their shape and their square corners, and Search says "Next" on its buttons, because a song there can also go to the end of the queue. A finger that slid over a song in the queue used to play it; now that takes the song out, and `testSwipeInQueue` watches over it. Tapping "Add a song to the queue" on an iPhone used to lose the keyboard, and search hid artists and albums above the first row.

### Home, picks and favorites

All three devices open on Home. "Picked for today" and "Hardly played yet" come from a score worked out on the device; `docs/understanding/picks.md` explains it, `TasteTests` checks it with the invented library. How well it fits a real taste isn't known yet: it needs some weeks of listening. Hearts are the server's stars, in both directions. One given or taken without the server waits, also through a restart, and is sent later; hearts from builds 1 to 3, which kept them on the device, are sent at the first connection. Two devices, lost answers and songs that are gone are tested against the mock.

A play goes to the server once half of the song or four minutes were heard, with the time it began. Previews don't count. Plays and ratings wait like hearts do. If the answer to a play got lost, needle looks at when the server counted the song last before it sends it again. Plays from before build 4 aren't sent. Ratings from other apps come over Navidrome's own interface within a minute; without that, after the library is read again.

Songs and artists have a Suggest menu: More Often, Less Often, Never. It's kept as stars on the server. Picks go by what the server knew when the day began, so all devices of an account find the same. `everyDevicePicksTheSame` checks that with two devices that played and skipped different songs, and that a "never" on one reaches the other. The plays and ratings of all devices come from Navidrome's own interface (`Shared.swift`), which wants the password; needle only uses it over HTTPS or in a private network. The web player can't, so its picks are its own.

If Navidrome has a plugin that analyses the music, such as AudioMuse-AI's, needle asks once a day what sounds like the twelve songs somebody likes most, and those go up. Moods and tempo from the files' tags count as well. `whatSoundsLikeALikedSongComesUp`, `moodAndTempoCountWhereTheyAreKnown` and `whatSoundsAlikeIsAskedOnceADay` check it with the invented library. AudioMuse keeps its own moods and tempo to itself, so those come from tags or not at all. No real AudioMuse has answered needle yet.

### Playlists from a description

On Mac, iPhone, iPad and Apple TV, and in the web player since 0.1.4. The server asks the model; `Composing` talks to it, `Composer` holds the drafts. Songs rated with one star and artists marked Never don't go along.

`ComposerTests` runs it against a pretend model in `MockServer`: writing, changing, undo, stopping, every kind of error, playing while songs arrive, going on after a break, another order, an app closed in the middle, several drafts, one that waits for another, the comment on the server, and what goes over the line. `testDescribe`, `testDescribeGoesOn` and `testDescribeWaits` do the whole way with real touches on an iPhone and an iPad simulator, and `testNoModelNoDescribing` checks that a server without a model shows none of it. Looked at in light and dark on all three, and with large text on iPhone and iPad. Not tried yet: a real model, a real device, VoiceOver, the iPhone Duo.

### iPhone Duo

The app has a layout for the outer and the inner screen and an animation for opening, described in `docs/ui/design.md`. It was built on a stage in an iPad simulator (`needle-Duo`, `-duo closed`, steps `unfold` and `fold`), because Xcode 26.2 has no Duo. Since 2026-12-31 it also runs in Apple's own simulator, `needle-iPhoneDuo` with iOS 27.3 and Xcode 27.3: looked at closed and open, in light, dark and with large text, and while it opens. The fold lies where needle expected it. The touch tests pass there on the outer screen. What was wrong and is fixed: the clock was hard to read on the right page, a line stood under Home's title before anybody scrolled, and long artist names were cut off. Still open:

- Builds from GitHub, such as the disk image, use the iOS 26 SDK. An iPhone app built that way stands at iPhone size in the middle of the open screen. TestFlight builds come from this Mac and Xcode 27.3 from build 15 on, and get all of it.
- Nobody has held needle on a real Duo.
- The page turns by itself when the window changes size. With `onHingeChange` it could follow the hinge.
- Half opened, as on a table, there's no special layout.

### Now Playing

The full-window player is on all three. On the Mac it closes with Escape, also in full screen, and the corner buttons fade while music plays.

### Volume and output

On the Mac needle has its own volume, and can play on another output than the rest of the Mac. On iPhone and iPad the player shows the device's volume. AirPlay is a button on all three.

### Several devices

needle on one device controls needle on another one of the same account. They talk through the web player's server (`/live`); `AppCore/Live.swift` has the words and the line, `AppCore/Elsewhere.swift` what they mean. `DevicesTests` runs two models against the mock, `testOtherDevice` takes over an invented Apple TV with real touches, and `scripts/check-app.ts` in needle-web-player lets a browser control the real app on a simulator through the real server. Staging: `-elsewhere "Living Room"`, step `control`.

Not tried yet: real devices, and the owner's server.

### Widgets

"Now Playing" (small, medium, and the lock screen on iPhone and iPad) and "Playlists" (medium, large). `testWidgets` puts both on the simulators' home screens and presses play in one. On the Mac they build, the system lists them, and the app can write their data; nobody has looked at one there yet.

### Songs that arrive without the app

Checked on `needle-iPhone` against `playback-proof serve`, the invented server as a process of its own: needle was killed with two songs on their way, the system fetched on, and the next start took in four finished songs without fetching any twice.

### Formats

The Mac decodes Vorbis, though 3 ms go missing at the start of each song. iOS doesn't open the file (tried in the simulator), so there the server makes an Opus copy and the sound line says why. The same goes for formats neither reads, such as APE and WMA.

## Documentation

`docs/` is a VuePress site like Jacket's: `mise run docs-dev` serves it, `docs-build` and `docs-check` build it and open every page in Chrome. `.github/workflows/docs-website.yml` sends it to pages.specht-labs.de, which has to know the domain needle.specht-labs.de first. The pictures come from the demo. Each device has a page of its own, and tabs follow the device somebody chose.

## Releases for the Mac

release-please keeps a pull request open with the next version and the notes, made from the commit titles. Merging it tags the release; then `.github/workflows/release.yml` builds the disk image, signs and notarizes it, adds it to the release, and writes the cask into SpechtLabs/homebrew-tap. It works like Jacket's. The version stands in `App/Version.xcconfig`, also for TestFlight.

Signing needs six secrets, listed at the top of the workflow. Without them the disk image is still published, macOS asks people to allow the app in System Settings, and the tap stays as it is. The tests build a disk image too, install it with Homebrew on GitHub's Mac, and keep it for a week. They use one Mac job, because GitHub drops jobs that find no free Mac within 15 minutes.

`scripts/package.sh` was tried here for nobody and with a development certificate, and the packaged app started both ways. With the certificate it only started under another bundle id, because this Mac's container belongs to the unsigned builds and macOS asks before another signature may use it. Version 0.1.0 was signed, notarized and put into the tap on GitHub on 30 December 2026. macOS accepts the published disk image; nobody has installed it through Homebrew yet.

## Dependencies

Renovate updates the tools and the GitHub Actions and merges its own pull requests once "CI passed" is green, with the same rules as the other SpechtLabs repositories: releases at least three days old, security fixes at once, and major versions only after a tick on the dependency dashboard. The app itself has no outside packages. Xcode isn't tracked. `.github/workflows/retry.yml` starts a run again when GitHub had no free Mac for it.

## TestFlight and pipelines

The first build, 0.1.0 (1), went to App Store Connect on 2026-12-30, from this Mac. The store name is "needle by Specht Labs", because "needle" was taken; under the icon it says "needle".

Build 0.1.0 (2) was uploaded the same night, with the rebuilt iPhone and iPad pages, Home and the iPhone Duo layout. Apple was still processing it at the last look.

Build 0.1.0 (3) has what the last review rounds found, and four fixes in the core: a late update from the player could move the queue back for a moment, two previews in a row could leave one in the history, a sync said it was done while another was still running, and "Picked for today" changed during the day.

Build 0.1.0 (4) sends hearts, ratings and plays to the server, and fixes the first bug from a real iPhone: opened from the player, the queue closed, came up again, and led back to the wrong page. `testQueueOverPlayer` walks that way.

Build 0.1.0 (5) has round swipe buttons with symbols, "Remove" in red everywhere (in a dark playlist it was white on white), and files that are always written in the order things happened.

Build 0.1.0 (6) shows what's downloaded and has a button for it; before, that was a menu item without a trace. On a phone the player now has a navigation stack of its own, so an artist or album opened from it leads back to it; on the iPad and the Mac the way back knows the player. `testDownload` and `testPlayerLeadsBack` go through both on iPhone and iPad, and the core tests cover songs, playlists and Favorites that change while they're downloaded. The Mac's way back from an album to the player was built and not clicked through. The library on a phone opens as a set list of its parts with the newest albums under it, instead of three lists behind a switch, and Downloaded has a page on every device (`testDownloadedPage`). needle asks the server on every return to the app and every 30 seconds while it's open (on a Mac every five minutes behind other windows), and pulling a page down asks at once; `changesFromElsewhereShowUpByThemselves` changes a playlist from a second device. Ratings from elsewhere only arrive with the albums, so after a scan or by pulling down the library. Downloading from a real server in the background, and playing in flight mode on a real phone, haven't been tried.

Build 0.1.2 (9) tells the system about a jump once. A scrub or "back" used to go out as a pause at the new place and as playing again about half a second later, and the owner's car went on counting from the old place. A cover that arrived late could also send an old position again. Read from the simulator's system log before and after: two messages became one. The report itself is covered by `aJumpIsToldOnceAndWithoutAPause`. No car has seen it yet.

Build 0.1.5 (15) is the first one made with Xcode 27.3. It has Suggest with "More Often", "Less Often" and "Never", the same picks on every device, and the fixes for the iPhone Duo.

Build 0.1.5 (16) adds the suggestions by sound.

TestFlight has two groups. New builds go to the developer's by themselves. "Distribution" has automatic distribution turned off, because every build sends its testers an email; it only gets releases.

- `scripts/testflight.sh dev` uploads the current commit from this Mac, for the developer.
- A GitHub release starts the job `testflight` in `release.yml`. It builds the released version for iPhone, iPad and Apple TV, uploads it, waits until Apple has processed it, and adds it to "Distribution". It stops before building if that group is missing or would get every build.
- The job needs the secrets `ASC_KEY`, `ASC_KEY_ID` and `ASC_ISSUER_ID`. The build number counts commits, so the newest build always has the highest.

needle gets a release after a major piece of work, once a day at most. The pull request with the next version stays open and collects until then.

The groups were split on 2026-12-31. Build 16 was the first one after that, and App Store Connect shows it for the developer's group only. The group script ran against a pretend App Store Connect; building without a signature and the signed export ran on this Mac. The job itself hasn't run yet: it needs the secrets `ASC_KEY`, `ASC_KEY_ID` and `ASC_ISSUER_ID`, which `scripts/testflight-secrets.sh` sets.

From April 2027 Apple only takes builds made with Xcode 27. needle builds with Xcode 26.2 and 27.3: on 2026-12-31 the core tests and the iPhone, iPad and Apple TV suites passed with 27.3 on the 26.2 simulators. GitHub's Macs only have 26.x, so releases still use 26.2.

`.github/workflows/test.yml` runs the core tests and builds both apps, for pull requests and before every release. It needs no secrets, and GitHub's Mac runners are free for public repositories. Xcode Cloud isn't set up yet. It's meant to build and sign for TestFlight; 25 hours a month come with the developer membership. The touch tests run on this Mac only.

## Good to know

- Simulators named `needle-…` belong to this project: iPhone (17 Pro), Air, ProMax, iPad (13-inch), iPad11, TV, Duo (the stage) and iPhoneDuo (Apple's, with iOS 27.3). SM-iPhone and SM-iPad don't: leave them alone.
- `App/TouchTests/Drive.swift` lets somebody use the app through commands in a file, also while the Mac is locked: `TEST_RUNNER_DRIVE=<folder>`.
- The real server is read only for tests and tools: tests never write there. The app writes what somebody does in it: playlists, hearts, ratings and plays.
- The code is public on GitHub since 2026-12-30.

## Demo folders

Until 2026-12-31 every start of the demo left some 300 MB in the app's temporary folder. 728 test runs filled the disk that way. A new demo now clears away the ones before (`DemoFolder`); on a Mac only those older than a day, since another window may be using one.

## Seen once, not explained

With the tests slowed down, `theQueueComesBackAfterARestartWithoutAServer` failed once because nothing played after the restart. It passed in the ten slowed-down runs after that. The test now says what the player was doing.

## Apple TV

The owner chose the first drawn concept, The sleeve, on 2026-12-30 (`docs/ui/prototype/tv/index.html`, research in `docs/ui/tv-research.md`). They have the newest Apple TV 4K with the silver remote and its black ring.

It's the scheme `needleTV`, with its views in `App/TV` and the same core as the other apps; `App/Common` holds what they share. It has the player with the ring, what's next, the playlists with Favorites, search, the menu for a song, the resting picture, buttons for VoiceOver and Switch Control, and signing in. Files on an Apple TV may be deleted at any time, so the server's address and the queue are kept a second time in the user defaults.

If the server refuses the password, the sign-in comes back with the address and the name filled in. With VoiceOver or Switch Control the resting picture stays away, since it would take the buttons with it.

`App/TVTests` walks through it with a simulated remote (16 tests, simulator `needle-TV`): skipping, holding to wind, up and down to the pages and back, the menu, search, Back from the resting picture to the player, and Back to the Home Screen. Looked at in light and dark.

Build 0.1.2 (9) for Apple TV went to TestFlight on 2026-12-31 and ran on the owner's Apple TV with a real library; it closed the playlists when the last one was reached. 0.1.3 (10), for Apple TV and iOS, fixes that and has the new icon. 0.1.3 (13) followed on 2026-12-31 with square covers, covers on the Home Screen, and the fixes for AAC, the keys on an iPad and a playlist made for a song. The touch and TV tests passed before it was built; five of them only did on a quiet machine, because a press right after the start gets lost under load. tvOS shows its own card in the corner at every new song; no public way to switch it off was found. The team has no registered Apple TV, so it's archived with `CODE_SIGNING_ALLOWED=NO` and signed by the export. The icons of all devices come from `App/Support/icon/draw.py`.

The player asks for the focus when it appears. Without that, the first press got lost if needle took a moment to start; the tests showed it with a start slowed by three seconds.

The Home Screen shows covers while needle is selected in the top row: the song to carry on with, then Favorites and the playlists, up to nine. A swipe up makes them full screen, with Play and More Info. The app draws the pictures and leaves them in the shared folder, and the extension NeedleShelf hands them to the system, so they're as new as the last time needle ran. Checked in the simulator with the invented music, buttons and a start from cold included. Once, after many reinstalls, the simulator showed the plain picture until it was restarted. Uploaded as TV build 11; not yet seen on the real Apple TV.

A cover that isn't square shows its middle, everywhere a cover is shown and also on the lock screen. The server shrinks by the long side, so needle asks for wide ones again in a larger size; covers that were already on the device are replaced the next time they're looked at. Tested with an invented 16:9 cover. In build 12.

An archive for the TV has to be signed ad hoc with `Support/needle-ios.entitlements` (extension first, then the app) before the export, or the shared folder is missing from the result.

Missing: a check in the pipeline, signing in by way of the iPhone as it's drawn, and larger text. Not tried by hand: every gesture on the real remote (touches, swipes, holding, presses at the edge of the ring), VoiceOver itself, what happens after the system deleted the files, and how the resting picture gets along with the system's own.

## Untested

On the Mac: VoiceOver, typing Japanese, and a library as large as the real one on the Songs page.

On iPhone and iPad: VoiceOver, a hardware keyboard, dragging songs between columns, and a real iPad. The owner runs needle on an iPhone since 2026-12-30; how it sounds, the lock screen, AirPlay and leaving the house haven't been reported on yet.

Tested with the real pointer on the Mac: moving songs in a playlist and in the queue, dropping a song on a playlist in the sidebar, and the full-screen player with Escape. Moving songs by their handles crashed the iPhone app until 2026-12-29; the row's identity depended on its position.

Suggestions from a real model. The answers in tests and pictures are prepared ones. Apple's model has never run either, because Apple Intelligence is off on this Mac. `NEEDLE_MODEL_KEY=<key> swift test --filter aRealModel` asks Claude with the invented library.

Writing playlists, stars, ratings and plays to a real Navidrome, and reading plays and ratings from its own interface. Only the mock has seen it, and the mock follows my reading of the API and of Navidrome's source.

A widget on a real Mac desktop, the lock screen widgets, choosing another output, the device volume on a real phone, and swiping needle away during a download.

AirPlay, Bluetooth, USB converters, real mobile networks, a real phone. What leaves the loudspeaker was never recorded.

Written but never run: switching the Mac's output to the song's sample rate, the keychain, and everything on the lock screen. Tests leave those off.
