---
title: Sound and quality
icon: mdi:waveform
order: 2
createTime: 2026/12/30 16:00:00
permalink: /reference/sound/
---

## What needle asks for

The settings have one choice for home and one for mobile data. **Best that fits** is set for both:

| Connection | What plays |
| ---------- | ---------- |
| Home, or any Wi-Fi | The file as it is on the server |
| Mobile data or a hotspot | Opus, 192 kbit/s |
| Low Data Mode | Opus, 96 kbit/s |
| Too slow for that | A smaller copy |

Two rules come before the table. A song that's already on the device plays from there, also on mobile data. And an MP3 is never encoded again.

You can also choose the file as it is, or Opus at 192, 128 or 96 kbit/s.

## Formats

| Format | Mac | iPhone and iPad |
| ------ | --- | --------------- |
| FLAC, Apple Lossless, MP3, AAC, Opus | As it is | As it is |
| Vorbis | As it is, 3 ms shorter at the start | An Opus copy from the server |
| APE, WMA, WavPack, DSD | An Opus copy from the server | An Opus copy from the server |

Songs join without a gap, also when their sample rates differ.

## On a Mac

needle has a volume of its own and can play on another output than the rest of the Mac. While it plays, it sets the output to the song's sample rate; you can turn that off in the settings.

## What the line says

The line under the player names the format, the sample rate and the depth of what's playing, and the reason if it isn't the original. Click or tap it for all the steps. It only says what needle knows: it can't see what a Bluetooth headphone or an AirPlay speaker does with the sound afterwards.
