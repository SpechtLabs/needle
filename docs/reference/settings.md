---
title: Settings
icon: mdi:tune-variant
order: 4
createTime: 2026/12/31 18:00:00
permalink: /reference/settings/
---

On a Mac, choose **needle > Settings** or press <kbd>⌘</kbd> <kbd>,</kbd>. On an iPhone or iPad, tap the gear. Each device has its own settings. Apple TV has none.

## Server

| Setting | Default | What it does |
| ------- | ------- | ------------ |
| Use Another Server… | | Asks for the address and the account, with both filled in |
| Stay offline | Off | needle plays only what's on the device and doesn't talk to the server. Your changes wait. It's off again when you restart needle |

If only your password has changed, choose **Use Another Server…**, type the new one, and nothing is lost.

::: warning Another server starts afresh
With another address or another username, downloads, the queue and changes needle hasn't sent yet go away on this device. What's on the server stays.
:::

## Sound

| Setting | Default | When it counts |
| ------- | ------- | -------------- |
| At home | Best that fits | On Wi-Fi and cable |
| On mobile data | Opus, 192 kbit/s | Also on a hotspot. In Low Data Mode needle asks for 96 kbit/s, whatever you chose |

Both offer the same choices: **Best that fits**, **The file as it is**, or Opus at 192, 128 or 96 kbit/s. [Sound and quality](sound.md) explains what they mean.

## On this device

| Setting | Default | What it does |
| ------- | ------- | ------------ |
| Room for music saved while playing | 20 GB | From 5 to 200 GB. When it's full, the songs you haven't heard for longest leave first. Downloads don't count |
| Download the file as it is | On | Turned off, lossless files are downloaded as Opus at 192 kbit/s and take much less room. An MP3 or AAC stays as it is |
| Fetch playlists and albums you played lately | On | Happens on Wi-Fi only, and in at most half of the room above |
| Remove What Was Saved While Playing… | | Empties that room. Your downloads stay |

The same section shows how much your downloads take, and how much of the room is in use.

## Other devices

| Setting | Default | What it does |
| ------- | ------- | ------------ |
| Web player's address | Same as the server | Where your devices find each other, so that [one can control the other](../guides/devices.md) |

**Open now** lists the devices needle is open on. "Not available" means that no web player answers at this address, or only an old one.

## Suggestions for playlists

**Ask** is set to **Nobody**. You can choose Apple's model on the device, or **Claude, or a server of your own**; [Get suggestions](../guides/playlists.md#get-suggestions) says what each one gets to see.

The last choice needs three more things:

| Setting | What goes in |
| ------- | ------------ |
| Address | Claude's is filled in. Another one has to speak Claude's Messages API |
| Model | A Claude model is filled in |
| Key | One from your own account there. Whoever runs it bills you. needle keeps it in the keychain |

## Never suggested

This section only shows once you've chosen **Never** for a song or an artist. It lists them, and **Suggest Again** takes it back on all your devices. On Apple TV you do that in the song's menu.

## Playing <Badge type="info" text="Mac" />

| Setting | Default | What it does |
| ------- | ------- | ------------ |
| Set the output to the song's sample rate | On | Turned off, macOS converts the sound to the rate the output is set to |
