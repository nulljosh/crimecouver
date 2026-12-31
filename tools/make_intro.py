#!/usr/bin/env python3
"""Cut the film a new game opens on: who everyone is, then all hell on the drop, then the first job.

  PATH=<an ffmpeg with drawtext, libtheora and libvorbis>:$PATH python3 tools/make_intro.py <footage dir> <toliver.mp3>

Film the takes at 2560x1440 with movie_writer/mjpeg_quality at 0.97 (both in a copy's project.godot: the recorder takes
its size from window/size/viewport_*, not from --resolution). It comes out at 1080p, so every edge is drawn from more
than one pixel. <take>.mp4 and <take>.log with "MARK <event> <frame>" lines:
  city   --streets --opening                         brook   --streets --opening --area brookswood
  act    --streets --opening --only chase,side,blast,ram
  act2   --streets --opening --only gun,cops,fight
  card-X --demo --as X --portrait --closeup --hour 18.8   (Joshua, Ben, Brian, Sarah)
The song is "Keys to the Valet" (see make_songs.sh): it is quiet up to DROP, and every cut is on one of its half bars.
Writes godot/assets/intro.ogv. The browser build leaves it out (export_presets.cfg).
"""
import os, re, subprocess, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); F = sys.argv[1]
OUT = os.path.join(ROOT, "godot/assets/intro.ogv"); AUD = os.path.join(ROOT, "godot/assets/audio"); FONT = os.path.join(ROOT, "godot/assets/SeawallText.ttf")
SONG = sys.argv[2]; DROP = 14.37; HALF = 1.771   # seconds into the song; half a bar
# take, its mark, seconds after it, how many half bars, the line
QUIET = [("brook", "shot_road", 0.6, 2, "Brookswood. Joshua is back at his parents' house."),
         ("card-Joshua", "card", 2.5, 2, "He's building an app. It's almost done."),
         ("city", "shot_tower", 0.8, 2, "Downtown, a man named Pierce wants it first.")]
LOUD = [("act", "shot_blast", 0.35, 2, "So Joshua calls his family."),
        ("card-Ben", "card", 2.5, 1, "His brother Ben."),
        ("act2", "shot_fight", 0.8, 1, ""),
        ("act2", "shot_gun", 0.6, 1, ""),
        ("card-Brian", "card", 2.5, 1, "His dad."),
        ("act", "shot_ram", 0.7, 2, ""),
        ("card-Sarah", "card", 2.5, 1, "And Sarah."),
        ("act2", "shot_cops", 0.5, 1, ""),
        ("act", "shot_chase", 2.0, 1, ""),
        ("act2", "shot_gun", 2.3, 1, ""),
        ("act", "shot_side", 1.5, 1, "")]
AFTER = [("brook", "shot_village", 1.0, 2, "But first, Mom needs a coffee.")]   # the song stops dead
SHOTS = QUIET + LOUD + AFTER

def at(take, mark):
    got = [int(m) / 30 for m in re.findall(rf"^MARK {mark} (\d+)", open(f"{F}/{take}.log").read(), re.M)]
    return got[0] if got else sys.exit(f"{take}: no {mark}")

args, fc, total = [], [], 0.0
for i, (take, mark, off, halves, line) in enumerate(SHOTS):
    dur = halves * HALF; vol = 0.9 if len(QUIET) <= i < len(QUIET + LOUD) else 0.5
    args += ["-ss", f"{max(0, at(take, mark) + off):.3f}", "-t", f"{dur}", "-i", f"{F}/{take}.mp4"]
    text = ""
    if line:
        open(f"{F}/line{i}.txt", "w").write(line)
        text = f",drawtext=fontfile={FONT}:textfile={F}/line{i}.txt:fontsize=45:fontcolor=white:shadowcolor=black@0.7:shadowx=2:shadowy=3:x=(w-tw)/2:y=h*0.86:alpha='min(1,t/0.2)'"
    fc.append(f"[{i}:v]fps=30,scale=1920:1080:flags=lanczos,setsar=1,setpts=PTS-STARTPTS{text}[v{i}];[{i}:a]aresample=44100,asetpts=PTS-STARTPTS,volume={vol}[a{i}]")
    total += dur
n = len(SHOTS); quiet = sum(x[3] for x in QUIET) * HALF; song = quiet + sum(x[3] for x in LOUD) * HALF
args += ["-ss", f"{DROP - quiet:.3f}", "-t", f"{song:.3f}", "-i", SONG]
fc.append("".join(f"[v{i}][a{i}]" for i in range(n)) + f"concat=n={n}:v=1:a=1[cv][ca]")
fc.append(f"[cv]fade=t=in:d=0.6,fade=t=out:st={total - 0.8}:d=0.8[v]")
fc.append(f"[{n}:a]aresample=44100,afade=t=out:st={song - 0.12}:d=0.12,volume=1.0[m]")
fc.append(f"[ca][m]amix=2:duration=first:normalize=0,loudnorm=I=-15:TP=-1.5:LRA=14,aresample=44100,afade=t=out:st={total - 1.0}:d=1.0[a]")
subprocess.run(["ffmpeg", "-v", "error", "-y", *args, "-filter_complex", ";".join(fc), "-map", "[v]", "-map", "[a]", "-c:v", "libtheora", "-q:v", "6", "-pix_fmt", "yuv420p", "-c:a", "libvorbis", "-q:a", "5", OUT], check=True)
print(f"{OUT}: {total:.1f} s, {os.path.getsize(OUT) / 1e6:.1f} MB")
