---
title: How the sound gets out
icon: mdi:waveform
order: 3
createTime: 2026/12/30 16:00:00
permalink: /understanding/playback/
---

Measured on 29 December 2026 with macOS 26.2 on an Apple silicon Mac and in an iOS 26.2 simulator. The signals are computed tones, so every sample can be checked against its position. Repeat it with `swift run playback-proof` in `Core/`.

## What AVPlayer does with FLAC

| Question | Measured |
|---|---|
| FLAC over HTTP with byte ranges | Plays. Starts in 160 to 200 ms on this Mac, longer the first time in the simulator |
| FLAC from a server without ranges, or without a length | Doesn't play at all, error -11850. That's what an on-the-fly transcode looks like |
| Seeking | Lands on the requested time in about 50 ms |
| Length of a FLAC | 20.062 s for a file of 20.003 s; exact with `AVURLAssetPreferPreciseDurationAndTimingKey` |
| 96 kHz, 24 bit | Plays |
| Gap between two halves of one tone in `AVQueuePlayer` | 24 to 63 ms of silence. With precise timing the second half starts 4 to 8 ms too early |

The gap comes from each item's own clock, so it's a calculation and not a recording of the loudspeaker. It was the same to within 0.05 ms in three rounds.

An album that runs through would be broken at every join, and AVPlayer never hands over the bytes, so the cache would have to fetch everything a second time. needle doesn't use it.

## What Core Audio does when needle decodes

- Core Audio reads FLAC at 44.1, 48, 96 and 192 kHz, 16 and 24 bit, without changing a sample. Seeking lands on the exact frame.
- Two decoded halves in one `AVAudioEngine` came out with 0 differing samples across the join.
- A FLAC opens while it's still arriving, as long as reads wait for missing bytes. It has to be that way: one real file carried 430 KB of cover art before its first sound.
- `AudioFileStream` takes the server's transcodes as they arrive. The first Opus packet came within 16 KB, the first MP3 packet within 4 KB, and the samples match those of the finished file.

There are catches:

- The stream parser never delivers a FLAC's last short packet (852 frames in one file). FLAC therefore goes through the waiting reader.
- Opus starts with priming samples (312 in ffmpeg's files) and ends with padding. The parser reports neither, so needle reads them from the Ogg pages and trims. Core Audio's decoder leaves out the first 120 of them (2.5 ms) without saying so; ignoring that puts every Opus song 120 samples too early.
- MP3 has the same padding. Core Audio doesn't trim it from either reader, although the LAME header says how much it is. needle reads that header. The decoder's own delay of 529 samples is already gone, so only the header's numbers count.
- AAC in ADTS frames says nothing about padding, so it can't be gapless. needle never asks the server for it.

## The engine

```text
HTTP ──► file in the cache ──► decoder ──► 32-bit float PCM ──► AVSampleBufferAudioRenderer
          (still growing)      FLAC: waiting reader                 on one AVSampleBufferRenderSynchronizer
                               Opus, MP3: stream parser
```

Every song is a file in the cache first, even when it plays at once. Playing, pre-loading and keeping are one path, and a lost connection leaves whatever has arrived.

A 32-bit float holds a 24-bit sample exactly, so the path stays lossless up to the system.

**Why the sample buffer renderer and not AVAudioEngine.** Both take our samples. The renderer accepts 44.1 kHz and 96 kHz buffers one after the other on one clock (the largest jump over 6 seconds was 0.05 ms), it buffers further ahead for AirPlay, and it rebuilds itself when the output changes. With AVAudioEngine all three would be our work. In exchange we can't read back what the renderer plays, so tests check the samples and time stamps handed to it.

**Seeking** inside what has arrived is immediate. Beyond it, needle waits for the download to get there and says so. Fetching from the middle would need a FLAC demuxer of our own; at home a whole song arrives in well under a second, and on the road needle plays much smaller Opus files.

## When the network fails

- A broken original resumes where it stopped, with a range request that also checks that the file is still the same one.
- A transcode can't be resumed, because the server makes it anew each time. needle fetches it again and goes on at the same place in the song.
- When the sound runs out, the clock stops at the last sample. Nothing is lost when it goes on.
- After 6 seconds of waiting needle either asks for a smaller copy (the network is slow) or goes to the next song that's on the device (the network is gone). Songs it passed over are marked in the queue.

## Not tested

- What leaves the loudspeaker or a converter. That needs a recording device or the system's permission to record audio.
- AirPlay, Bluetooth, CarPlay, USB converters, and a real phone.
- 96 kHz music from the real library. It has none; its highest is 48 kHz at 24 bit.

## Vorbis, and files the system can't read

macOS 26 decodes Ogg Vorbis. The number of samples is right, but its decoder leaves out the first 128 (3 ms at 44.1 kHz), measured against ffmpeg's. So Vorbis albums aren't quite gapless on the Mac. A copy from the server would encode the sound a second time, which costs more than it mends. iOS 26 refuses the file with `dta?` (tried in the simulator on 2026-12-29), while Opus and MP3 open. needle therefore asks the server for an Opus copy on iPhone and iPad. APE, WMA, WavPack and DSD files get one everywhere.
