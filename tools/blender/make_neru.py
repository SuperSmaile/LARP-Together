# 네루 = 미쿠 모델 + 머리/색 바꿈
import bpy, os, sys

ROOT = sys.argv[sys.argv.index("--") + 1]
A = os.path.join(ROOT, "assets")
NERU_BLEND = os.path.join(A, "miku-teto", "neru.blend")
TEX = os.path.join(A, "neru")

names = ["Body Main.001", "Eyes Miku.001", "Hair_002.001", "Hair_002.002", "Hair_002.003", "Hair_002.004",
         "Hair_002.005", "Hair_003.001", "Hair_004.002", "Miku Shirt.003", "Miku Shirt.004"]
with bpy.data.libraries.load(NERU_BLEND, link=False) as (src, dst):
    dst.objects = [n for n in names if n in src.objects]
coll = bpy.data.collections.get("Neru") or bpy.data.collections.new("Neru")
if coll.name not in bpy.context.scene.collection.children: bpy.context.scene.collection.children.link(coll)
rename = {"Body Main.001": "Neru Body", "Eyes Miku.001": "Neru Eyes", "Hair_004.002": "Neru Hairtail",
          "Miku Shirt.003": "Neru Shirt", "Miku Shirt.004": "Neru Shirt Trim"}
objs = []
for o, n in zip(dst.objects, [n for n in names]):
    if o is None: continue
    coll.objects.link(o)
    o.name = rename.get(n, "Neru " + n.replace(".", "_"))
    objs.append(o)

src_rig = bpy.data.objects["rig.001"]
rig = src_rig.copy(); rig.data = src_rig.data.copy(); rig.name = "rig.neru"
rig.location = (0.0, 0.0, 0.0)
coll.objects.link(rig)
for o in objs:
    for m in o.modifiers:
        if m.type == "ARMATURE": m.object = rig

def tex_mat(name, png):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    tn = next((n for n in nt.nodes if n.type == "TEX_IMAGE"), None) or nt.nodes.new("ShaderNodeTexImage")
    tn.image = bpy.data.images.load(os.path.join(TEX, png), check_existing=True)
    nt.links.new(tn.outputs["Color"], bsdf.inputs["Base Color"])
    return m
hair, eyes, shirt = tex_mat("Neru Hair", "neru_hair.png"), tex_mat("Neru Eyes", "neru_eyes.png"), tex_mat("Neru Shirt", "neru_shirt.png")
for o in objs:
    for i, slot in enumerate(o.material_slots):
        n = slot.material.name if slot.material else ""
        if n.startswith("Gradient"): o.material_slots[i].material = hair
        elif n.startswith("Miku Eyes"): o.material_slots[i].material = eyes
        elif n.startswith("Miku Shirt"): o.material_slots[i].material = shirt
        elif slot.material:
            base = bpy.data.materials.get(n.split(".")[0])
            if base: o.material_slots[i].material = base

out_blend = os.path.join(A, "miku-teto", "neru_work.blend")
bpy.ops.wm.save_as_mainfile(filepath=out_blend, copy=True)
print("NERU saved", out_blend, [o.name for o in objs])

ns = {}
exec(open(os.path.join(ROOT, "tools", "export_puppet.py"), encoding="utf-8").read(), ns)
ns["MESH_SEGMENT"]["Neru Eyes"] = "eyes"
ns["MESH_SEGMENT"]["Neru Hairtail"] = "hairtail"
r = ns["export_character"]("neru", "rig.neru", os.path.join(ROOT, "build", "puppets"))
print("NERU EXPORT rigid", r["verts"], "seam", r["seam_verts"], "unknown", r["unknown_bones"])
