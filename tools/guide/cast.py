#!/usr/bin/env python3
"""Records the let's play lines Joshua, Dad and Ben say (script.json lines with a "who"), with Kokoro's free stock voices on this
Mac: nobody's real voice is copied. Sarah's lines come from voice.py. Models: kokoro-v1.0.onnx and voices-v1.0.bin from
github.com/thewh1teagle/kokoro-onnx (Apache 2.0).
Run: uv run --no-project --python 3.12 --with kokoro-onnx --with soundfile tools/guide/cast.py FOLDER_WITH_THE_MODELS"""
import json, subprocess, sys
from pathlib import Path
import soundfile as sf
from kokoro_onnx import Kokoro

VOICES = {"Joshua": ("am_michael", 1.04, 1.0), "Ben": ("am_puck", 0.98, 1.0), "Dad": ("am_fenrir", 0.98, 0.93)}  # voice, speed, pitch
here, models = Path(__file__).parent, Path(sys.argv[1]); k = Kokoro(str(models / "kokoro-v1.0.onnx"), str(models / "voices-v1.0.bin"))
for line in json.loads((here / "script.json").read_text()):
    if "who" not in line: continue
    voice, speed, pitch = VOICES[line["who"]]; a, rate = k.create(line["say"], voice=voice, speed=speed, lang="en-us")
    wav = models / f"{line['id']}.wav"; sf.write(wav, a, rate)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", wav, "-af", f"asetrate={round(rate * pitch)},aresample=44100,loudnorm=I=-19:TP=-2", "-ar", "44100", "-b:a", "192k", here / "voice" / f"{line['id']}.mp3"], check=True)
    print(line["id"], line["who"], f"{len(a) / rate / pitch:.1f} s", flush=True)
