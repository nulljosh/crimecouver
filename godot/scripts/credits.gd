extends RefCounted
## What the Credits screen says. Every asset that ships from someone else is named here with its licence.
const LINES := [
	["CRIMECOUVER", "A Scold game by Joshua Trommel"],
	["THE CITY", "Map data from OpenStreetMap contributors, under the Open Database License (ODbL) 1.0. openstreetmap.org/copyright\n\nSome building footprints from the Overture Maps Foundation (OpenStreetMap, Microsoft and Google footprints), ODbL 1.0. overturemaps.org\n\nBuilding heights in Vancouver contain information licensed under the Open Government Licence - Vancouver. opendata.vancouver.ca\n\nMountains from the Terrain Tiles on AWS (Mapzen): SRTM and 3DEP elevation courtesy of the U.S. Geological Survey, and Canadian elevation that contains information licensed under the Open Government Licence - Canada\n\nThe game's own map files are made from that data and are free to anyone under the same licence, at github.com/nulljosh/crimecouver"],
	["WEATHER", "Data Source: Environment and Climate Change Canada"],
	["PEOPLE, CARS AND PICTURES", "Some of the people, vehicles, and animations were made with AI image and 3D tools (Higgsfield, Meshy and Hyper3D Rodin) for this game. Nothing is made by AI while you play.\n\nThe pictures in the menus are shot in the game itself."],
	["ROADS AND WALLS", "Photo-scanned asphalt, brick, concrete, grass and gravel from ambientCG, public domain (CC0). ambientcg.com"],
	["MUSIC AND SOUND", "Every song and sound is made from scratch by the game's own tools. No samples, no recordings."],
	["LETTERS", "Seawall and Seawall Text, drawn for this game."],
	["A JOKE", "The streets are real. The story, the companies and the crimes are made up, and no business in Vancouver paid for this or approved it."],
]
## The engine and the libraries inside it, from Godot itself, so the list always matches the version that shipped.
static func engine() -> String:
	var out := PackedStringArray(["This game uses Godot Engine, under this licence:", "", Engine.get_license_text(), "", "Godot includes these, under their own licences:", ""])
	for c in Engine.get_copyright_info():
		var how := {}; var who := {}
		for p in c.parts:
			how[p.license] = true
			for w in p.copyright: who[w] = true
		out.append("%s (%s): %s" % [c.name, ", ".join(how.keys()), "; ".join(who.keys())])
	out.append("")
	var L: Dictionary = Engine.get_license_info()
	for k in L: out.append(String(k)); out.append(String(L[k])); out.append("")
	return "\n".join(out)
