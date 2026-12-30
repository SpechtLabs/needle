---
title: How your devices stay in step
icon: mdi:sync
order: 1
createTime: 2026/12/30 16:00:00
permalink: /understanding/in-step/
---

Your playlists live on the server. Each device has a copy, so that a list opens at once and can be changed without a connection.

## Changes go out right away

When you add a song, the page shows it at once and the server hears about it half a second later. If the server can't be reached, the change waits, however long that takes.

## Changes come in by themselves

needle asks when you come back to it, and every 30 seconds while you're there. A page that's open changes under your eyes. If you'd selected songs in it, needle clears the selection, so that you don't delete the wrong one.

## Two devices change the same list

Say you add a song on the phone, on a train, and take another one out on the Mac at home. Many players keep the version that arrives last. needle compares both with the one they started from:

- A song that either device added is in.
- A song that either device removed is out.
- For the order, the device that's sending wins.

If one device deletes a playlist while the other one changes it, the changes win and the playlist comes back. A list you've worked on is worth more than a tidy sidebar.

## An answer that gets lost

Sometimes the server takes a change and the connection breaks before it can say so. needle looks at what the server has before it sends anything twice, so a new playlist isn't made two times and a play isn't counted double.
