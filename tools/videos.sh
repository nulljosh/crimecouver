#!/bin/bash
# The trailer and the let's play, filmed again from the game as it is now.
#   tools/videos.sh                    film what this version is missing, cut both, make a sheet of stills of each
#   tools/videos.sh trailer|letsplay   just the one
#   tools/videos.sh ship               the two last cuts go on the website (look at the sheets first)
# Footage is kept per version, so stopping and starting again picks up where it was. It films off-screen, one take at a
# time, and waits while somebody is playing the game on this Mac. The takes and their settings are .github/workflows/reel.yml.
set -u
R=$(cd "$(dirname "$0")/.." && pwd); C="$HOME/Library/Caches/Crimecouver"; V=$(sed -n 's/^config\/version="\(.*\)"/\1/p' "$R/godot/project.godot")
O="$C/reel-$V"; W=${1:-both}; mkdir -p "$O"; [ -x "$C/bin/ffmpeg" ] && PATH="$C/bin:$PATH"   # Homebrew's ffmpeg can't draw words
ffmpeg -hide_banner -filters 2>/dev/null | grep -q ' drawtext ' || { echo "this ffmpeg has no drawtext: put a full build in $C/bin"; exit 1; }

if [ "$W" = ship ]; then
  cd "$R" || exit 1; tag=$(date +%Y%m%d%H%M)
  [ -f "$O/trailer.mp4" ] || [ -f "$O/letsplay/letsplay.mp4" ] || { echo "nothing cut for $V yet: run tools/videos.sh first"; exit 1; }
  new=; [ -f "$O/trailer.mp4" ] && new="trailer\\.mp4|trailer-poster\\.jpg"; [ -f "$O/letsplay/letsplay.mp4" ] && new="${new:+$new|}letsplay\\.mp4|letsplay\\.jpg"
  [ -f "$O/trailer.mp4" ] && { cp "$O/trailer.mp4" site/trailer.mp4; ffmpeg -v error -y -ss 5.5 -i site/trailer.mp4 -frames:v 1 -vf scale=1280:-2 -q:v 3 site/img/trailer-poster.jpg </dev/null; }
  [ -f "$O/letsplay/letsplay.mp4" ] && { cp "$O/letsplay/letsplay.mp4" site/film/; cp "$O/letsplay/letsplay.jpg" site/img/; }
  for f in site/trailer.mp4 site/film/letsplay.mp4; do [ "$(stat -f %z "$f")" -lt 25000000 ] || { echo "$f is over Cloudflare's 25 MB"; exit 1; }; done
  sed -i '' -E "s/($new)\?v=[0-9a-z]+/\1?v=$tag/g" site/index.html
  exec sh tools/web_deploy.sh
fi

case "$W" in trailer) names=trailer;; letsplay) names=letsplay;; *) names="trailer letsplay";; esac
takes=$(python3 -I - "$R" $names <<'PY'
import json, re, sys
root, want = sys.argv[1], sys.argv[2:]; need = set()
if "trailer" in want: need |= set(re.findall(r'\("([\w-]+)", "\w+", \d', open(root + "/tools/make_trailer.py").read()))
if "letsplay" in want: need |= {s[0] for l in json.load(open(root + "/tools/guide/script.json")) for s in l["shots"] if s != "+"}
SHORT = {"lp-dad", "lp-doors", "lp-brook"}   # the cut only uses their first two minutes
have = {}
for line in open(root + "/.github/workflows/reel.yml"):
    m = re.match(r"\s*- (\{.*\})", line.split("  #")[0])
    if not m: continue
    r = {k: v.strip().strip('"') for k, v in re.findall(r'(\w+):\s*("[^"]*"|[^,]+)', m[1][1:-1])}
    if r.get("name") in need: have[r["name"]] = "|".join([r["name"], r.get("args") or "-", r.get("fps", "30"), "--quit-after 3600" if r["name"] in SHORT else r.get("engine") or "-"])
if need - set(have): sys.exit("not in reel.yml: " + ", ".join(sorted(need - set(have))))
print("\n".join(have[k] for k in sorted(have)))
PY
) || exit 1

if [ ! -d "$O/game" ]; then   # its own copy: the project can be worked on while this films
  rm -rf "$O/game.part"; mkdir -p "$O/game.part"
  rsync -a --exclude .godot --exclude 'joshua_clothes*' "$R/godot" "$O/game.part/" && godot --headless --path "$O/game.part/godot" --import > "$O/import.log" 2>&1 && mv "$O/game.part" "$O/game" || { echo "couldn't set up the game copy: $O/import.log"; exit 1; }
fi
n=0; broken=; all=$(echo "$takes" | wc -l | tr -d ' ')
while IFS='|' read -r name args fps engine; do
  n=$((n + 1)); [ -f "$O/$name.mp4" ] && { echo "$n/$all $name: have it"; continue; }
  while pgrep -f 'godot --print-fps' >/dev/null; do sleep 30; done   # somebody is playing
  [ "$(df -g /System/Volumes/Data | awk 'NR==2{print $4}')" -ge 4 ] || { echo "STOP: the disk is nearly full"; exit 1; }
  [ "$args" = - ] && args=; [ "$engine" = - ] && engine=; t0=$(date +%s); rm -f "$O/$name".{avi,late,log,err}   # Godot adds to an old log, and an old mark is the wrong moment
  ( sleep 2700; touch "$O/$name.late"; pkill -f "write-movie $O/$name.avi" ) >/dev/null 2>&1 & guard=$!
  open -g -j -n -W -a /Applications/Godot.app --stdout "$O/$name.log" --stderr "$O/$name.err" --args $engine --path "$O/game/godot" --position 20000,20000 --resolution 1280x720 --fixed-fps "$fps" --write-movie "$O/$name.avi" -- --qa "$O/$name" $args </dev/null
  pkill -P $guard 2>/dev/null; kill $guard 2>/dev/null
  wrong=$(cat "$O/$name.log" "$O/$name.err" | grep -cE '^FAIL|SCRIPT ERROR'); [ -f "$O/$name.late" ] && wrong="ran past 45 min,$wrong"
  [ "$wrong" = 0 ] || { broken="$broken $name"; echo "$n/$all $name: BROKEN ($wrong), not kept: $O/$name.log"; rm -f "$O/$name.avi" "$O/$name.wav"; continue; }
  ffmpeg -v error -y -i "$O/$name.avi" -c:v libx264 -preset veryfast -pix_fmt yuv420p -crf 20 -c:a aac -b:a 160k -movflags +faststart "$O/$name.part.mp4" </dev/null && mv "$O/$name.part.mp4" "$O/$name.mp4"
  rm -f "$O/$name.avi" "$O/$name.wav"; echo "$n/$all $name: $((($(date +%s) - t0) / 60)) min"
done <<< "$takes"
[ -z "$broken" ] || { echo "film these again before cutting:$broken"; exit 1; }

cd "$R" || exit 1; bad=0
for w in $names; do
  if [ $w = trailer ]; then
    rm -rf "$O/cut"; python3 tools/make_trailer.py "$O" "$O/trailer.mp4" || { bad=1; continue; }
    ffmpeg -v error -y -i "$O/trailer.mp4" -vf "fps=1,scale=480:-1,tile=6x8" -frames:v 1 -q:v 4 "$O/trailer-sheet.jpg" </dev/null; echo "look: $O/trailer-sheet.jpg"
  else
    uv run --with numpy --with pillow tools/guide/cut.py "$O" "$O/letsplay" --720 || { bad=1; continue; }; echo "look: $O/letsplay/sheet.jpg"
  fi
done
exit $bad
