---
title: Install needle
icon: mdi:download
order: 1
createTime: 2026/12/30 16:00:00
permalink: /guides/install/
---

needle needs macOS 26, iOS 26 or iPadOS 26, and a server that speaks OpenSubsonic. It's made for [Navidrome](https://www.navidrome.org) and hasn't been tried with others.

## On a Mac, with Homebrew

```shell
brew install --cask spechtlabs/tap/needle
```

`brew upgrade --cask needle` brings the next version. `brew uninstall --cask needle` removes the app, and with `--zap` also its settings and the music it saved. Your playlists stay on the server.

## On a Mac, from the disk image

1. Download **needle.dmg** from the [newest release](https://github.com/SpechtLabs/needle/releases/latest).
2. Open it and drag **needle** to **Applications**.

The app is signed and notarized by Apple, and runs on Apple silicon and Intel. If you'd like to check that the file came from this repository's build:

```shell
gh attestation verify ~/Downloads/needle.dmg --repo SpechtLabs/needle
```

## On an iPhone or iPad

needle isn't in the App Store. Until it is, you build it yourself with Xcode 26.2 and your Apple account:

```shell
git clone https://github.com/SpechtLabs/needle.git && cd needle
# Apple wants every identifier to belong to one account. Use a name of your own.
grep -rl "de.specht-labs.needle" App | xargs sed -i '' 's/de\.specht-labs\.needle/com.example.needle/g'
open App/needle.xcodeproj
```

In Xcode, select the project and choose your team under **Signing & Capabilities**, for the targets **needle** and **NeedleWidgets**. Then pick your device at the top and press Run. An app built with a free account runs for seven days, and then you build it again.

## What the system asks

If your server is in your home network, macOS and iOS ask whether needle may find devices there. Without that, it can't reach the server. You can change the answer in the settings under **Privacy & Security > Local Network**.
