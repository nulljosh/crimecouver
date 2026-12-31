#!/usr/bin/env python3
"""Records tools/guide/script.json with ElevenLabs' stock voices: nobody's real voice is copied. Lines that share a "take" are said
as one conversation (Text to Dialogue), so they answer each other, then parted by the times that come back with the sound.
Takes whose words have not changed are kept. ELEVENLABS_API_KEY=... python3 tools/guide/voice.py"""
import base64, hashlib, json, os, subprocess, sys, urllib.error, urllib.request
from pathlib import Path

here = Path(__file__).parent; script = json.loads((here / "script.json").read_text())
VOICES = {"Sarah": "cgSgspJ2msm6clMCkdW9", "Joshua": "TX3LPaxmHKxFdv7VOQHJ", "Dad": "pqHfZKP75CvOlQylNhV4", "Ben": "bIHbv24MWmeRgasZH58o"}  # Jessica, Liam, Bill, Will
(here / "raw").mkdir(exist_ok=True)
for take in sorted({l["take"] for l in script}):
    lines = [l for l in script if l["take"] == take]; body = json.dumps({"model_id": "eleven_v4", "inputs": [{"text": l["say"], "voice_id": VOICES[l["who"]]} for l in lines]}).encode()
    raw = here / "raw" / f"talk-{hashlib.sha256(body).hexdigest()[:12]}.json"  # kept (not in git): a bad cut never costs a second recording
    if not raw.exists():
        call = urllib.request.Request("https://api.elevenlabs.io/v1/text-to-dialogue/with-timestamps?output_format=mp3_44100_128", body, {"xi-api-key": os.environ["ELEVENLABS_API_KEY"], "content-type": "application/json"})
        try: raw.write_bytes(urllib.request.urlopen(call, timeout=180).read())
        except urllib.error.HTTPError as e: sys.exit(f"take {take}: {e.code} {e.read().decode()[:300]}")
    got = json.loads(raw.read_text()); mp3 = raw.with_suffix(".mp3"); mp3.write_bytes(base64.b64decode(got["audio_base64"]))
    for n, l in enumerate(lines):
        parts = [s for s in got["voice_segments"] if s["dialogue_input_index"] == n]; assert parts, f"{l['id']} was not said"
        a, b = min(s["start_time_seconds"] for s in parts), max(s["end_time_seconds"] for s in parts)
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", f"{a:.3f}", "-to", f"{b:.3f}", "-i", mp3, "-af", "silenceremove=start_periods=1:start_threshold=-45dB,areverse,silenceremove=start_periods=1:start_threshold=-45dB,areverse,afade=t=in:d=0.01", "-b:a", "192k", here / "voice" / f"{l['id']}.mp3"], check=True)
        print(l["id"], l["who"], f"{b - a:.1f} s", flush=True)
print("VOICE DONE")
