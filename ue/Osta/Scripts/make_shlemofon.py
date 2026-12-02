# 헤드셋 모자
import unreal, sys
EAL = unreal.EditorAssetLibrary
BPL = unreal.BlueprintEditorLibrary
LT = unreal.LarpToolsLibrary
ROOT = "/Game/Mods/LARPTogetherAssets"
MESH = ROOT + "/Meshes/SM_Shlemofon"
BP = ROOT + "/Items/Shlemofon"
SLOTS = ["Canvas", "Lining", "Leather", "Metal"]
MATS = ["/Game/Materials/Blaugrau", "/Game/Materials/DarkCloth", "/Game/Materials/DarkLeather", "/Game/Materials/DarkMetal"]
FORCE_PLACEHOLDER = "placeholder" in " ".join(sys.argv)

def V(x, y, z): return unreal.Vector(x, y, z)
def XF(loc=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1)):
    return unreal.Transform(V(*loc), unreal.Rotator(roll=rot[2], pitch=rot[0], yaw=rot[1]), V(*scale))

def build_placeholder():
    G = unreal.GeometryScript_Primitives
    m = unreal.DynamicMesh()
    def opt(mat):
        o = unreal.GeometryScriptPrimitiveOptions(); o.set_editor_property("material_id", mat); return o
    shell = unreal.DynamicMesh()
    G.append_sphere_lat_long(shell, opt(0), XF(scale=(0.95, 1.15, 1.05)), 10.0, 24, 32, unreal.GeometryScriptPrimitiveOriginMode.CENTER)
    cut = unreal.GeometryScriptMeshPlaneCutOptions(); cut.set_editor_property("fill_holes", True); cut.set_editor_property("flip_cut_side", False)
    unreal.GeometryScript_MeshBooleans.apply_mesh_plane_cut(shell, XF(loc=(0, 0, -4), rot=(180, 0, 0)), cut)
    unreal.GeometryScript_MeshEdits.append_mesh(m, shell, XF())
    for x in (-3.4, 0.0, 3.4):
        G.append_capsule(m, opt(0), XF(loc=(x, 0, 9.6 - abs(x) * 0.25), rot=(90, 0, 0)), 1.5, 15.0, 4, 8, 8, unreal.GeometryScriptPrimitiveOriginMode.CENTER)
    G.append_capsule(m, opt(0), XF(loc=(0, 10.6, 0.5), rot=(0, 0, 90)), 1.8, 12.0, 4, 8, 8, unreal.GeometryScriptPrimitiveOriginMode.CENTER)
    for s in (-1, 1):
        G.append_box(m, opt(0), XF(loc=(s * 9.2, 0.5, -7.5)), 1.6, 8.0, 8.0, 0, 0, 0, unreal.GeometryScriptPrimitiveOriginMode.CENTER)
        G.append_cylinder(m, opt(1), XF(loc=(s * 10.2, 0.5, -6.0), rot=(0, 0, 90)), 3.2, 1.6, 16, 0, True, unreal.GeometryScriptPrimitiveOriginMode.CENTER)
    G.append_box(m, opt(2), XF(loc=(9.4, 2.0, -12.2)), 1.0, 2.2, 1.6, 0, 0, 0, unreal.GeometryScriptPrimitiveOriginMode.CENTER)
    unreal.GeometryScript_Normals.recompute_normals(m, unreal.GeometryScriptCalculateNormalsOptions())
    if EAL.does_asset_exist(MESH): EAL.delete_asset(MESH)
    o = unreal.GeometryScriptCreateNewStaticMeshAssetOptions()
    o.set_editor_property("enable_collision", False)
    sm, res = unreal.GeometryScript_NewAssetUtils.create_new_static_mesh_asset_from_mesh(m, MESH, o)
    unreal.log("LARP_ placeholder mesh %s %s" % (sm, res))
    return sm

import os
FBX = "./assets/shlemofon/SM_Shlemofon.fbx"

def import_fbx():
    if EAL.does_asset_exist(MESH): EAL.delete_asset(MESH)
    before = set(EAL.list_assets(ROOT, recursive=True))
    t = unreal.AssetImportTask(); t.filename = FBX; t.destination_path = ROOT + "/Meshes"; t.destination_name = "SM_Shlemofon"
    t.automated = True; t.replace_existing = True; t.save = True
    ui = unreal.FbxImportUI()
    ui.set_editor_property("import_materials", False); ui.set_editor_property("import_textures", False)
    ui.set_editor_property("import_as_skeletal", False); ui.set_editor_property("import_mesh", True)
    ui.static_mesh_import_data.set_editor_property("combine_meshes", True)
    ui.static_mesh_import_data.set_editor_property("auto_generate_collision", False)
    t.options = ui
    unreal.AssetToolsHelpers.get_asset_tools().import_asset_tasks([t])
    for a in set(EAL.list_assets(ROOT, recursive=True)) - before:
        n = a.split(".")[0]
        if n != MESH:
            unreal.log("LARP_ removing import extra " + n); EAL.delete_asset(n)
    return unreal.load_asset(MESH)

use_fbx = os.path.exists(FBX) and not FORCE_PLACEHOLDER
sm = import_fbx() if use_fbx else build_placeholder()
unreal.log("LARP_ mesh source: " + (FBX if use_fbx else "placeholder"))
gm = [unreal.load_asset(p) for p in MATS]
names = SLOTS
sms = list(sm.get_editor_property("static_materials"))
for i, st in enumerate(sms):
    nm = str(st.get_editor_property("material_slot_name"))
    k = next((j for j, w in enumerate(names) if w.lower() in nm.lower()), min(i, len(names) - 1))
    st.set_editor_property("material_interface", gm[k])
    if nm in ("", "None"): st.set_editor_property("material_slot_name", names[k])
    unreal.log("LARP_ slot %d %s -> %s" % (i, nm, MATS[k]))
sm.set_editor_property("static_materials", sms)
mats = [st.get_editor_property("material_interface") for st in sms]
dm = unreal.DynamicMesh()
ro = unreal.GeometryScriptCopyMeshFromAssetOptions()
dm, res = unreal.GeometryScript_AssetUtils.copy_mesh_from_static_mesh(sm, dm, ro, unreal.GeometryScriptMeshReadLOD())
co = unreal.GeometryScriptCollisionFromMeshOptions()
co.set_editor_property("method", unreal.GeometryScriptCollisionGenerationMethod.CONVEX_HULLS)
co.set_editor_property("max_convex_hulls_per_mesh", 1); co.set_editor_property("convex_hull_target_face_count", 20)
co.set_editor_property("emit_transaction", False)
unreal.GeometryScript_Collision.set_static_mesh_collision_from_mesh(dm, sm, co)
agg = sm.get_editor_property("body_setup").get_editor_property("agg_geom")
unreal.log("LARP_ collision convex=%d box=%d" % (len(agg.get_editor_property("convex_elems")), len(agg.get_editor_property("box_elems"))))
EAL.save_asset(MESH, only_if_is_dirty=False)
b = sm.get_bounds(); unreal.log("LARP_ mesh bounds origin=%s extent=%s" % (b.origin, b.box_extent))

if EAL.does_asset_exist(BP): EAL.delete_asset(BP)
parent = BPL.generated_class(unreal.load_asset("/Game/Items/ItemParent"))
bp = BPL.create_blueprint_asset_with_parent(BP, parent)
rm = LT.get_inherited_component_override(bp, "RootMesh")
rm.set_editor_property("static_mesh", sm)
rm.set_editor_property("override_materials", mats)
pt = LT.get_inherited_component_override(bp, "PriceTag")
pt.set_editor_property("static_mesh", unreal.load_asset("/Game/Meshes/PriceTag"))
pt.set_editor_property("relative_location", V(-6.64, 7.79, -9.98))
pt.set_editor_property("relative_rotation", unreal.Rotator(roll=21.5, pitch=-8.5, yaw=-6.4))
BPL.compile_blueprint(bp)
cdo = unreal.get_default_object(BPL.generated_class(bp))
snd = unreal.load_asset("/Game/Sound/PickUp"); drop = unreal.load_asset("/Game/Sound/MediumDrop")
vals = {
    "ItemName": "Soviet Tanker Helmet", "DefaultPrice": 9000, "DefaultMetalContent": 2,
    "PickUpSounds": snd, "DropSounds": drop, "UseSounds": snd, "AttachSound": snd, "DetachSound": snd,
    "MetalsRestored": True, "WoodRestored": True, "Durability": 1, "MaxDurability": 1, "DurabilityAffectsPrice": True,
    "IncompletePriceModifier": 80, "PartsChanceMultiplier": 1.0,
    "ShippingBoxModel": unreal.load_asset("/Game/Meshes/Box/20x30Box"),
    "BoxOffset": XF(rot=(0, 90, 0)), "ForSaleSpawnTransformOffset": XF(rot=(0, 20, 0)),
}

for k, v in vals.items():
    cdo.set_editor_property(k, v)
if not LT.set_property_from_text(cdo, "ItemTypes", "(NewEnumerator0,NewEnumerator4)"): unreal.log_warning("LARP_ ItemTypes not set")
EAL.save_asset(BP, only_if_is_dirty=False)
unreal.log("LARP_ shlemofon:\n" + LT.describe_components(bp))
unreal.log("LARP_OK " + BPL.generated_class(bp).get_path_name() + " name=" + cdo.get_editor_property("ItemName") + " types=" + LT.get_property_text(cdo, "ItemTypes"))
