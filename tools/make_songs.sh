#!/bin/bash
# The game's music: Joshua's own songs, played on recorded instruments (github.com/nulljosh/studio, web/songs).
#   PATH=<an ffmpeg with libvorbis>:$PATH tools/make_songs.sh <folder with the MP3s>
# Each is a stretch that starts and ends on a section of the song (its .json lists them), so it loops without a seam.
# ponytail: about 100 s a song so the browser's music pack stays under 25 MB. Whole songs need a pack of their own there.
set -eu
F=$1; O=$(cd "$(dirname "$0")/.." && pwd)/godot/assets/audio
while read -r out song from to q; do
  d=$(echo "$to - $from" | bc)
  ffmpeg -v error -y -ss "$from" -t "$d" -i "$F/$song.mp3" -map 0:a -map_metadata -1 -af "loudnorm=I=-16:TP=-1.5,aresample=44100,afade=t=in:d=0.004,afade=t=out:st=$(echo "$d - 0.004" | bc):d=0.004" -c:a libvorbis -q:a "$q" "$O/$out.ogg" </dev/null
done <<'LIST'
radio_00 mac 37.2 135.6 2
radio_01 daftpunk 32.8 138.6 2
radio_02 lcd 46.0 152.6 2
radio_03 michael 8.5 107.8 2
radio_04 drake 39.2 146.7 2
radio_05 toliver 14.4 113.2 2
radio_06 marley 12.9 113.9 2
radio_07 miles 7.9 114.5 2
radio_08 zeppelin 32.2 138.9 2
radio_09 jamesbrown 8.8 111.7 2
radio_10 gorillaz 33.4 143.7 2
radio_11 travis 26.2 130.0 2
music_mission polite 6.6 107.6 2
music_chase nirvana 49.9 132.7 2
title_theme toliver 14.4 70.8 2
LIST
