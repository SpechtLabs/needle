---
title: Troubleshooting
icon: mdi:lifebuoy
order: 9
createTime: 2026/12/30 16:00:00
permalink: /guides/troubleshooting/
---

## needle can't reach the server

- Does the address open in a browser on the same device? If you reach your server through a VPN, such as Tailscale, turn it on.
- Is the server in your home network? Look in the settings under **Privacy & Security > Local Network** whether needle may use it.
- Does your server have a certificate? Without one, the address has to start with `http://`, and a port goes at its end: `http://192.168.1.5:4533`. If you leave the beginning out, needle tries `https://`.
- Does the address start with `http://`? Apple allows that for local addresses only: an IP address, or a name that ends in `.local`. For everything else the server needs `https://`, with a certificate the device trusts.

needle keeps trying by itself. Downloads play in the meantime.

## "That address doesn't answer like a music server"

Something else is there, often a login page in front of Navidrome. needle has to reach `/rest/` without one; Navidrome checks the password itself.

## Your password has changed

On a Mac, iPhone or iPad, open the settings, choose **Use Another Server…** and type the new password. The address and the username are filled in already. As long as those two stay the same, your downloads and your queue stay too.

On Apple TV the sign-in comes back by itself, and the new password is all it needs.

## A change from another device doesn't show

needle asks the server when you return to it, and every 30 seconds while it's open. To ask right now, pull Home or a playlist down, or press <kbd>⌘</kbd> <kbd>R</kbd> on a keyboard.

New albums show once Navidrome has scanned them. Changed tags can take a quarter of an hour longer, and ratings from other apps show within a minute or two, or with the next scan if needle can't read [Navidrome's own interface](../understanding/picks.md#the-same-on-every-device). On an iPhone, pulling down **Library** fetches both at once.

## My other device isn't in the list

- Is needle open there, or playing? A phone in a pocket without music isn't reachable.
- Do both use the same account?
- On a Mac, iPhone or iPad, look at **Open now** in the settings under **Other devices**. If it says "Not available", needle found no web player at that address. [Play on another device](devices.md#set-it-up) says what's needed.

After you've updated the web player, needle notices within five minutes, or when you restart it.

## A download doesn't start

A dotted arrow means it's waiting. Downloads wait for Wi-Fi, and don't use a hotspot or mobile data. They also wait while **Stay offline** is on.

## The sound isn't lossless

Open the sound line in the player. It says what the server sent and why: a mobile connection, a slow one, a quality you chose in the settings, or a format your device can't read. [Sound and quality](../reference/sound.md) has the rules.

## The Apple TV Home Screen shows no covers

needle has to be in the top row of apps, and selected. Open it once after you've installed or updated it. If the covers still don't come, restart the Apple TV.

## A card slides into the corner of the television

tvOS does that with every music app, and we've found no way for an app to turn it off.

## Something else

[Open an issue](https://github.com/SpechtLabs/needle/issues/new) and say which device and which version of needle and Navidrome you use. Leave out your server's address.
