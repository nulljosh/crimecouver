#!/usr/bin/env python3
"""Cut the film a new game opens on: 33 s of real footage that says who everyone is and ends where the first job starts.

  PATH=<an ffmpeg with drawtext and libtheora>:$PATH python3 tools/make_intro.py <footage dir>

Footage as for tools/make_trailer.py: <take>.mp4 and <take>.log with "MARK <event> <frame>" lines.
Writes godot/assets/intro.ogv. The browser build leaves it out (export_presets.cfg).
"""
import os, re, subprocess, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); F = sys.argv[1]
OUT = os.path.join(ROOT, "godot/assets/intro.ogv"); AUD = os.path.join(ROOT, "godot/assets/audio"); FONT = os.path.join(ROOT, "godot/assets/SeawallText.ttf")
# take, its mark, which one, seconds after it, how long, the line
SHOTS = [("Brookswood", "start_Brian", 0, 56.3, 4.5, "Brookswood. Joshua is back at his parents' house."),
         ("card-Joshua", "card", 0, 2.5, 4.0, "He's building an app. It's almost done."),
         ("flyover", "title", 0, 3.0, 4.0, "Downtown, a man named Pierce wants to ship it first."),
         ("Sarah", "step_kill", 0, 19.0, 3.5, "Pierce has money, lawyers and guys in vests."),
         ("card-Ben", "card", 0, 2.5, 2.4, "Joshua has his brother Ben,"),
         ("card-Dad", "card", 0, 2.5, 2.4, "his dad, who has a truck,"),
         ("card-Sarah", "card", 0, 2.5, 2.4, "and Sarah, who can get into anything."),
         ("police", "start_Joshua", 0, 33.0, 2.6, "It gets out of hand."),
         ("Sarah", "boom", 1, -0.6, 1.8, ""),
         ("police", "start_Joshua", 0, 109.8, 2.0, ""),
         ("flyover", "title", 0, 12.0, 4.4, "But first, Mom needs a coffee.")]
LIFT = {"card-Joshua": 1.35, "card-Ben": 1.15, "police": 1.22}

def at(take, mark, nth):
    got = [int(m) / 30 for m in re.findall(rf"^MARK {mark} (\d+)", open(f"{F}/{take}.log").read(), re.M)]
    return got[nth] if len(got) > nth else sys.exit(f"{take}: no {mark} #{nth}")

args, fc, total = [], [], 0.0
for i, (take, mark, nth, off, dur, line) in enumerate(SHOTS):
    args += ["-ss", f"{max(0, at(take, mark, nth) + off):.3f}", "-t", f"{dur}", "-i", f"{F}/{take}.mp4"]
    text = ""
    if line:
        open(f"{F}/line{i}.txt", "w").write(line)
        text = f",drawtext=fontfile={FONT}:textfile={F}/line{i}.txt:fontsize=30:fontcolor=white:shadowcolor=black@0.7:shadowx=1:shadowy=2:x=(w-tw)/2:y=h*0.86:alpha='min(1,t/0.35)'"
    fc.append(f"[{i}:v]fps=30,scale=1280:720,setsar=1,setpts=PTS-STARTPTS,eq=gamma={LIFT.get(take, 1)}{text}[v{i}];[{i}:a]aresample=44100,asetpts=PTS-STARTPTS,volume=0.5[a{i}]")
    total += dur
n = len(SHOTS); turn = sum(s[4] for s in SHOTS[:7])  # the music turns when it gets out of hand
args += ["-stream_loop", "-1", "-i", f"{AUD}/music_cruise.ogg", "-stream_loop", "-1", "-i", f"{AUD}/music_chase_1.ogg"]
fc.append("".join(f"[v{i}][a{i}]" for i in range(n)) + f"concat=n={n}:v=1:a=1[cv][ca]")
fc.append(f"[cv]fade=t=in:d=0.6,fade=t=out:st={total - 0.8}:d=0.8[v]")
fc.append(f"[{n}:a]aresample=44100,atrim=0:{turn},afade=t=out:st={turn - 0.4}:d=0.4,volume=0.8[m1];[{n + 1}:a]aresample=44100,atrim=0:{total - turn},adelay={int(turn * 1000)}:all=1,volume=0.8[m2]")
fc.append(f"[ca][m1][m2]amix=3:duration=first:normalize=0,loudnorm=I=-16:TP=-1.5,aresample=44100,afade=t=out:st={total - 1.2}:d=1.2[a]")
subprocess.run(["ffmpeg", "-v", "error", "-y", *args, "-filter_complex", ";".join(fc), "-map", "[v]", "-map", "[a]", "-c:v", "libtheora", "-q:v", "5", "-pix_fmt", "yuv420p", "-c:a", "libvorbis", "-q:a", "5", OUT], check=True)
print(f"{OUT}: {total:.1f} s, {os.path.getsize(OUT) / 1e6:.1f} MB")
