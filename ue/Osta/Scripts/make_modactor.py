# 모드 액터
import unreal
P = "/Game/Mods/LARPTogetherAssets/ModActor"
lib = unreal.BlueprintEditorLibrary
if unreal.EditorAssetLibrary.does_asset_exist(P):
    unreal.EditorAssetLibrary.delete_asset(P)
bp = lib.create_blueprint_asset_with_parent(P, unreal.Actor)
lib.add_function_graph(bp, "PostBeginPlay")
lib.add_member_variable(bp, "LarpMarker", lib.get_basic_type_by_name("int"))
lib.compile_blueprint(bp)
cdo = unreal.get_default_object(lib.generated_class(bp))
cdo.set_editor_property("LarpMarker", 4242)
unreal.EditorAssetLibrary.save_asset(P, only_if_is_dirty=False)
unreal.log("LARP_OK created " + P + " marker=" + str(cdo.get_editor_property("LarpMarker")))
