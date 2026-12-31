---
title: How needle picks songs
icon: mdi:shuffle-variant
order: 2
createTime: 2026/12/30 16:00:00
permalink: /understanding/picks/
---

Home proposes music out of the library somebody has. It does that by counting and comparing on the device: there's no language model and no service. The code is `Core/Sources/Library/Taste.swift`, about 200 lines.

## What it looks at

| Evidence | Counts |
| --- | --- |
| A song played to the end | 1 |
| A song played at least halfway, or for four minutes | 0.6 |
| A song left within 30 seconds for another one | -0.4 |
| Its place in a playlist | 0.7 for each playlist |
| A heart | 2.5 |
| Plays the server counted, also from other apps | 0.35 × log2(1 + plays), without the ones this device sent |
| The server's rating | +1.5 for five stars, +0.8 for four, -1.5 for one or two |

Plays and skips fade: after 45 days they count half.

## What it makes of that

The weights add up per artist, genre and decade. Each sum is divided by the square root of the number of songs there, so a genre that fills half the library doesn't win by size alone. A fourth value, company, says how much an artist shares playlists with artists that are liked.

A song's score is 42 % artist, 33 % genre, 15 % company and 10 % decade. Then three things change it:

- **Rest.** A song heard today is worth nothing today, and after three weeks half of its value is back. One that was never heard gets a bit extra.
- **News.** An album counts as new for 90 days after it came into the library, and less each day.
- **Luck.** Every song gets a number from its id and the date. It moves the score by up to a quarter, so today's mix differs from yesterday's. Until midnight it only changes if the library does, or while needle still knows little about you.

## The mix

"Picked for today" has 25 songs: at most two by one artist and one from an album, as long as the library is large enough. Four of them come from artists needle knows nothing good about ("For a change"). Without those, a taste would only ever confirm itself. Interludes under 75 seconds and mixes over 20 minutes stay out.

"Hardly played yet" lists albums of which at most a quarter was ever played, the best average score first.

Some songs say why they're there: "You like Folk", "Goes with your playlists", "New here". If the artist is the reason, the name says it already.

## What it can't do

It only knows the tags. Two songs that sound alike but share no artist, genre, decade or playlist have nothing in common for it. The weights are a judgement, checked with invented music in `TasteTests`; how well they fit a real taste shows after some weeks of listening. Every device counts for itself and learns of the other's plays only as a number from the server, so the Mac and the iPhone pick differently.
