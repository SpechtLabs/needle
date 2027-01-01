---
pageLayout: home
title: needle
externalLinkIcon: false
config:
  - type: doc-hero
    hero:
      name: needle
      text: Your server, your songs
      tagline: >-
        A music player for Navidrome on Mac, iPhone, iPad and Apple TV.
        It's built around playlists, plays the file as it is, and works on a plane.
      image: /images/needle.svg
      actions:
        - text: Your first playlist
          link: /getting-started/first-playlist/
          theme: brand
          icon: mdi:rocket-launch
        - text: Install
          link: /guides/install/
          theme: alt
          icon: mdi:download
        - text: GitHub
          link: https://github.com/SpechtLabs/needle
          theme: alt
          icon: mdi:github
  - type: custom
---

## On each device

On a Mac it's one command with Homebrew. iPhone, iPad and Apple TV aren't in the App Store yet, so you [build those with Xcode](./guides/install.md). Every device needs version 26 of its system.

::: tabs#device
@tab Mac
![needle on a Mac: Home with the playlist that played last, songs picked for today, and the queue at the right](/images/mac-home-light.png)

![needle on a Mac: Home with the playlist that played last, songs picked for today, and the queue at the right](/images/mac-home-dark.png)

Build playlists as fast as you can type. [needle on a Mac](./devices/mac.md)

@tab iPhone
![Home on an iPhone, with the playlist that played last](/images/phone-home-light.png)
![The library on an iPhone, with the newest albums](/images/phone-library-light.png)
![A downloaded playlist on an iPhone](/images/phone-downloaded-light.png)
![The player on an iPhone, with a large cover](/images/phone-play-light.png)

![Home on an iPhone, with the playlist that played last](/images/phone-home-dark.png)
![The library on an iPhone, with the newest albums](/images/phone-library-dark.png)
![A downloaded playlist on an iPhone](/images/phone-downloaded-dark.png)
![The player on an iPhone, with a large cover](/images/phone-play-dark.png)

Nearly everything the Mac does, with a thumb. [needle on an iPhone](./devices/iphone.md)

@tab iPad
![needle on an iPad on its side, with the song and the queue in a column at the right](/images/ipad-wide-light.png)

![needle on an iPad on its side, with the song and the queue in a column at the right](/images/ipad-wide-dark.png)

The sidebar of the Mac and the touch of the phone. [needle on an iPad](./devices/ipad.md)

@tab Apple TV
![The player on Apple TV: a large cover at the left, the title, the ring of the remote and the next song at the right](/images/tv-player.png)

A record sleeve on the wall, run with one thumb. [needle on Apple TV](./devices/apple-tv.md)
:::

Every song, artist and cover in these pictures is made up.

## What you can rely on

:::: card-grid
::: card title="A playlist is a page you write on" icon="mdi:playlist-edit"
Type under the last song, press Return, and the next one is in. You never leave the list.

[Build playlists](./guides/playlists.md)
:::

::: card title="The file as it is" icon="mdi:waveform"
At home needle plays your FLAC unchanged. One line in the player says what you're hearing, and why.

[Sound and quality](./reference/sound.md)
:::

::: card title="Downloads you can count on" icon="mdi:airplane"
What you download stays until you remove it. A filled arrow means the song is on the device.

[Listen offline](./guides/offline.md)
:::

::: card title="Your devices agree" icon="mdi:sync"
Playlists and hearts live on your server. What you change on the Mac appears on the phone by itself.

[How your devices stay in step](./understanding/in-step.md)
:::
::::

## Find your way

<CardGrid>
  <LinkCard icon="mdi:rocket-launch" title="Try it" href="/getting-started/first-playlist/" description="Connect, write a playlist, listen. It works without a server too." />
  <LinkCard icon="mdi:airplane" title="Take music on a trip" href="/guides/offline/" description="Download it, and check that it has arrived." />
  <LinkCard icon="mdi:keyboard" title="Stay on the keyboard" href="/reference/keys/" description="Every shortcut on the Mac and the iPad." />
  <LinkCard icon="mdi:server" title="Know what it writes" href="/reference/server/" description="Playlists, hearts, ratings and plays go to your server, and nothing else." />
  <LinkCard icon="mdi:cast-audio-variant" title="Control the Apple TV from your phone" href="/guides/devices/" description="Pick a device, and what you tap plays there." />
  <LinkCard icon="mdi:lifebuoy" title="Fix something" href="/guides/troubleshooting/" description="No connection, no lossless sound, a download that won't start." />
  <LinkCard icon="mdi:web" title="Listen in a browser" href="https://github.com/SpechtLabs/needle-web-player" description="needle-web-player, a container that runs next to Navidrome." />
</CardGrid>
