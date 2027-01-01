---
title: Play on another device
icon: mdi:cast-audio-variant
order: 4
createTime: 2027/01/01 12:00:00
permalink: /guides/devices/
---

The Apple TV plays, and the phone is in your hand. Pick the Apple TV on the phone, and what you tap there plays on the television.

It works between every device where needle is open and signed in to the same account: Mac, iPhone, iPad, Apple TV and the web player. You control from any of them except Apple TV. Nobody sees the devices of another account.

::: warning You need the web player's server
The devices find each other through [needle-web-player](https://github.com/SpechtLabs/needle-web-player), version 0.1.4 or later. Navidrome alone can't do that.
:::

## Take over

When another device plays and this one doesn't, needle says so above the tabs on an iPhone, and next to what plays on an iPad, a Mac or in the browser. Choose **Control**.

From then on needle shows what's on over there: the song, the queue, the time. Play, skip, search, add songs or change the order as you always do. This device stays silent, and its own queue waits.

## Choose a device yourself

Open the devices button in the player. It shows up as soon as needle is open somewhere else. On a Mac the same list is under **Controls > Play On**.

| You choose | What happens |
| ---------- | ------------ |
| Another device, while music plays here | The music moves there and goes on at the same second |
| Another device that plays already | You control what it plays |
| **This iPhone**, or whatever you hold | You're back to your own queue. The other device plays on |
| **Bring the Music Here** | The other device stops, and its queue goes on here |

If the other device closes needle or loses its connection, this one goes back to its own queue after a few seconds and stays silent.

## Good to know

- needle has to be open on the other device, or playing. A phone that's locked and silent isn't in the list.
- Each device fetches the music itself, in the quality set there. Only commands go through the server.
- An Apple TV, an iPhone and an iPad keep their volume to themselves. For a Mac or a browser you can change it from here.
- While you control another device, AirPlay and the sound line are gone. They're about the sound of this one.
- Widgets and the Lock Screen always belong to the device they're on.

## Set it up

If the web player and Navidrome share one address, there's nothing to do. If they don't, open the settings on each device and enter the web player's address under **Other devices**. Apple TV has no such setting, so it needs the shared address. [The web player's README](https://github.com/SpechtLabs/needle-web-player#readme) shows how to put both behind one.

Signing in with an API key doesn't work for this, because the server can't tell from it who you are.
