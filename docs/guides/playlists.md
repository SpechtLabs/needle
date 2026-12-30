---
title: Build playlists
icon: mdi:playlist-edit
order: 2
createTime: 2026/12/30 16:00:00
permalink: /guides/playlists/
---

A playlist is a page with a line under its last song. What you type there becomes the next song.

## Add songs

Click the line, or press <kbd>⌘</kbd> <kbd>L</kbd>, and type part of a title, an artist or an album. <kbd>Return</kbd> adds the song that's marked. On an iPhone or iPad, tap **+** at the top of the playlist.

There are other ways if the song is in front of you already:

- Open its menu and choose a playlist there.
- On a Mac or iPad, drag it onto a playlist in the sidebar.
- **Add to** in the player puts the playing song into the playlist you have open.

A song that's in the list already needs a second press, because it's usually a mistake.

## Move and remove

Drag a song to its new place. To remove one on a Mac, select it and press <kbd>Delete</kbd>; on an iPhone or iPad, swipe it to the left.

<kbd>⌘</kbd> <kbd>Z</kbd> takes back what you did, up to 50 steps.

## Save the queue as a playlist

What you put into the queue by hand can become a playlist: open **Queue** and save it under a name.

## Playlists that belong to somebody else

You can play a playlist that another user of your server shares, and one that Navidrome fills by rules. needle says **Can't be changed here** on those, and leaves them alone.

## Get suggestions

needle can ask a language model for songs from your library that fit a playlist. It's off until you choose who's asked, in the settings under **Suggestions for playlists**:

| Who | What leaves your device |
| --- | ----------------------- |
| Apple's model on the device | Nothing |
| Claude, or a server of your own that speaks its Messages API | The playlist, and the titles, artists, albums, years and genres of your library. No sound, no files |

Then press <kbd>⌘</kbd> <kbd>J</kbd> in a playlist. What you type in the line goes along as a wish, such as "slower, no drums". needle drops every answer that isn't in your library.
