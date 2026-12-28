# Run in the editor: python3 unreal/qa.py "$(cat unreal/crewneck_install.py)", after reimport_clothes.py. Black crewneck over a
# white collar on the player. It starts hidden, so the polo stays on: to wear it, hide Polo and show Crewneck.
import unreal
bp=unreal.load_asset("/Game/ThirdPerson/Blueprints/BP_ThirdPersonCharacter")
sds=unreal.get_engine_subsystem(unreal.SubobjectDataSubsystem)
COMPS={}
for h in sds.k2_gather_subobject_data_for_blueprint(bp):
    o=unreal.SubobjectDataBlueprintFunctionLibrary.get_object(unreal.SubobjectDataBlueprintFunctionLibrary.get_data(h))
    if o: COMPS[o.get_name()]=(o, h)
at=unreal.AssetToolsHelpers.get_asset_tools(); mel=unreal.MaterialEditingLibrary
P="/Game/VancouverVice/Joshua/Crewneck/"
mesh=unreal.load_asset(P+"SKM_Crewneck"); assert mesh, "crewneck.fbx is not imported, run reimport_clothes.py first"
mats={}
for name, color in (("M_CrewneckBlack", (0.012,0.012,0.014,1)), ("M_CrewneckCollar", (0.85,0.85,0.83,1))):
    if unreal.EditorAssetLibrary.does_asset_exist(P+name):
        mats[name]=unreal.load_asset(P+name); continue
    mat=mats[name]=at.create_asset(name, P[:-1], unreal.Material, unreal.MaterialFactoryNew())
    mat.set_editor_property("two_sided", True)  # the collar shows its inside
    c=mel.create_material_expression(mat, unreal.MaterialExpressionConstant3Vector, -300, 0)
    c.set_editor_property("constant", unreal.LinearColor(*color))
    mel.connect_material_property(c, "", unreal.MaterialProperty.MP_BASE_COLOR)
    r=mel.create_material_expression(mat, unreal.MaterialExpressionConstant, -300, 200); r.set_editor_property("r", 0.8)
    mel.connect_material_property(r, "", unreal.MaterialProperty.MP_ROUGHNESS)
    mel.recompile_material(mat); unreal.EditorAssetLibrary.save_loaded_asset(mat, False)
if "Crewneck_GEN_VARIABLE" in COMPS:
    comp=COMPS["Crewneck_GEN_VARIABLE"][0]
else:
    h,fail=sds.add_new_subobject(unreal.AddNewSubobjectParams(parent_handle=COMPS["CharacterMesh0"][1], new_class=unreal.SkeletalMeshComponent, blueprint_context=bp))
    print("add:", fail)
    sds.rename_subobject(h, unreal.Text("Crewneck"))
    comp=unreal.SubobjectDataBlueprintFunctionLibrary.get_object(unreal.SubobjectDataBlueprintFunctionLibrary.get_data(h))
    comp.set_editor_property("hidden_in_game", True)
comp.set_editor_property("skinned_asset", mesh)
slots=[str(m.get_editor_property("material_slot_name")) for m in mesh.materials]; print("slots", slots)
comp.set_editor_property("override_materials", [mats["M_CrewneckCollar" if "Collar" in n else "M_CrewneckBlack"] for n in slots])
unreal.BlueprintEditorLibrary.compile_blueprint(bp)
print(unreal.EditorAssetLibrary.save_loaded_asset(bp, False), comp.get_name(), comp.get_attach_parent().get_name() if comp.get_attach_parent() else None)
