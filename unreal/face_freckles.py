# Run in the editor: python3 unreal/qa.py "$(cat unreal/face_freckles.py)", before body_build.py, which bakes them into the
# face. Turns on MetaHuman's own freckles for Joshua's face; unreal/freckles.py only covers the body. Needs Core Data.
# Not run in Unreal yet, and the freckle setting names are not checked against the engine, so avatar.sh only runs it with
# FRECKLES=1.
import unreal
from metahuman_character_test_utils import ScopedMetaHumanCharacterEditor
mh = unreal.load_asset("/Game/Joshua")
sub = unreal.get_editor_subsystem(unreal.MetaHumanCharacterEditorSubsystem)
# commit_skin_settings crashes the editor when the skin textures are missing (docs/tech/unreal.md)
assert mh.get_editor_property("body_textures") and mh.get_editor_property("synthesized_face_textures"), "no skin textures, see docs/tech/unreal.md"
with ScopedMetaHumanCharacterEditor(character=mh):
    ss = mh.skin_settings   # change it in place: setting the whole struct on mh is refused
    fr = ss.get_editor_property("freckles")
    fr.set_editor_property("mask", unreal.MetaHumanCharacterFrecklesMask.TYPE1)
    fr.set_editor_property("density", 0.6); fr.set_editor_property("strength", 0.5)
    ss.set_editor_property("freckles", fr)
    sub.commit_skin_settings(mh, ss)
print("freckles", mh.skin_settings.get_editor_property("freckles"), "saved", unreal.EditorAssetLibrary.save_loaded_asset(mh, False))
