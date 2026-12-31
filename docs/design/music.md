# Music

How GTA uses music, what we borrow in spirit, and how Vancouver Vice plays its own cues. Everything we ship is original: no melodies, riffs, samples or progressions lifted from GTA or any real song.

## How GTA does it

**Radio, in cars only.** Since GTA 1 the music lives in the car radio. Each station is one genre (hip hop, funk, drum and bass in the first game; by GTA V about 15 stations and 240 licensed songs). Between songs come DJ chatter, fake ads and station idents, and that talk carries a lot of the series' satire and sense of place. Early games used one long looped file per station. From San Andreas on, the game shuffles songs, DJ links, ads and weather and news reports at runtime. On foot there is no music, just the city.

**Score, for missions and police.** GTA V was the first in the series with a full original score: Tangerine Dream (Edgar Froese), Woody Jackson, The Alchemist and Oh No, mixed by DJ Shadow. It is an interactive stem system. Each mission got around eight stems that the game mixes up or down with the action, and the same idea runs the wanted-level music: a low layer when the cops notice you, more layers as stars climb, and a sting or a drop back to silence when you lose them. Tangerine Dream cues play when you're wanted in the city, Woody Jackson and METZ in the countryside, and The Alchemist and Oh No cover Franklin's side.

**The sound of that score.** Drum-led and loop-based. Analog synth bass pulsing in 8ths or 16ths, sequenced arpeggios, dark minor or Phrygian harmony that hangs on one chord, hip hop breakbeats with dusty saturation, ticking hats and rim clicks that read as a clock, and synth leads that hold long notes and bend. Tangerine Dream used Moog voyagers and other analog synths with FM and wavetable units. Tempos sit in a mid band, roughly 90 to 130 BPM, so layers can be added or dropped on the bar without a tempo change.

**Title and loading themes.** Each game opens on a single strong theme over the loading screens: a confident mid-tempo groove with a hook, that sets the city's mood before you play. It loops quietly under menus.

## Our music

Joshua's own songs from [Studio](https://github.com/nulljosh/studio), played on recorded instruments. `tools/make_songs.sh` cuts a stretch of each, on section lines so it loops, into `godot/assets/audio/`. They are his, all rights reserved, not under this repository's licence.

| File | Song | When |
|---|---|---|
| title_theme.ogg | Keys to the Valet | title screen; the opening film uses the start of it |
| music_mission.ogg | Polite | during a job, when the car radio is off |
| music_chase.ogg | Picture Day | wanted: starts on its chorus, louder at two and three stars |
| radio_00 to radio_11 | one song each, listed in `RADIO` in `audio.gd` | the car radio |

One song at a time. On foot with nothing going on there is only the city. The radio goes quiet while the police are after you and picks up where it would have been.

## Sources

- [Music of Grand Theft Auto V, Wikipedia](https://en.wikipedia.org/wiki/Music_of_Grand_Theft_Auto_V)
- [Inside the Grand Theft Auto V soundtrack, Rolling Stone](https://www.rollingstone.com/music/music-news/inside-the-grand-theft-auto-v-soundtrack-75495/)
- [GTA V Official Score, GTA Wiki](https://gta.wiki/w/Grand_Theft_Auto_V_Official_Score)
- [Before GTA's radio became iconic, PC Gamer](https://www.pcgamer.com/before-grand-theft-autos-radio-became-iconic-it-was-a-fight-just-to-get-it-in-the-game)
- [The evolution of GTA's in-game radio, Ticket Fairy](https://www.ticketfairy.com/word/2022/05/16/the-evolution-of-grand-theft-autos-in-game-radio)
- [How they got the sound: Thorsten Quaeschning, Sound on Sound](https://www.soundonsound.com/techniques/how-got-sound-thorsten-quaeschning)
