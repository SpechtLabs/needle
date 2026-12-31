---
title: Your first playlist
icon: mdi:rocket-launch
order: 1
createTime: 2026/12/30 16:00:00
permalink: /getting-started/first-playlist/
---

In this tutorial you connect needle to your server, write a playlist and listen to it. It takes about ten minutes.

You need a [Navidrome](https://www.navidrome.org) server with some music on it, and needle on a Mac, an iPhone or an iPad. Without a server you can still follow along: needle comes with a library of invented music.

## Install needle

On a Mac with macOS 26 it's one command:

::: terminal Install with Homebrew

```shell
brew install --cask spechtlabs/tap/needle
```

:::

[Install needle](../guides/install.md) has the other ways, and the iPhone and iPad.

## Connect it

Open needle. It asks **Where's your music?**

::: steps

1. Type the address of your server.

   If it has no certificate, start with `http://`, for example `http://192.168.1.5:4533`. Browsers like to hide that part.

2. Type your username and your password.

3. Choose **Connect**.

:::

needle reads the names of all your albums and songs once. After that, browsing and searching don't wait for the server.

::: tip No server at hand?
Choose **Look around with invented music** instead. Nothing you do there is kept. To leave it, quit needle and open it again.
:::

## Write a playlist

:::: tabs#device
@tab Mac
Press <kbd>⌘</kbd> <kbd>N</kbd>, type a name and press <kbd>Return</kbd>. The new page is empty except for the search line.

Type a few letters of a song. The songs that match appear below it, and <kbd>Return</kbd> adds the highlighted one. The arrow keys move to another.

![A playlist, and under its last song the line with a search and the songs that match](/images/mac-playlist-light.png)

![A playlist, and under its last song the line with a search and the songs that match](/images/mac-playlist-dark.png)

Add four or five more. Added the wrong one? <kbd>⌘</kbd> <kbd>Z</kbd> takes it out again.

@tab iPhone
Open **Playlists** and tap **New Playlist**. Type a name, then tap **Make Playlist**.

Type a few letters of a song and tap it in the list. It's in.

![Adding a song on an iPhone: three letters typed, and the songs that match](/images/phone-add-light.png)

![Adding a song on an iPhone: three letters typed, and the songs that match](/images/phone-add-dark.png)

Add four or five more. Added the wrong one? Tap **Undo**, which shows for a few seconds after each song. Then tap **Done**.

@tab iPad
Tap **New Playlist** in the sidebar. Type a name, then tap **Make Playlist**.

Tap **Add a song**, type a few letters and tap a song in the list. It's in.

![needle on an upright iPad: the sidebar, a playlist, and the player on a card under it](/images/ipad-light.png)

![needle on an upright iPad: the sidebar, a playlist, and the player on a card under it](/images/ipad-dark.png)

Add four or five more. Added the wrong one? Tap **Undo**, which shows for a few seconds after each song.
::::

needle writes the playlist to your server while you work, so it's in Navidrome too.

## Listen

:::: tabs#device
@tab Mac
Press <kbd>Escape</kbd> until the search is gone, then click **Play**. The song, its controls and what comes next are at the right.

Now find something else: press <kbd>⌘</kbd> <kbd>F</kbd>, type a title and press <kbd>Return</kbd>. That song plays next, and then your playlist goes on where it was.

Click the cover to open the player.

![The player: a large cover, the controls, the next song and the line that names the sound](/images/mac-player-light.png)

![The player: a large cover, the controls, the next song and the line that names the sound](/images/mac-player-dark.png)

@tab iPhone
Tap **Play**. The song appears above the tabs.

Now find something else: open **Search**, type a title and swipe the song to the right for **Play Next**. That song plays next, and then your playlist goes on where it was.

Tap the song above the tabs to open the player.

@tab iPad
Tap **Play**. The song appears below the page, or at the right if you hold the iPad in landscape.

Now find something else: open **Search**, type a title and swipe the song to the right for **Play Next**. That song plays next, and then your playlist goes on where it was.

Tap the cover to open the player.
::::

The sound line under the controls says what you're hearing, for example "FLAC, 44.1 kHz, 16 bit, as it is on the server". Choose it to see each step from the file to your speakers.

## Where to go next

<CardGrid>
  <LinkCard icon="mdi:playlist-edit" title="Build playlists" href="/guides/playlists/" description="Moving, undoing, and other people's lists." />
  <LinkCard icon="mdi:playlist-play" title="Play and queue" href="/guides/queue/" description="What plays next, and how to change it." />
  <LinkCard icon="mdi:airplane" title="Listen offline" href="/guides/offline/" description="Before your next flight." />
  <LinkCard icon="mdi:television" title="needle on Apple TV" href="/devices/apple-tv/" description="Your new playlist on the big screen." />
</CardGrid>
