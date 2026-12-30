---
title: Your first playlist
icon: mdi:rocket-launch
order: 1
createTime: 2026/12/30 16:00:00
permalink: /getting-started/first-playlist/
---

In this tutorial you connect needle to your server, write a playlist and listen to it. It takes about ten minutes.

You need a Mac with macOS 26 and a [Navidrome](https://www.navidrome.org) server with some music on it. Without a server you can still follow along: needle brings a library of invented music.

## Install needle

```shell
brew install --cask spechtlabs/tap/needle
```

[Install needle](../guides/install.md) has the other ways, also for iPhone and iPad.

## Connect it

Open needle. It asks **Where's your music?**

1. Type the address of your server, the same one you open in the browser.
2. Type your username and your password.
3. Click **Connect**.

needle reads the names of all your albums and songs once. After that, browsing and searching don't wait for the server.

No server at hand? Click **Look around with invented music** instead. Nothing you do there is kept.

## Write a playlist

Press <kbd>⌘</kbd> <kbd>N</kbd> and type a name. The new page is empty except for one line.

Type a few letters of a song. The playlist keeps the upper part of the page, and the songs that match stand below it. Press <kbd>Return</kbd> to add the first one, or pick another with the arrow keys.

![A playlist, and under its last song the line with a search and the songs that match](/images/mac-playlist-light.png)

![A playlist, and under its last song the line with a search and the songs that match](/images/mac-playlist-dark.png)

Add four or five more. Added the wrong one? <kbd>⌘</kbd> <kbd>Z</kbd> takes it out again.

needle writes the playlist to your server while you work, so it's in Navidrome too.

## Listen

Press <kbd>Escape</kbd> until the search is gone, then click **Play**. The song, its controls and what comes next stand at the right.

Now find something else: press <kbd>⌘</kbd> <kbd>F</kbd>, type a title and press <kbd>Return</kbd>. That song plays next, and then your playlist goes on where it was.

Click the cover to open the player.

![The player: a large cover, the controls, the next song and the line that names the sound](/images/mac-player-light.png)

![The player: a large cover, the controls, the next song and the line that names the sound](/images/mac-player-dark.png)

The line under the controls names the sound, for example "FLAC, 44.1 kHz, 16 bit, as it is on the server". Click it to see each step from the file to your speakers.

## Where to go next

- [Build playlists](../guides/playlists.md), for moving, undoing and other people's lists.
- [Listen offline](../guides/offline.md), before your next flight.
- [Keys](../reference/keys.md), if you liked the Return key.
