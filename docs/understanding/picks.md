---
title: How needle picks songs
icon: mdi:shuffle-variant
order: 2
createTime: 2026/12/30 16:00:00
permalink: /understanding/picks/
---

Home proposes music out of the library somebody has. It does that by counting and comparing on the device: there's no language model and no service beyond your own server. The code is `Core/Sources/Library/Taste.swift`, about 300 lines.

## What it looks at

| Evidence | Counts |
| --- | --- |
| A song played to the end | 1 |
| A song played at least halfway, or for four minutes | 0.6 |
| A song left within 30 seconds for another one | -0.4, only if the server keeps no list of plays |
| Its place in a playlist | 0.7 for each playlist |
| A heart | 2.5 |
| Plays the server counted, also from other apps | 0.35 × log2(1 + plays), without the ones this device sent |
| A song's rating | +1.5 for five stars, +0.8 for four, -0.8 for two, -1.5 for one |
| An artist's rating | Moves the artist's value, which goes from -1 to 1: +0.6 for five stars, +0.3 for four, -0.3 for two |

Plays and skips fade: after 45 days they count half.

## More, less, never

The menu of a song has **Suggest**, with **More Often**, **Less Often** and **Never** for the song and for its artist. needle keeps the answer as a normal rating on the server, so it belongs to your account and counts on all your devices. A song without stars stands in the middle, as if it had three:

| Stars | What happens |
| --- | --- |
| 5 | Suggested much more often |
| 4 | Suggested more often |
| None, or 3 | As usual |
| 2 | About a third as likely, no more than one song by such an artist in a mix, and never as "For a change" |
| 1 | Never suggested, neither on Home nor for a playlist. You can still play it |

One star for an artist rules out every song they're on. The settings list what you ruled out, with **Suggest Again** beside it.

These are the ratings every app for Navidrome shows. If you've given one star to songs for another reason, needle won't suggest those either. Navidrome can also show the average rating to everybody on the server.

## What it makes of that

The weights add up per artist, genre and decade. Each sum is divided by the square root of the number of songs there, so a genre that fills half the library doesn't win by size alone. A fourth value, company, says how much an artist shares playlists with artists that are liked.

A song's score is 42 % artist, 33 % genre, 15 % company and 10 % decade.

If the files have tags for them, mood takes 12 % of that and tempo 6 %, and the rest shrinks to make room. Tempo is compared in steps of ten beats, and 70 counts the same as 140, because programs that measure it often mix those up. A song without the tags is judged by the rest alone, so it has no disadvantage. Navidrome reads moods and tempo from the usual tags (`MOOD` and `BPM`).

## What sounds alike

Navidrome can tell which songs sound alike if it has a plugin that analyses the music, such as the one for [AudioMuse-AI](https://github.com/NeptuneHub/AudioMuse-AI-NV-plugin). needle notices that by itself; there's nothing to set up in the app.

Once a day it takes the twelve songs you like most, at most two by one artist, and asks for the thirty closest to each. Those get up to 0.25 on top of their score: all of it for the closest, half for the last in the list. They also go first when needle looks for something "For a change". If that was the main reason for a pick, it says "Sounds like" and the title.

Songs the plugin hasn't analysed yet are picked as before. AudioMuse's own values for mood and tempo stay in its database, where needle can't read them; it only gets the list of similar songs.

## What changes a score

Three things do:

- **Rest.** A song heard today is worth nothing today, and after three weeks half of its value is back. One that was never heard gets a bit extra.
- **News.** An album counts as new for 90 days after it came into the library, and less each day.
- **Luck.** Every song gets a number from its id and the date. It moves the score by up to a quarter, so today's mix differs from yesterday's. Until midnight it only changes if the library, a playlist or a rating does.

## The mix

"Picked for today" has 25 songs: at most two by one artist and one from an album, as long as the library is large enough. Four of them come from artists needle knows nothing good about ("For a change"). Without those, a taste would only ever confirm itself. Interludes under 75 seconds and mixes over 20 minutes stay out.

"Hardly played yet" lists albums of which at most a quarter was ever played, the best average score first.

Some songs say why they're there: "You like Folk", "Goes with your playlists", "New here". If the artist is the reason, the name says it already.

## What it can't do

Without a plugin that analyses the music it only knows the tags. Two songs that sound alike but share no artist, genre, decade or playlist then have nothing in common for it. The weights are a judgement, checked with invented music in `TasteTests`; how well they fit a real taste shows after some weeks of listening.

## The same on every device

Mac, iPhone, iPad and Apple TV pick the same songs for one account, because they work with the same evidence. needle reads the list of all your plays from Navidrome and counts what was on it when the day began. What you hear or love today counts from tomorrow. Playlists and ratings carry no date, so a change to those counts at once, and on the other devices as soon as they've looked. While AudioMuse is still working through a library, two devices that ask at different times of the day can get different lists, and pick a little differently until the next day.

That list isn't part of the Subsonic interface. needle gets it from Navidrome's own one, which wants the password itself and not a hash of it. It therefore only asks over HTTPS or in a private network, and only if you signed in with a password. Otherwise, or if an administrator has turned the history off (`EnableScrobbleHistory`), each device goes by what was played on it, and the picks differ.

The web player never holds your password, so it can't read the list. It follows your ratings, hearts and playlists, and asks what sounds alike in the same way, but its picks are its own.
