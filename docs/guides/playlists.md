---
title: Build playlists
icon: mdi:playlist-edit
order: 2
createTime: 2026/12/30 16:00:00
permalink: /guides/playlists/
---

A playlist is a page with a search line under its last song. What you find there becomes the next song.

## Add songs

::: tabs#device
@tab Mac
Click the search line, or press <kbd>⌘</kbd> <kbd>L</kbd>, and type part of a title, an artist or an album. <kbd>Return</kbd> adds the highlighted song.

![A playlist, and under its last song the line with a search and the songs that match](/images/mac-playlist-light.png)

![A playlist, and under its last song the line with a search and the songs that match](/images/mac-playlist-dark.png)

@tab iPhone
Tap **+** at the top of the playlist and type part of a title, an artist or an album. A tap on a song adds it, and a check mark shows which ones are in already.

![Adding a song on an iPhone: three letters typed, and the songs that match](/images/phone-add-light.png)

![Adding a song on an iPhone: three letters typed, and the songs that match](/images/phone-add-dark.png)

@tab iPad
Tap **Add a song** under the last song and type part of a title, an artist or an album. A tap on a song adds it, and a check mark shows which ones are in already.

@tab Apple TV
The television can put a song into a playlist, but not make a new one. Hold the centre of the ring on a song and choose **Add to a Playlist**.
:::

There are other ways if the song is in front of you already:

- Open its menu and choose a playlist under **Add to Playlist**, or **New Playlist** to start one with it.
- On a Mac or iPad, drag it onto a playlist in the sidebar.
- If the playing song is shown at the right, **Add to** puts it into the playlist you have open.

If you pick a song that's in the list already, needle says so and offers **Add Again**, because it's usually a mistake. The menu and dragging just add it.

## Move and remove

::: tabs#device
@tab Mac
Drag a song to its new place. Select one or several and press <kbd>Delete</kbd> to remove them.

<kbd>⌘</kbd> <kbd>Z</kbd> undoes what you did, up to 50 steps.

@tab iPhone
Choose **Edit Songs** in the **More** menu. Then drag songs by their handles, or select several and remove them together. To remove a single song, swipe it to the left.

@tab iPad
Choose **Edit Songs** in the **More** menu. Then drag songs by their handles, or select several and remove them together. To remove a single song, swipe it to the left.

With a keyboard, <kbd>⌘</kbd> <kbd>Z</kbd> undoes what you did, up to 50 steps.

@tab Apple TV
Change the order on another device. The television shows it within half a minute.
:::

Deleting a whole playlist can't be undone. It goes from the server and from your other devices as well, so needle asks first.

## Save the queue as a playlist

The song that plays and the ones you queued can become a playlist. Open **Queue** and choose **Save as Playlist…** on a Mac, or **Save…** on an iPhone or iPad.

## Playlists that belong to somebody else

You can play a playlist that another user of your server shares, and one that Navidrome fills by rules. needle says **Can't be changed here** on those, and leaves them alone.

## Get suggestions

needle can ask a language model for songs from your library that fit a playlist. It's off until you choose who's asked, in the settings under **Suggestions for playlists**:

| Who | What leaves your device |
| --- | ----------------------- |
| Apple's model on the device | Nothing |
| Claude, or a server of your own that speaks its Messages API | The playlist, and the titles, artists, albums, years and genres of your library. No sound, no files |

Then open a playlist with at least one song and choose **Suggest** under the last one, or press <kbd>⌘</kbd> <kbd>J</kbd>. What you type in the search line goes along as a wish, such as "slower, no drums". needle drops every answer that isn't in your library.
