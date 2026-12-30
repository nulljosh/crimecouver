# Crimecouver loop handoff (2026-12-30, 4 am)

Older notes are in this file's git history. The long list of work is `roadmap.md`.

## The goal
Two versions of one game, compared side by side, both tested and shipped.
- **Godot** (`godot/`) is the real game today: 25 towns, missions, traffic, police, web, Mac, Windows, Linux, iPhone. It ships first.
- **Unreal** (`unreal/`) starts with one Brookswood block and Dad's truck. Only plan the rest of the move if that block clearly looks better.

## Unreal: where it stands
- No engine on this Mac. The old one (5.8) and its project were on the LaCie drive, which is gone. `unreal/` still has the scripts, Blueprint DSL and Blender props. `docs/tech/UNREAL.md` has every gotcha.
- It needs about 50 GB free, more on first run. Joshua has to sign in to Epic himself.
- `unreal/drive.sh` reads the engine's folder from `VV_DRIVE` or `unreal/.drive`. Point it at the internal disk.
- 16 GB of RAM. MetaHuman builds crash the editor: run them alone or not at all. Close the Epic launcher while building.
- Check first: Epic lists Xcode 26.0 to 26.1.1 for 5.8, and this Mac has Xcode 27.3 on macOS 27.4. Untested together.
- Order: engine, empty project, Brookswood block from `godot/data/brookswood.json`, `truck.glb`, driving, a picture next to Godot's.
- Google's tiles are for looking at online only. Their terms don't allow saving them into a game, so the block is built from our own map data.

## Godot: tonight's work, on `feat/witnesses` (PR 174, draft)
The first batch is pushed (f25ab12, headless QA 302 passes, 0 fails). Since then, not yet committed: suburb homes with garages and driveways, real stores on Brookswood's walls (`tools/places.py`), tall firs, a new model for Joshua, a new icon (`tools/icon.sh`), posters shot in a true 16:9 frame.
- Dad's grey Tacoma with the green canopy and wrap (`tools/truck.py`, `tools/truck_wrap.py`).
- Joshua is the whole November model (728f351) with ginger hair. Sarah is her own first model (f25ab12) with her head raised 2 cm for a neck and cooler hair: `tools/crew_skins.py`. Joshua turned down the crowd walker with her photo painted on. Never rebuild a head by hand: that cost days and looked worse. Judge them in the game's own light.
- Parking stalls in every lot (`city._stalls`) with cars in them (`action._spawn_parked`). Front yards with shrubs and hedges (`city._yard`). More firs, darker (`props._wood_cell`, `leaves.gdshader`).
- The six mission pictures on the landing page are shot in the game (`posters.gd` heist, bridge, party, creek, doors, rainy).
- The let's play has all four of them talking. Sarah's voice comes from `tools/guide/voice.py`, the others from `tools/guide/cast.py` (free stock voices, on this Mac). It still needs its lp-* takes filmed (`reel.yml`) and cut.
- New trees (`trees.gd`). Trees and poles now stop a car.
- 913 trees and lamps stood in the road, now gone (`city.in_road`).
- Parked cars sat in the driving lane and jammed every street. They park at the kerb now (`city.half_width`, `add_car(off)`).
- Autopilot: smooth steering, stays in its lane to the marker, backs out when wedged.
- Walkers who met you standing still shoved and jabbed for ever. They step round now (`_bump`).
- `--import` touches files it shouldn't (`sarah_*.jpg`, `*.import`). Put those back before committing.

## Next, in order
1. Full QA, commit, push, check the Web build, mark PR 174 ready.
2. Film the let's play's takes (`gh workflow run reel.yml -f only="lp-..."`), pick the shots with `cut.py FOOTAGE --marks`, cut it, look at the sheet, put it in `site/film/`.
3. Physics: turn on Jolt, built into Godot. Rigid bodies only for cars just hit, at most 6. First replace the endless ground plane, because Jolt limits it to 2 km. Then car to car hits with weight and spin, people who tumble, lamp posts that snap.
4. Run `tools/places.py` and look at the homes in the other towns, the way Brookswood was done.
5. Langley's centre jams: the truck rear-ends the queue at the first big junction. Then film Langley.
6. App Store. Steam once Joshua is approved. The trailer comes last.

## Rules
- Never pop a window or take the cursor. One Godot at a time. Film from a copy outside Documents.
- Test a drive headless before filming it. Two hours went on retakes tonight.
- Deploy only with `sh tools/web_deploy.sh`. A push deploys nothing.
- No photos of the family in the repo. The old white van photo is not to be used.

## Restart prompt
/loop Read docs/LOOP-HANDOFF.md. Take the top item under Next that isn't blocked, build it, prove it with headless QA and one picture or video, update this file and CHANGELOG, commit and push. Keep both versions moving: when Unreal has space and a login, its next step goes first.
