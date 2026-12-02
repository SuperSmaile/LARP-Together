# 청크 라벨
import unreal
P = "/Game/Mods/LARPTogetherAssets/LarpChunkLabel"
if not unreal.EditorAssetLibrary.does_asset_exist(P):
    f = unreal.DataAssetFactory(); f.set_editor_property("data_asset_class", unreal.PrimaryAssetLabel)
    a = unreal.AssetToolsHelpers.get_asset_tools().create_asset("LarpChunkLabel", "/Game/Mods/LARPTogetherAssets", unreal.PrimaryAssetLabel, f)
else:
    a = unreal.load_asset(P)
r = a.get_editor_property("rules")
r.set_editor_property("chunk_id", 100); r.set_editor_property("priority", 100)
r.set_editor_property("cook_rule", unreal.PrimaryAssetCookRule.ALWAYS_COOK); r.set_editor_property("apply_recursively", False)
a.set_editor_property("rules", r)
a.set_editor_property("label_assets_in_my_directory", True)
unreal.EditorAssetLibrary.save_asset(P, only_if_is_dirty=False)
unreal.log("LARP_OK label chunk=" + str(a.get_editor_property("rules").get_editor_property("chunk_id")))
