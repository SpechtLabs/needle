---
title: Sound and quality
icon: mdi:waveform
order: 2
createTime: 2026/12/30 16:00:00
permalink: /reference/sound/
---

## What needle asks for

Out of the box, this is what you hear:

| Connection | What plays |
| ---------- | ---------- |
| Home, or any Wi-Fi | The file as it is on the server |
| Mobile data or a hotspot | Opus, 192 kbit/s |
| Low Data Mode | Opus, 96 kbit/s |
| Too slow for that | A smaller copy |

The [settings](settings.md#sound) have one choice for home and one for mobile data, each with the file as it is, Opus at 192, 128 or 96 kbit/s, or **Best that fits**, which decides by the connection. Apple TV always uses **Best that fits**.

Two rules come before all of that. If the original is on the device, that's what plays, also on mobile data. And a file that's small already, such as an MP3 of 192 kbit/s, stays as it is, since encoding it again saves little and loses more. One of 320 kbit/s does become Opus on mobile data.

## Formats

| Format | Mac | iPhone, iPad and Apple TV |
| ------ | --- | ------------------------- |
| FLAC, Apple Lossless, MP3, AAC, Opus | As it is | As it is |
| Vorbis | As it is, 3 ms shorter at the start | An Opus copy from the server |
| APE, WMA, WavPack, DSD | An Opus copy from the server | An Opus copy from the server |

Songs join without a gap, also when their sample rates differ. Vorbis is the exception on a Mac: it loses those 3 ms at each join.

## On a Mac

needle has a volume of its own and can play on another output than the rest of the Mac. While it plays, it sets the output to the song's sample rate; you can turn that off in the settings.

## What the sound line says

The sound line in the player names the format, the sample rate and the depth of what's playing, and the reason if it isn't the original. Click or tap it in the player for all the steps; on Apple TV it's only the line. It only says what needle knows: it can't see what a Bluetooth headphone or an AirPlay speaker does with the sound afterwards.
