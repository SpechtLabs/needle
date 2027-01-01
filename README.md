<div align="center">

<img src="docs/.vuepress/public/images/needle.svg" width="130" alt="">

# needle

**Your server, your songs.**

A music player for Navidrome on Mac, iPhone, iPad and Apple TV.

[Your first playlist](docs/getting-started/first-playlist.md) · [Install](docs/guides/install.md) · [Documentation](https://needle.specht-labs.de)

</div>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/.vuepress/public/images/mac-home-dark.png">
  <img src="docs/.vuepress/public/images/mac-home-light.png" alt="needle on a Mac: Home with the playlist that played last and the queue at the right">
</picture>

Many players for Navidrome start with a shelf of albums. needle starts with playlists and single songs, and puts as much care into building a playlist as into playing it.

> [!NOTE]
> needle is new. The Mac app is signed and ready to install; for iPhone, iPad and Apple TV you still have to build it yourself. Most of its tests run against a server with invented music, so keep an eye on your playlists for a while. AirPlay and suggestions from a language model haven't been tried yet.

## What you can rely on

**A playlist is a page you write on.** Under its last song is a search line. Type a few letters, press Return, and the song is in. The list stays in view the whole time.

**The queue does what you expect.** First what you play next, then what you queued, then the rest of the playlist. Playing a single song doesn't throw the playlist away.

**Your FLAC stays a FLAC.** At home needle plays the file unchanged and without gaps. On the road it asks for a smaller copy, and a line under the player says which one and why.

**Downloads are really there.** A filled arrow means the song is on the device and stays there. A downloaded playlist fetches the songs you add to it elsewhere.

**It doesn't fight your other devices.** Playlists, hearts, ratings and plays go to your server. If two devices change the same playlist, needle keeps both changes.

## What it looks like

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/.vuepress/public/images/mac-playlist-dark.png">
  <img src="docs/.vuepress/public/images/mac-playlist-light.png" alt="A playlist with the search line under its last song and the songs that match">
</picture>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/.vuepress/public/images/iphone-dark.png">
  <img src="docs/.vuepress/public/images/iphone-light.png" alt="needle on an iPhone: Home, the library, a downloaded playlist and the player">
</picture>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/.vuepress/public/images/ipad-dark.png">
  <img src="docs/.vuepress/public/images/ipad-light.png" alt="A playlist on an iPad with the player under it">
</picture>

<img src="docs/.vuepress/public/images/tv-player.png" alt="The player on Apple TV: a large cover, the title, the ring of the remote and the next song">

Every song, artist and cover in these pictures is made up.

## Get it

```bash
brew install --cask spechtlabs/tap/needle
```

Or download **needle.dmg** from the [releases](https://github.com/SpechtLabs/needle/releases) and drag needle to Applications. You need macOS 26 and a Navidrome server. No server yet? The first screen lets you look around with invented music.

[Install needle](docs/guides/install.md) also covers iPhone, iPad and Apple TV. For a browser there's [needle-web-player](https://github.com/SpechtLabs/needle-web-player).

## Documentation

| | |
| --- | --- |
| **Learn** | [Your first playlist](docs/getting-started/first-playlist.md) |
| **Your device** | [Mac](docs/devices/mac.md) · [iPhone](docs/devices/iphone.md) · [iPad](docs/devices/ipad.md) · [Apple TV](docs/devices/apple-tv.md) |
| **Do** | [Build playlists](docs/guides/playlists.md) · [Play and queue](docs/guides/queue.md) · [Listen offline](docs/guides/offline.md) · [Play on another device](docs/guides/devices.md) · [Troubleshooting](docs/guides/troubleshooting.md) |
| **Look up** | [Keys](docs/reference/keys.md) · [Sound and quality](docs/reference/sound.md) · [Settings](docs/reference/settings.md) · [What needle writes to the server](docs/reference/server.md) |
| **Understand** | [How your devices stay in step](docs/understanding/in-step.md) · [How needle picks songs](docs/understanding/picks.md) · [How the sound gets out](docs/understanding/playback.md) · [What leaves your device](docs/understanding/privacy.md) · [The design](docs/ui/design.md) |

## Work on it

The app is SwiftUI in `App/`, and everything without a view is a Swift package in `Core/`, without third-party code. You need Xcode 26.2 or newer and [mise](https://mise.jdx.dev):

```bash
mise run test       # the core, against an invented server
mise run app:mac    # the Mac app
mise run docs-dev   # this documentation, in the browser
```

[PROGRESS.md](PROGRESS.md) says what works and what nobody has tested yet.

## The family

[sleeve](https://github.com/SpechtLabs/sleeve) sorts the music, [jacket](https://github.com/SpechtLabs/jacket) puts it on an iPod, and needle plays it. None of them needs the others. In a browser, there's [needle-web-player](https://github.com/SpechtLabs/needle-web-player).

## License

[Apache 2.0](LICENSE). needle isn't part of the Navidrome project.
