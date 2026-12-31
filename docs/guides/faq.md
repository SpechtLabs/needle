---
title: Questions and answers
icon: mdi:help-circle-outline
order: 10
createTime: 2026/12/31 18:00:00
permalink: /guides/faq/
---

## Can needle damage my library?

It writes playlists, hearts, ratings and plays, and nothing else. Your files and their tags aren't touched. [What needle writes to the server](../reference/server.md) has the full list.

## Does it work with a port, a reverse proxy or a certificate of my own?

A port and a reverse proxy are fine, as long as `/rest/` can be reached without another login. A certificate has to be one the device trusts, so your own authority has to be installed there first.

## My server has a new address. What happens?

To needle that's another server. Playlists, hearts and ratings come back from it, but downloads have to be fetched again on each device.

## Can several people use it?

Everyone signs in with their own account on the server. One device holds one account at a time.

## Does it have lyrics, an equalizer, radio or a sleep timer?

No. There's no CarPlay app either, though a car controls needle over Bluetooth like any other player.

## Why does the same song sound different at home and on the train?

On mobile data needle asks for a smaller copy, unless the original is on the device. The sound line in the player says what you hear, and [Settings](../reference/settings.md#sound) changes it.

## What stays behind when I delete needle?

Your playlists, hearts, ratings and plays, since they're on your server. On a Mac the settings and the saved music stay as well; `brew uninstall --zap --cask needle` removes those too. The password may remain in the keychain, under the name "needle".

## When does it come to the App Store?

There's no date yet. Until then, [Install needle](install.md) has the way for each device.
