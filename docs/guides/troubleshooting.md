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
- Does the address start with `http://`? That only works inside your own network. From outside, the server needs `https://`.

needle keeps trying by itself. Downloads play in the meantime.

## "That address doesn't answer like a music server"

Something else is there, often a login page in front of Navidrome. needle has to reach `/rest/` without one; Navidrome checks the password itself.

## A change from another device doesn't show

needle asks the server when you return to it, and every 30 seconds while it's open. To ask right now, pull the page down, or press <kbd>⌘</kbd> <kbd>R</kbd> on a Mac.

New albums show once Navidrome has scanned them. Changed tags can take a quarter of an hour longer, and ratings from other apps arrive with the next scan. Pulling down the library fetches both at once.

## A download doesn't start

A dotted arrow means it's waiting. Downloads wait for Wi-Fi, and don't use a hotspot or mobile data. They also wait while **Stay offline** is on.

## The sound isn't lossless

Open the line under the player. It says what the server sent and why: a mobile connection, a slow one, a quality you chose in the settings, or a format your device can't read. [Sound and quality](../reference/sound.md) has the rules.

## Something else

[Open an issue](https://github.com/SpechtLabs/needle/issues/new) and say which device and which version of needle and Navidrome you use. Leave out your server's address.
