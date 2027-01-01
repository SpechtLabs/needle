---
title: The design
icon: mdi:palette-outline
order: 6
createTime: 2026/12/30 16:00:00
permalink: /understanding/design/
---

needle plays the music from your own server on a Mac, an iPhone and an iPad. It's the third of a family: sleeve sorts the music, jacket fills the iPod, needle plays it.

It's made for people who listen to playlists and pick single songs. The evidence is in [the research](https://github.com/SpechtLabs/needle/blob/main/docs/ui/research.md), and how sound gets from the file to the output is in [How the sound gets out](../understanding/playback.md). The drawings are in `prototype/concepts.html`. A first design around whole albums was rejected on 29 December 2026; `prototype/index.html` and `prototype/directions.html` still show it.

## The one idea: a set list

**A playlist is a page you write on. Under its last song is a line, and what you type there becomes the next song.**

There's no search page you leave the playlist for and no sheet that covers it. You see the list while you add to it, so you know what's in and what comes after what.

- With nothing typed, the playlist has the whole page and the line sits below it.
- While you search, the playlist keeps two thirds and the results get one.
- The queue works the same way: its line stands between the songs you queued and the rest of the playlist.

## What plays next

One order, everywhere:

1. the song that's playing
2. the queue: Play Next puts a song at its top, Add to Queue at its bottom
3. the rest of the playlist or album

Playing a single song doesn't throw anything away. It's an interruption, and afterwards the music goes back to where it was. A song added to an empty queue waits until you press Play.

## The Mac

Three columns: where to go, the page, and what plays with what comes next. Below 900 points the right one gives way to a bar with the song and the transport.

| Key, in the line | What it does |
|---|---|
| Return | On a playlist: adds the song. On Queue: adds it to the queue. In Search: plays it next |
| Command-Return | Plays it next |
| Shift-Return | Adds it to the queue |
| Option-Return | Plays it now |
| Option-Space | Previews it without changing what plays |
| Up, Down, with Shift | Picks a song, or several |
| Escape | Gives back one thing: the preview, the suggestions, the text, the keyboard |

Command-Z takes back whatever was done last to a playlist or the queue, up to 50 steps. Command-F searches from anywhere, Command-L goes to the line of the open list, Command-J asks for suggestions.

Everything a key does is also in a menu or a button. Songs can be dragged within a list, onto the queue and onto a playlist in the sidebar. Double-clicking a song in a playlist plays from there.

The line says what happened, right where you typed: "Added as number 9", "Already in, number 3", with Undo or Add Again beside it. Adding a song that's already in takes a second click, because it's usually a mistake.

## Now Playing

The first entry in the sidebar, also in the View menu (Command-0), opens the player over everything else. So does a tap on the cover of the playing song.

The page takes the colour along the edge of the sleeve, so the artwork seems to run on into the room. In dark appearance that colour is deepened. The ink is black or white, whichever can be read on it. Beside the sleeve, or under it on an upright screen, stand the title, the transport, the next song and the sound line.

On the Mac, Shift-Command-F gives it the whole screen, the controls fade while the pointer rests, and Escape closes it.

## iPhone Duo

Closed, it's an iPhone with a short, wide screen; the player gives up its "Next" row there and keeps a queue button. Open, needle is a gatefold sleeve. The page somebody was on stays on the left half, nearly as wide as before, at the same place in its list. The right half has what plays and the queue, in the colour of the sleeve, and gives its room to the results while somebody adds songs. Nothing that's touched lies on the hinge.

When it opens, the right page swings out from the hinge, dark at first and lighter as it lies down, while the small sleeve flies in a bow from the bottom bar to its place there. If the player was open, its sleeve stays on the left and grows a little, and the song and the queue unfold beside it. With Reduce Motion the page fades in.

Held upright, the open screen shows one wide page, with covers beside titles. Only the size of the window decides, not the name of the device, so an iPad window of that shape gets the same.

## Home

Every device opens on Home: the playlist put on last, songs picked for today, what was played lately, favorites, albums that were hardly ever played, and what's new in the library. needle works the picks out by itself on the device; [How needle picks songs](../understanding/picks.md) says how. Playing one of the picks goes on with the others.

A heart in the player or in a song's menu makes a favorite. Hearts are the server's stars: giving one stars the song in Navidrome, taking it away removes the star, and stars from other apps show up as hearts. A change shows at once and is sent when the server can be reached. Only songs get hearts.

A song's menu also has a rating, from one to five stars. It goes to the server too. No page shows it, so there's nothing to look at for people who don't rate.

## iPad

On its side, the iPad has three parts: the sidebar, the page, and at the right what plays with the queue under it. Upright there's no room for the third part. What plays and the next songs then lie under the page, and next to an open sidebar on the smaller iPad they shrink to one bar.

Pages ask how wide they are, not which device they're on. A wide page puts the cover beside the title and shows albums and artists in several columns. While somebody adds songs to a playlist on its side, the results take the place of the queue and the list doesn't move.

## iPhone

Three tabs, and Search at the thumb: Home, Playlists, Library. The library opens as a set list, Songs, Albums, Artists and Downloaded in large type with their numbers. Under it stand the albums that came last, the newest in the colour of its sleeve. A playlist or album takes its colour from the edge of its cover. The line to add songs lies under the last song, and "+" in the bar goes there too. While somebody types, the list keeps the upper part and the results get the rest.

The player has one large cover, large controls in the middle, and one line for what comes next.

## Suggestions

Command-J gives a handful of songs from the library that could fit the playlist, each with a reason in a few words. What's typed in the line goes along as a wish, such as "slower, no drums". The songs stand where search results stand and take the same keys.

| Who's asked | What it sees | What leaves the device |
|---|---|---|
| Apple's model | About fifty songs near the playlist, because it can't hold more | Nothing |
| The server's model, if it has one | The playlist and the whole library | Titles, artists, albums, years, genres and lengths. No sound, no files |

The model gets the library in the request instead of tools to search it with. A library of a few thousand songs fits, one question is answered with one request, and the model can't overlook a song because it searched for the wrong word. The server holds the key and the address, so nobody sets up a model on each device, and nothing shows before the server says that its model answers.

needle checks every answer. A song that isn't in the library, is already in the playlist or comes up twice is dropped.

## Describing a playlist

A page with one field, and after Return that page is the playlist. There's no chat. The songs arrive in the list at an even pace, at most one every 90 milliseconds, because the network brings them in bunches. They play from the first one on.

The line under the songs takes sentences here instead of titles, and says how things stand where they were typed: that it's reading, for how long, how many songs there are, what a change did. A change is one step back, however many songs it moved. A thin bar marks what the last change brought.

What came of the last wish stands right above that line, with the way on from it: Undo after a change, Go On after a break, a stop or a list shorter than asked, Try Again with the words still there. Under the list nobody would see it. Somebody who left the page hears of it where they are.

It's a draft until somebody saves it, kept on the device. There can be several. One is written at a time, and the next description waits for it.

Nothing is saved by itself, so a draft has to be easy to find again. It's called "Not saved yet" everywhere, with its covers and how long it is. The newest one has a card on Home above what was played last, and all of them stand above the playlists, in the sidebar and right under the field for the next one. The row has the one button that page is about: Save with the playlists, Play under the field, both where there's room. Somebody who leaves for a page without any of that is told once where the list stays. A phone marks the Playlists tab with their number, in ink, since nothing is wrong.

On Apple TV a description is said, not typed. The first row of the playlists opens the system's text entry at once, with its dictation. The page that follows has the covers on the left, and on the right the songs as they come, with the buttons under them: Play, Save and Change It, which listens again. What isn't saved stands right under the first row.

The model takes ten seconds and more before the first song. After three the page says how long the last one took and that nobody has to stay. It shows no invented steps and no empty rows. Leaving the page asks nothing and stops nothing. On a phone the page goes along with the newest song until somebody scrolls, and then returns to the name.

## Offline

A button on every playlist, album and Favorites downloads it, and a song's menu does the same for one song. A small arrow marks what's downloaded, on songs, playlists and albums; a ring fills while it's on its way, and dots mean that it waits for Wi-Fi or the server. What only came with playing has no mark, because it may be gone again when somebody counts on it on a plane. A download follows its playlist: songs that are added come along, songs that are taken out are let go. The arrow asks before it removes one.

Downloaded has a page: how much of it has arrived, buttons to play it, and under them the playlists and albums somebody chose and the songs that came by themselves. It's for the look before a flight, not a second library (P13); the whole library stays there to browse. What isn't on the device is pale, and the foot of the sidebar says that the server can't be reached. Playlists can be changed all the same; they're sent when the server is back.

## Sound

Volume, the output and AirPlay stand beside the transport. On the Mac needle has a volume of its own and can play on another output than the rest of the Mac; below 100 % the steps behind the sound line say that the samples are scaled. "Add to" the open playlist stands apart from the transport, so nobody adds a song when they meant to skip it.

One line under the transport says what's playing: "FLAC, 44.1 kHz, 16 bit, as it is on the server" or what was sent instead, and why. The steps from the file to the output are behind it. The line only claims what needle knows, and never says low, high or best (P9).

## Look

- **Type.** SF Pro. Names of playlists, pages and the playing song are in its bold condensed cut, as on sleeve's spines. Times in tabular figures.
- **Colour.** Orange (`#D94E00` in light, `#FF8A47` in dark) means "this song is playing" and nothing else. Three small bars say the same as a shape. Buttons and selections are ink and grey.
- **Covers** are square: one that isn't, like the wide picture of a video, shows its middle. Nothing is printed on them, with no shadow and no blurred copy behind.
- **Progress** is one unbroken line.
- **Motion.** The page divides when a search starts. Nothing else moves by itself.

## Quality, cache and downloads

- **At home** needle plays the file, byte for byte. On the Mac it also sets the output to the song's sample rate while it plays.
- **On a network that costs money** it asks for Opus at 192 kbit/s. **In Low Data Mode** it's 96. If the measured speed can't carry the copy, it takes a smaller one.
- **A small MP3 stays an MP3.** Encoding it again saves little and loses more. One of 320 kbit/s becomes Opus on mobile data.
- **What's on the device wins.** A cached original plays on mobile data too, and the sound line says why.
- **Room.** What you keep stays. The rest may take 20 GB and leaves in the order in which it was last heard.
- **A lost connection** never stops music that's here. If the next song isn't, needle goes on to the next one that is.

## What needle leaves out

No equaliser, visualiser, lyrics, social features or radio, and no advertising on the home page. On the server it writes playlists, hearts, ratings and plays, and nothing else.

## Widgets

"Now Playing" takes the colour of the sleeve's edge, as the player does, and has play and next. "Playlists" shows the ones put on last; its button plays one, a tap on the name opens it. The app writes what they show, so a widget never talks to the server and knows neither its address nor a key.
