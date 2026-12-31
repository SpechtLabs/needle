---
title: What needle writes to the server
icon: mdi:server
order: 3
createTime: 2026/12/30 16:00:00
permalink: /reference/server/
---

needle uses the OpenSubsonic API with your account, so it can do what you can do.

| It writes | When |
| --------- | ---- |
| Playlists | You make, change, rename or delete one |
| Stars | You give a song a heart or take it away. needle calls these songs favorites, Navidrome calls them starred |
| Ratings | You rate a song in its menu |
| Plays | You heard half of a song, or four minutes of it. Previews don't count |

It writes nothing else: no files, no tags, no shares, no settings.

Without a connection all four wait on the device, also through a restart, and go out later.

## How often it asks

| When | What it asks |
| ---- | ------------ |
| You return to needle | Whether playlists, stars or the library changed |
| Every 30 seconds while it's open, every 5 minutes behind other windows on a Mac | The same |
| Navidrome scanned the library | All albums, once |

On an iPhone or iPad, needle asks nothing while it's in the background.

## Other servers

needle is made for Navidrome and tested against a stand-in that answers like Navidrome 0.66. Another OpenSubsonic server may work, but nobody has tried.
