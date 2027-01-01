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

## Find a playlist again

**Playlists** starts with the four you played last. Tap one to open it, or press its play button to put it on. On an iPhone, swipe sideways for the third and fourth. Below them is **Favorites**, with every song you gave a heart.

The rest follows by name. The menu beside **More playlists** sorts them by when you played or changed them instead, and needle remembers your choice on that device.

On a Mac or iPad, click **Playlists** in the sidebar to get there. Apple TV has [a list of its own](../devices/apple-tv.md).

## Share a playlist

Share a playlist with somebody who has an account on the same server. They find it under **Shared with you**, and every song you add turns up there within half a minute.

::: warning It takes a plugin in Navidrome
Navidrome can't share with a single person. So whoever runs your server sets up [needle-web-player](https://github.com/SpechtLabs/needle-web-player#sharing-playlists) 0.1.13 or later and its plugin first. Until then needle shows nothing about sharing.
:::

Open the playlist and press the button with the two people. Choose who gets it and what they can do:

- **Listen** lets them play it.
- **Listen and add songs** also lets them put songs in. They can take out only what they added themselves.

Once two people have added songs, each song shows a face for who added it. An orange **new** marks what came in since you last opened the playlist.

To change what somebody can do, press the same button and choose **Change**. **Stop Sharing** is there too. The playlist then goes from their needle, and the songs they added stay until you take them out.

If a playlist was shared with you and you don't want it any longer, choose **Remove from My Playlists** in its menu. It goes from your account only, and its owner keeps it. **Keep a Copy of My Own** leaves you one with the same songs, which no longer follows theirs.

Apple TV plays shared playlists. Sharing and leaving take another device.

## Playlists needle doesn't show or change

needle shows the playlists of the account you're signed in with, and those [shared with you](#share-a-playlist) in needle. Navidrome also hands out what others made public, and everybody's playlists if your account is an admin. needle leaves those out.

Playlists that Navidrome fills by rules are there to play. They say **Can't be changed here**.

## Describe a playlist

Say in a few sentences what it's for and what it should sound like, and needle writes the playlist from your library. Name a song it should be like, say what to leave out and how long it should be. Any language will do.

::: warning You need the web player's server
Your server asks the model, so there's nothing to set up on your devices. It takes [needle-web-player](https://github.com/SpechtLabs/needle-web-player#playlists-from-a-description) 0.1.4 or later with a model set up. Without one, needle doesn't show any of this.
:::

:::: tabs#device
@tab Mac

Choose **Describe a Playlist** in the sidebar, or press <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>N</kbd>. Return sends, and <kbd>⌥</kbd> <kbd>Return</kbd> begins a new line.

@tab iPhone

Tap the line under the first card on **Home**, or **+** in **Playlists**. You can dictate with the microphone on the keyboard.

@tab iPad

Choose **Describe a Playlist** in the sidebar.

@tab Apple TV

Press up in the player for your playlists, and choose **Describe a Playlist** at the top. Hold the Siri button, say what you want to hear, and choose **Done**. The screen says which language it listens in. You can also type, or use the keyboard on an iPhone nearby.

::::

The songs come in one by one. You can play them from the first one on, and **Stop** keeps what's there.

What you get is a draft. Change it by hand like any playlist, or type what's off into the line under it: "three more", "less melodic", "make it 3 hours". A bar marks the songs that came in with the last change, and a note names the ones that went out. **Undo** takes the whole change back. If the connection breaks, or the list is shorter than you asked, **Go On** adds what's missing.

**Save** puts it among your playlists. Until then it's only on this device, under **Not saved yet**: on **Home**, above your playlists, in the sidebar and below the field for the next description. It stays there until you save or discard it, also after you quit needle. If you go somewhere else, needle tells you once where it is.

On Apple TV, press the playlist to open it again, or hold to play, save or discard it. **Change It** takes the next sentence.

You can have several that aren't saved. Describe the next one while the last one is being written, and it starts by itself. The sentence under the name is saved with the playlist, as its comment on your server.

A playlist you have already can be changed the same way. Choose the pencil in the line under it, or **Change in Words** in its menu, or **Describe One Like This** for a new one.

## Get suggestions

needle can ask a language model for songs from your library that fit a playlist. If your server has a model, as for descriptions, needle asks that one. Otherwise you can choose Apple's in the settings under **Suggestions for playlists**:

| Who | What leaves your device |
| --- | ----------------------- |
| Your server's model | The playlist, and the titles, artists, albums, years, genres and lengths of your library. No sound, no files |
| Apple's model on the device | Nothing |

Then open a playlist with at least one song and choose **Suggest** under the last one, or press <kbd>⌘</kbd> <kbd>J</kbd>. What you type in the search line goes along as a wish, such as "slower, no drums". needle drops every answer that isn't in your library.
