# Crimecouver roadmap

The goal: ten minutes in downtown Vancouver stand up next to ten minutes in GTA VI. The game is Godot 4.8 and ships from one branch to every screen. The three.js browser game is a side track. So is Unreal, which gets a fresh side-by-side test after the night of 2026-12-30.

## Playtest notes, 2026-12-30 (do these, then refilm)
- [ ] Black 2015 VW Golf wagon for Joshua, red 2023 Ford Lightning for Ben (lookalikes, no badges)
- [ ] Start a mission by talking to someone (name over their head), no beam in the world
- [ ] Cars: exhaust vapour, licence plates, see-through windows with a driver inside
- [ ] More pedestrian models; fewer of them in the suburbs and off the road
- [ ] People jump out of the way of cars, alone or in a crowd; better hit physics (Jolt)
- [ ] Hold-ups happen inside the store (walk in, point the gun at the clerk), not by standing in the doorway
- [ ] Clothing stores: buy and swap tops, pants and hats (THREADS sells only snapbacks today); a 604 hat
- [ ] Auto drive to the waypoint (G or D-pad up) and the remote control, `tools/game_mcp.py`: written, untested
- [ ] Waypoints anywhere in the Lower Mainland from one map, not one town at a time
- [ ] About 60 guns, made-up names, from eight families (pistols, SMGs, shotguns, rifles, marksman, heavy, thrown, melee), and a weapon wheel
- [ ] Next gaps: crouch and cover, a phone, more interiors, swimming, bikes, crowd routines, voices
- [ ] Ben can sleep in the back of his truck: saves the game and passes the night
- [ ] Video: no dead time stuck in the Brookswood lot, bigger HUD text, better storefronts and parked cars

## Where we are (2026-12-31, 7.0.1)
Honest grade: GTA 3 A, Vice City B+, GTA IV C+, GTA V D+, GTA VI F, close to a D in how the streets look and how people react.

GTA VI took thousands of people about ten years. We won't match its crowd counts, its animation library or its voice cast. We can match what you notice first: light, wet streets, people who react, cars with weight, and a real city you recognise.

| Area | GTA VI | Us now | Grade | Done when |
|---|---|---|---|---|
| Light and weather | Ray-traced light, storms, wet streets | HD renderer with contact shadows and reflections, street lamps that light the road and people, warm varied windows | D+ | Robson at night in the rain passes for a console game in a still |
| Surfaces | Scanned everything | Photo-scanned grain over drawn patterns, real leaves and bark | D- | Asphalt, brick, concrete, grass and roofs are all photo scans |
| Map | Leonida, hand built | The real Lower Mainland, 24 towns, the real mountains, 5,000 building heights measured by the city | B- | Every downtown tower has its real height and a facade that looks like itself |
| Crowds | 100+ people, about 1,000 animations | 32 walkers, 8 bodies in many colours; they keep to the sidewalk, turn corners, stop to read their phones | F | 60+ on a busy block, 20+ looks, 8 idle scenes |
| People react | They film you and call it in | Witnesses call it in, a cop who sees it is instant, people film, flee and hit back; a driver you throw out may come for the car | C | They talk about it, and remember you |
| A world that runs itself | Street events everywhere | Street scenes stage themselves near you | D | One every 2 to 4 minutes, 12 kinds |
| Media | A full phone and social feed | A feed that posts what you did | D | Texts, talk radio that names what you did, selfies |
| Characters | Scanned faces, hair, cloth | Four heroes, one set of clips, still faces | F | Blinks, mouths that move, our own run and turn set |
| Driving | Hundreds of cars, real weight | 6 vehicles; they slide, lean, dive and leave tyre marks and smoke; doors open, people sit at the wheel | C- | 8+ models, paint that shines, bumpers and glass that come off |
| Combat and police | Cover, wheel, ragdolls, SWAT, helicopters | 6 guns, armour, stars, roadblocks, ragdolls, eight different blows | D | Cover, a weapon wheel, ragdolls, cops on foot that flank, a helicopter at 4 stars |
| Story | A long voiced story | 27 missions, 4 heroes who join one by one, an opening film, phone calls | C- | Real cutscenes and voices |
| Make your own | None at launch | Write a mission in plain lines (beta) | A | Scan yourself in, share missions |
| Interiors | Dozens, dense | 2 landmarks, 7 kinds of store | D- | Every shop on the map has a room (8.0) |
| The street up close | Litter, wires, worn paint, layered shopfronts, thick hedges | Clean kerbs, big empty lots, windows that repeat, trees like cut-outs from below | F | A photo taken at knee height on a Brookswood side street has something in every square metre |
| Loading | A console with a fast drive | About 5 s, but the first launch builds shaders | C | Under 5 s, first launch included |

## The path, in order
Each step ships when its test passes on a film from the real game. The loop takes the top open item.

1. **Tonight (2026-12-30): looks.** HD renderer, lamps, real mountains, real heights: done, being checked. Then photo-scanned surfaces, more traffic and people, new loading, opening and menu art shot in the game, first launch in seconds, a new trailer.
2. **Tonight, last: Unreal.** Clear the disk to about 100 GB, rebuild one downtown block in Unreal 5, and put the same street next to Godot's. Move only if the difference is worth rebuilding the game.
3. **Cars with weight.** Body roll, handbrake slides, skid marks, wheels that turn, windshields you see through, 8+ models. The most-used system in the game, so it goes before crowds.
4. **Crowds.** 60+ walkers, pooled instead of built on the spot, 20+ looks, idle scenes at real bus stops, patios and benches.
5. **Fights and chases.** Cover, a weapon wheel, ragdolls, cops on foot who flank, a helicopter at 4 stars.
6. **Faces and voices.** Blinks, moving mouths, voiced lines, talk radio about you, texts. Scan yourself in (beta), kept on your device.
7. **Downtown by hand.** The 20 towers and corners locals know, each with its own facade, and 10 interiors.
8. **The heist.** Guards, a vault, a getaway, all four heroes, real cutscenes.
9. **Ship it.** Mac App Store, iPhone and iPad, Steam, then the rest. Parody names on every real brand first.

### Next, one by one
- [ ] Photo-scanned surfaces.
- [ ] New loading, opening and menu art from the game. No cartoons, no old renders.
- [ ] Shaders built before release, so the first launch takes seconds.
- [ ] HD on by default on strong Macs and PCs, with a switch in Settings.
- [ ] A drive through Brookswood, filmed.
- [ ] Unreal side by side.

## How far the map goes
Joshua's order, 2026-12-31. Each place is finished to walking height before the next one opens: every shop, every street.

1. Brookswood
2. Langley
3. Vancouver
4. The whole Lower Mainland
5. British Columbia
6. Canada
7. North America
8. Anywhere on Earth: pick a street and play it, up to four of you together

The map is already built from open street data by script, so a new place is a new area file. What doesn't come free is the shops, the houses and the jobs, so those need a generator before step 5.

## Timeline
Every version, shipped and planned, with a date. Dates after today (2026-12-12) assume the loop keeps its pace: 5.0 went from 3 missions to 15 in four days. One theme per major, and a major ships when a player would notice the leap in the first ten minutes. Point releases (5.1, 5.2) ship whenever a batch of fixes is green. Every release is in the [changelog](CHANGELOG.md).

### Shipped
| Version | Shipped | What it added |
|---|---|---|
| 0.1 to 0.4 | 2026 | A top-down Vancouver in one Swift file, then first person, third person, guns and Victoria |
| 1.0 to 1.9 | 2026 | Weapons, car damage, radio, saves, first story missions, weather, three heroes, Kits Beach |
| 1.10 to 1.19 | 2026 | Real downtown streets from OpenStreetMap, 2,609 real places to walk into, traffic and cop chases |
| 1.20 to 1.24 | 2026 | A mixed crowd, hero switching, native apps on every platform, renamed Vancouver Vice |
| 1.25 to 1.26 | Sep 22, 2026 | SkyTrain on the real map, the Langley map, the Stanley Park geese |
| 2.0 | Nov 2, 2026 | The Godot game: free roam across the Lower Mainland, six guns, Dad playable, the Apple Store heist |
| 2.1 to 2.11 | Dec 9, 2026 | Cash, health, clouds, trees, crashes that crumple, bullet holes, a run of fixes |
| 2.12 | Dec 9, 2026 | Original score that builds with the stars, a death screen, the zoomable map |
| 2.13 | Dec 9, 2026 | The whole Lower Mainland: 20 towns joined by Highway 1 |
| 2.14 | Dec 9, 2026 | Each hero stays in their own town; the camera flies between them |
| 2.15 to 2.16 | Dec 9, 2026 | Guns on the street, food, stamina, car radio, engine damage, save slots, tutorial, Blaine to Whistler |
| 2.17 | Dec 10, 2026 | Solid cars on foot, no freeze on mission pickups, Play now in the browser |
| 3.0 | Dec 10, 2026 | A living city: day and night, rain, traffic lights, 8 walker looks, highway lights and signs |
| 4.0 | Folded into 5.0 | Money and shops: gun store, armour, respray, robberies, clothes, safehouses |
| 5.0 | Dec 12, 2026 | The story: 15 missions for three heroes, foot chases, boats, the SkyTrain race, Dad drives the finale; a signed, notarized Mac DMG |

### 11 to 20: every screen, done right (2027)
| Version | ETA | What ships |
|---|---|---|
| 11 | Jun 2027 | iPhone and iPad on the App Store |
| 12 | Jul 2027 | Android on Google Play |
| 13 | Aug 2027 | The full game in any browser, not a lighter web build |
| 14 | Aug 2027 | Controllers everywhere, with rebinding |
| 15 | Sep 2027 | Cloud saves that follow you between phone and computer |
| 16 | Oct 2027 | Steam Deck verified |
| 17 | Oct 2027 | Apple TV |
| 18 | Nov 2027 | Accessibility: subtitles, colour-blind modes, one-hand controls |
| 19 | Nov 2027 | 60 fps on a five-year-old phone |
| 20 | Dec 2027 | The GTA VI test passes in downtown Vancouver on desktop |

### 21 to 100
One version about every five weeks, ten a year. Each era starts once the one before it is solid, and its first items join "Next" only when the current era is two versions from done.

| Versions | ETA, version by version | Era | What it means |
|---|---|---|---|
| 21 to 30 | 21 Jan, 22 Feb, 23 Mar, 24 Apr, 25 Jun, 26 Jul, 27 Aug, 28 Sep, 29 Nov, 30 Dec 2028 | All of BC | Vancouver Island (Victoria, Nanaimo, Tofino), the Sea-to-Sky and Whistler in full, the Fraser Valley, the Okanagan, BC Ferries you ride, real terrain everywhere |
| 31 to 40 | 31 Jan, 32 Feb, 33 Mar, 34 Apr, 35 Jun, 36 Jul, 37 Aug, 38 Sep, 39 Nov, 40 Dec 2029 | A city that lives | Walkers with homes, jobs and schedules, a full week cycle, seasons with snow on the mountains, Canucks game nights, the PNE, fireworks at English Bay |
| 41 to 50 | 41 Jan, 42 Feb, 43 Mar, 44 Apr, 45 Jun, 46 Jul, 47 Aug, 48 Sep, 49 Nov, 50 Dec 2030 | A life in the city | Rent and property, businesses you own and run, side careers (cab, delivery, landscaping), a phone with apps, friends and rivals who remember you |
| 51 to 60 | 51 Jan, 52 Feb, 53 Mar, 54 Apr, 55 Jun, 56 Jul, 57 Aug, 58 Sep, 59 Nov, 60 Dec 2031 | The online city | A persistent shared Lower Mainland, crews, player businesses, live events, moderation that works |
| 61 to 70 | 61 Jan, 62 Feb, 63 Mar, 64 Apr, 65 Jun, 66 Jul, 67 Aug, 68 Sep, 69 Nov, 70 Dec 2032 | Make your own | Mission editor, mods, photo mode and a replay editor, community missions in the game |
| 71 to 80 | 71 Jan, 72 Feb, 73 Mar, 74 Apr, 75 Jun, 76 Jul, 77 Aug, 78 Sep, 79 Nov, 80 Dec 2033 | Any city on Earth | The map pipeline works for any place: pick a city and the game builds its streets, buildings, landmarks and radio from open data |
| 81 to 90 | 81 Jan, 82 Feb, 83 Mar, 84 Apr, 85 Jun, 86 Jul, 87 Aug, 88 Sep, 89 Nov, 90 Dec 2034 | Looks real | Real lighting where the hardware allows, scanned characters, crowds in the thousands, weather you can feel |
| 91 to 100 | 91 Feb, 92 May, 93 Jul, 94 Oct, 95 Dec 2035; 96 Mar, 97 May, 98 Aug, 99 Oct, 100 Dec 2036 | The long run | Seasons of new story, ports to new hardware, ten years of updates |

## Milestone: vertical slice (the first five minutes), then package it
The Unreal build (`docs/tech/unreal.md`). Build in the editor without Play; QA on the packaged app at each milestone.
- Build the first five minutes in the editor, with the editor open only for building. Don't use Play for QA.
- Package with `sh unreal/package.sh` with the editor closed. Done when it prints `packaged:` and the `.app` exists.
- QA the packaged `.app` with `sh unreal/qa_app.sh`, which launches it with `-autoplay`. Done when `Saved/Autoplay/result.txt` has a `PASS` line with a timestamp. It can't pass yet: `unreal/autoplay.dsl` is still a draft and must be applied to `BP_ThirdPersonCharacter` in the editor first (see `docs/tech/unreal.md`).

## Known issues
- Joshua's Genius Bar demo bot sometimes circles in the chase until it reaches 4 stars and gets booked (the mission itself is fine by hand). Fix the bot's chase steering.
- Joshua's Genius Bar chase is flaky in the scripted demo (the target sometimes gets away).
- One police QA check is flaky on random spawn spots (about 1 in 4 runs).
- The scripted driver still snaps back onto the road a few times per 10 km (down from hundreds of crashes per run before 2.16).
- Arriving on the Highway 1 map can snap you a few hundred metres to the nearest big road.

## Still open from earlier lists
- The rest of the City of Vancouver on the downtown map: run `tools/osm.py` for `hastings`, `eastvan`, `kerrisdale` and `pointgrey` (their boxes are set), then list each one in `JOINED` in `main.gd` and in `tools/godot_data.py`.
- Online play, next steps: you see other players and can't walk through them (`godot/scripts/net.gd`). Then solid cars for them, and races.
- A one-word name, then rename everywhere.
- Parody brand names on towers and shops before selling (`docs/money.md`).
- Signing for Windows, Mac notarisation and Android so the apps install without warnings (`apps/README.md`).
- Victoria: the Tsawwassen ferry, Alexandre's missions, the Legislature.
- Funny Vancouver chaos: bike lane rage, seagulls stealing hot dogs at English Bay, rent jokes (never punching down).

## How to pick this up
See `docs/LOOP-HANDOFF.md` for the restart prompt and how to test. Every change proves itself with headless QA (`--qa`, `--demo`), ships with a CHANGELOG entry, and updates this file.

## Ingested 2026-12-13
- [ ] (Note "Vancouver vice") "Play in browser doesn't work at all lol. I asked to qa it a hundred times." Checked 2026-12-13 from the Web proof artifacts (run 49080635957): desktop Chrome and Playwright's WebKit both reach a playable frame, but Mobile Safari on the iPhone simulator never does. Every frame from the first to the last says "This device ran out of graphics memory", then "WebGL context lost". The run was still green, because the `ios-safari` job only takes screenshots and `WEB_ENGINE=webkit` is not a phone's memory limit. So: make that job fail on a lost context, then fix the load (pre-built towns, below), then prove it on a real iPhone. Also seen on the phone build: the tutorial says "press E", which a phone does not have.
- [ ] (Note "Vancouver vice", screenshot of a session reply, `notes/attachments/2026-12-13/24085-1.png`) Architecture audit: the game builds each whole town from raw map data on the main thread at every load, which is why loading freezes and the iPhone gets stuck. Fixes, in order: (1) pre-build towns at export time, loads 5 to 10x faster, smaller web download, the likely iPhone fix; (2) share vertices between triangles in generated meshes, roughly 10 to 20% more fps; (3) merge the road layers, about 200 fewer draw calls; (4) split street furniture and trees into proper distance chunks. The session said both reports were going into docs/; check they did.
- [ ] (Note) "Game glitches and keeps falling through floor."
- [ ] (Note) Wheels don't turn. They need a turning animation.
- [ ] (Note) Flying through the windshield happens too easily. Only above about 50 mph.
- [ ] (Note) M opens the map and it still doesn't show the Lower Mainland. The whole Lower Mainland should be mapped and drivable, out to Brookswood and beyond.
- [ ] (Note) A little more traffic on the road.
- [ ] (Note) Car models need more detail and real glass: see through the windshield to the player and the cabin.
- [ ] (Note) Add race cars.
- [ ] (Note) Add Alex and Jayda as characters.

## Open after the 2026-12-13 night session (not fixed yet)
- [ ] Driving hitch, part 2. Walkers and cars now spawn one at a time across the second, with their models kept loaded (aimed at the once-a-second 100 to 360 ms hitch on the 2017 iMac; not measured there yet). Left: a QA driving benchmark that budgets the worst physics tick and frame (not the mean; Godot's TIME_PROCESS and TIME_PHYSICS_PROCESS report each second's worst frame), and pooled walkers and cars instead of instancing a GLB per spawn.
- [ ] Merge `feat/big-menu-fullscreen`: the desktop UI scales from 1280x720 (the menu was specks on a 5K iMac), poster-sized title type, true full screen by default, and mouse look on screen pixels.
- [ ] Title and menu redesign beyond type size. Take the clean big-type calm of Firewatch's menus and GTA VI's sunset-pink poster energy, in our own art.
- [ ] Watch mode: one session where the bot plays every mission in story order (today it is one app launch per mission via `--qa --demo`). Then put the full-story playthrough cutter (the scratchpad `playthrough.py`) in `tools/`.
- [ ] Repo takes 28 minutes for $900. Shorten the route or move the parkade. Rainy Day runs about 20 minutes.
- [ ] The bot wedges at packed downtown corners (24 snap-backs in one Rainy Day run). Fewer wedges means shorter films and missions that read better on video.
- [ ] Reel films fast-forward long drives (time_scale while no beat is on screen), so a full film takes less than 2 hours of CI.
- [ ] Empty land between towns on the drive to Brookswood. Pitched roofs only cover houses; shops and low blocks are still boxes.
- [ ] TestFlight: needs Joshua's OK for the IOS_* repo secrets and the App Store Connect 2FA app record.
- [ ] Seen live 2026-12-13 (Burrard Bridge, "Lose the cops", 2 stars): the bot sits in traffic instead of evading, no cruiser ever shows up, so the stars just wait to fade, and traffic cars spin in place round the stopped hero (the blocked U-turn in traffic.gd `_step` flips back and forth). Wanted cops should spawn and chase into view; the bot should drive away from the last cruiser it saw; a blocked car turns round once, smoothly.
- [ ] CI/CD speed pass (the `ci` skill): audit the last 150 runs, cut macOS slot use, film reels faster, budget each job. Asked 2026-12-13, deferred to the usage reset.
- [ ] Landing page refresh in the style of joshuatree, keyrate and plank. Asked 2026-12-13, deferred to the usage reset.

## Ingested 2026-12-17
- [ ] (Note "Vancouver vice") "Can we get this quality": https://x.com/threejs/status/2132517980106113184
- [ ] (Note "Vancouver vice") Reference, no comment given: https://x.com/xikhar/status/2131710174582960467

## Ingested 2026-12-25
- [ ] (Note "Vancouver vice") Play in your browser doesn't work at all, at least on mobile.
- [ ] (Note "Vancouver vice") New character with a story, script and model. Details are in the wiki, `vancouvervice.md`; waits on a profile from Joshua.
