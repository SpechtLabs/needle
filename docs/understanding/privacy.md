---
title: What leaves your device
icon: mdi:incognito
order: 5
createTime: 2026/12/30 16:00:00
permalink: /understanding/privacy/
---

needle talks to your server, and to nobody else unless you ask it to. It has no account, no telemetry and no advertising. It doesn't look for updates either.

Your password is in the system's keychain. Over HTTPS or in a private network, needle also signs in to Navidrome's own interface with it, to read your plays from all devices. The picks on Home are worked out on the device, by counting; [How needle picks songs](picks.md) says how.

## Where things are

<ListCompare
  leftTitle="On your server"
  rightTitle="On your device"
  :left="[{ title: 'Your music' }, { title: 'Playlists' }, { title: 'Hearts and ratings' }, { title: 'Plays', description: 'Which song, and when it began' }]"
  :right="[{ title: 'Your password', description: 'In the keychain, as is a key for suggestions' }, { title: 'The queue', description: 'Each device has its own' }, { title: 'Downloads and saved music' }, { title: 'What you played and skipped', description: 'For the picks on Home, up to 10,000 entries' }, { title: 'Settings' }]"
/>

## The one exception

If you turn on suggestions and choose Claude or another address, needle sends the playlist and the titles, artists, albums, years and genres of your whole library there, each time you ask for suggestions. The settings say so before you turn it on. With Apple's model nothing leaves the device.

## Widgets and the Home Screen

A widget knows neither your server's address nor your password, and nor does the part that shows covers on the Home Screen of Apple TV. The app writes down what they should show.
