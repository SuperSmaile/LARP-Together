# 게임 클래스 껍데기. pak엔 안 들어감
import unreal
EAL = unreal.EditorAssetLibrary
AT = unreal.AssetToolsHelpers.get_asset_tools()
BPL = unreal.BlueprintEditorLibrary
LT = unreal.LarpToolsLibrary

def fresh(path):
    if EAL.does_asset_exist(path): EAL.delete_asset(path)

def mesh_stub(p):
    if EAL.does_asset_exist(p): return
    m = unreal.DynamicMesh()
    unreal.GeometryScript_Primitives.append_box(m, unreal.GeometryScriptPrimitiveOptions(), unreal.Transform(), 20, 20, 20, 0, 0, 0, unreal.GeometryScriptPrimitiveOriginMode.CENTER)
    o = unreal.GeometryScriptCreateNewStaticMeshAssetOptions(); o.set_editor_property("enable_collision", False)
    sm, res = unreal.GeometryScript_NewAssetUtils.create_new_static_mesh_asset_from_mesh(m, p, o)
    EAL.save_asset(p, only_if_is_dirty=False)
    unreal.log("LARP_ mesh stub " + p + " " + str(res))

def split(path):
    d, n = path.rsplit("/", 1); return d, n

for n in ["DarkLeather", "DarkRubber", "DarkMetal", "Leather", "OldLeather", "Rubber", "DarkCloth", "Black", "STShInside", "Gray", "STShStraps", "Blaugrau"]:
    p = "/Game/Materials/" + n
    if not EAL.does_asset_exist(p):
        AT.create_asset(n, "/Game/Materials", unreal.Material, unreal.MaterialFactoryNew())
        EAL.save_asset(p, only_if_is_dirty=False)

if EAL.does_asset_exist("/Game/Materials/Cloth"): EAL.delete_asset("/Game/Materials/Cloth")

import os, struct, wave, tempfile
wav = os.path.join(tempfile.gettempdir(), "larp_silence.wav")
with wave.open(wav, "wb") as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(22050); w.writeframes(b"\0\0" * 2205)
for n in ["PickUp", "MediumDrop"]:
    p = "/Game/Sound/" + n
    if not EAL.does_asset_exist(p):
        t = unreal.AssetImportTask(); t.filename = wav; t.destination_path = "/Game/Sound"; t.destination_name = n
        t.automated = True; t.save = True; t.replace_existing = True
        AT.import_asset_tasks([t])

for p in ["/Game/Meshes/Box/20x30Box", "/Game/Meshes/PriceTag", "/Game/Meshes/PriceSticker"]:
    mesh_stub(p)

P = "/Game/ItemTypes"
if not EAL.does_asset_exist(P):
    e = AT.create_asset("ItemTypes", "/Game", unreal.UserDefinedEnum, unreal.EnumFactory())
else:
    e = unreal.load_asset(P)
unreal.log("LARP_ enum count %d" % LT.set_user_enum_count(e, 15))
EAL.save_asset(P, only_if_is_dirty=False)

P = "/Game/Items/ItemParent"
fresh(P)
bp = BPL.create_blueprint_asset_with_parent(P, unreal.Actor)
root = LT.add_scs_component(bp, unreal.StaticMeshComponent, "RootMesh", "None")
LT.add_scs_component(bp, unreal.StaticMeshComponent, "PriceTag", "RootMesh")
LT.add_scs_component(bp, unreal.TextRenderComponent, "PriceText", "RootMesh")
for var, g in [("RootMesh", "6AE44E2B-48841F66-36550F91-E829E728"),
               ("PriceTag", "55E2E10F-4893C446-C28105B8-96F35883"),
               ("PriceText", "92F00A82-468E0716-90830FBE-60924921")]:
    assert LT.set_scs_node_guid(bp, var, g), var
root.set_editor_property("static_mesh", unreal.load_asset("/Engine/BasicShapes/Cube"))

T = BPL.get_basic_type_by_name
obj = lambda c: BPL.get_object_reference_type(c)
xf = BPL.get_struct_type(unreal.Transform.static_struct())
V = [
    ("DefaultPrice", T("int64")), ("CurrentPrice", T("int64")), ("SellingPrice", T("int64")),
    ("IsForSale", T("bool")), ("CanBeEquipped", T("bool")), ("EquippedTransform", xf),
    ("PickUpSounds", obj(unreal.SoundBase)), ("DropSounds", obj(unreal.SoundBase)), ("UseSounds", obj(unreal.SoundBase)),
    ("MetalsRestored", T("bool")), ("WoodRestored", T("bool")), ("Toggled", T("bool")), ("InContainer", T("bool")),
    ("Durability", T("int")), ("MaxDurability", T("int")), ("DurabilityAffectsPrice", T("bool")),
    ("PartSlotNumber", T("name")), ("MeshAttached", obj(unreal.StaticMesh)),
    ("DefaultMetalContent", T("int")), ("CurrentMetalContent", T("real")), ("IsUpRight", T("bool")),
    ("ForSaleSpawnTransformOffset", xf), ("IsPart", T("bool")), ("IsInMuseumSlot", T("bool")),
    ("ItemInBox", BPL.get_class_reference_type(unreal.Actor)), ("ShippingBoxModel", obj(unreal.StaticMesh)), ("BoxOffset", xf),
    ("ItemName", T("string")), ("CrosshairDisplayName", T("string")), ("IncompletePriceModifier", T("int64")),
    ("BeyondRepair", T("bool")), ("Satiation", T("int")), ("Hydration", T("int")),
    ("DurabilityOutItem", BPL.get_class_reference_type(unreal.Actor)), ("DeletedOnDurabilityOut", T("bool")),
    ("DurabilityOutSound", obj(unreal.SoundBase)), ("PriceTagDisabled", T("bool")), ("DebugItem", T("bool")),
    ("PartsChanceMultiplier", T("real")), ("Line1Text", T("text")), ("Line2Text", T("text")), ("Line3Text", T("text")),
    ("Line4Text", T("text")), ("AttachSound", obj(unreal.SoundBase)), ("DetachSound", obj(unreal.SoundBase)),
    ("ConfirmGrab", T("bool")), ("ConfirmGrabText", T("text")), ("IgnoreGunWalls", T("bool")),
]
for n, t in V:
    if not BPL.add_member_variable(bp, n, t): unreal.log_warning("LARP_ var failed " + n)
et = LT.get_enum_pin_type(e)
BPL.add_member_variable(bp, "ItemTypes", BPL.get_array_type(et))
BPL.compile_blueprint(bp)
EAL.save_asset(P, only_if_is_dirty=False)
unreal.log("LARP_ stub ItemParent:\n" + LT.describe_components(bp))
gc = BPL.generated_class(bp)
unreal.log("LARP_OK stubs, class " + gc.get_path_name())
