---
title: Install needle
icon: mdi:download
order: 1
createTime: 2026/12/30 16:00:00
permalink: /guides/install/
---

needle needs a server that speaks OpenSubsonic. It's made for [Navidrome](https://www.navidrome.org) and hasn't been tried with others.

| Device | System | How you get it |
| ------ | ------ | -------------- |
| Mac, Apple silicon or Intel | macOS 26 | Homebrew or a disk image |
| iPhone, iPad | iOS 26, iPadOS 26 | Build it with Xcode |
| Apple TV | tvOS 26 | Build it with Xcode |

needle isn't in the App Store yet, which is why the last two take more work. There's no date for that.

:::::: tabs
@tab Mac
The quickest way is Homebrew:

::: terminal Install with Homebrew

```shell
brew install --cask spechtlabs/tap/needle
```

:::

`brew upgrade --cask needle` brings the next version. `brew uninstall --cask needle` removes the app, and with `--zap` also its settings and the music it saved. Your playlists stay on the server.

Or take the disk image:

:::: steps

1. Download **needle.dmg** from the [newest release](https://github.com/SpechtLabs/needle/releases/latest).

2. Open it and drag **needle** to **Applications**.

::::

The app is signed and notarized by Apple. If you'd like to check that the file came from this repository's build:

```shell :no-line-numbers
gh attestation verify ~/Downloads/needle.dmg --repo SpechtLabs/needle
```

@tab iPhone and iPad
You need a Mac with Xcode 26.2 or newer and an Apple Account.

::::: steps

1. Get the code, and give the app an identifier of your own: put your name in place of `yourname`. It can be anything that's yours, since Apple lets each one belong to a single account.

   ```shell :no-line-numbers
   git clone https://github.com/SpechtLabs/needle.git && cd needle
   scripts/use-own-id.sh com.yourname.needle
   open App/needle.xcodeproj
   ```

2. In Xcode, open **Xcode > Settings > Accounts** and add your Apple Account, if it isn't there.

3. Click **needle** at the top of the left sidebar. Under **Signing & Capabilities**, choose your team for the targets **needle** and **NeedleWidgets**.

4. Connect the iPhone or iPad. If it hasn't been used for this before, turn on **Settings > Privacy & Security > Developer Mode** there and let it restart.

5. Next to the **Run** button, choose the scheme **needle** and your device. Then press **Run** (the triangle, or <kbd>⌘</kbd> <kbd>R</kbd>). Xcode may download its iOS support first, which takes a while.

:::::

With a free account, you have to trust your own certificate the first time, on the device under **Settings > General > VPN & Device Management**. The app then runs for seven days; after that, press **Run** again. Your downloads stay.

@tab Apple TV
You need a Mac with Xcode 26.2 or newer and an Apple Account, on the same network as the Apple TV.

::::: steps

1. Get the code, and give the app an identifier of your own: put your name in place of `yourname`. It can be anything that's yours, since Apple lets each one belong to a single account.

   ```shell :no-line-numbers
   git clone https://github.com/SpechtLabs/needle.git && cd needle
   scripts/use-own-id.sh com.yourname.needle
   open App/needle.xcodeproj
   ```

2. In Xcode, open **Xcode > Settings > Accounts** and add your Apple Account, if it isn't there.

3. On the Apple TV, open **Settings > Remotes and Devices > Remote App and Devices** and leave that page open. In Xcode, open **Window > Devices and Simulators**, choose the Apple TV and type the code it shows.

4. Click **needle** at the top of the left sidebar. Under **Signing & Capabilities**, choose your team for the targets **needleTV** and **NeedleShelf**.

5. Next to the **Run** button, choose the scheme **needleTV** and your Apple TV. Then press **Run** (the triangle, or <kbd>⌘</kbd> <kbd>R</kbd>). Xcode may download its tvOS support first, which takes a while.

:::::

We've only installed it with a paid developer account. Whether a free one is enough for Apple TV, we don't know.
::::::

## Local network permission

If your server is in your home network, the system asks whether needle may find devices there. Without that, it can't reach the server. You can change the answer in the system's settings under **Privacy & Security > Local Network**.

## What's new

[Releases](../reference/releases.md) lists every version and what changed in it.

## In a browser

For a device that isn't on this list there's [needle-web-player](https://github.com/SpechtLabs/needle-web-player), a small container that runs next to Navidrome.
