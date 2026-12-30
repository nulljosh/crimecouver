# Crimecouver loop handoff (2026-12-30, 3 am)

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

## Godot: tonight's work, all uncommitted on `feat/witnesses` (PR 174, draft)
Commit this before anything else.
- Dad's grey Tacoma with the green canopy and wrap (`tools/truck.py`, `tools/truck_wrap.py`).
- Joshua's new head (`tools/joshua.py`, `tools/joshua_parts.py`). Not yet checked in the game's own light.
- New trees (`trees.gd`). Trees and poles now stop a car.
- 913 trees and lamps stood in the road, now gone (`city.in_road`).
- Parked cars sat in the driving lane and jammed every street. They park at the kerb now (`city.half_width`, `add_car(off)`).
- Autopilot: smooth steering, stays in its lane to the marker, backs out when wedged.
- Walkers who met you standing still shoved and jabbed for ever. They step round now (`_bump`).
- Full headless QA last passed BEFORE all of the above except the first trees. Run it again.
- `tools/joshua.py` is over the commit hook's size limit: split it or use `SKIP_TOKEN_CHECK=1`.
- `--import` touches files it shouldn't (`sarah_*.jpg`, `*.import`). Put those back before committing.

## Next, in order
1. Full QA, commit, push, check the Web build, mark PR 174 ready.
2. Brookswood stores. Real businesses come from Overture places (release 2026-12-16.0, columns `basic_category` and `taxonomy`, not `categories`). Keep storefronts only: no realtors, ATMs or named people. Put each on the wall that faces its car park, as a flat sign and not floating text. Big chains keep their joke names (`parody.gd`).
3. Physics: turn on Jolt, built into Godot. Rigid bodies only for cars just hit, at most 6. First replace the endless ground plane, because Jolt limits it to 2 km. Then car to car hits with weight and spin, people who tumble, lamp posts that snap.
4. Faces: Joshua, Dad, Sarah and Ben against their photos. Then reshoot the menu and loading pictures.
5. Film Brookswood again with the stores in. Langley's centre jams: the truck rear-ends the queue at the first big junction.
6. App Store. Steam once Joshua is approved. The trailer comes last.

## Rules
- Never pop a window or take the cursor. One Godot at a time. Film from a copy outside Documents.
- Test a drive headless before filming it. Two hours went on retakes tonight.
- Deploy only with `sh tools/web_deploy.sh`. A push deploys nothing.
- No photos of the family in the repo. The old white van photo is not to be used.

## Restart prompt
/loop Read docs/LOOP-HANDOFF.md. Take the top item under Next that isn't blocked, build it, prove it with headless QA and one picture or video, update this file and CHANGELOG, commit and push. Keep both versions moving: when Unreal has space and a login, its next step goes first.
