# 헤드셋 모자
import bpy, bmesh, math, os
from mathutils import Vector

OUT = r"./assets\shlemofon"
COL = "COL_Shlemofon"

if COL in bpy.data.collections:
    col = bpy.data.collections[COL]
    for o in list(col.objects): bpy.data.objects.remove(o, do_unlink=True)
else:
    col = bpy.data.collections.new(COL); bpy.context.scene.collection.children.link(col)
for o in bpy.data.objects:
    if o.name == "Cube" and o.type == "MESH": o.hide_set(True); o.hide_render = True

def mat(name, rgb, rough):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*rgb, 1); b.inputs["Roughness"].default_value = rough
    m.diffuse_color = (*rgb, 1)
    return m
M_CANVAS = mat("Canvas", (0.075, 0.068, 0.062), 0.9)
M_LINING = mat("Lining", (0.42, 0.40, 0.36), 1.0)
M_LEATHER = mat("Leather", (0.16, 0.08, 0.04), 0.6)
M_METAL = mat("Metal", (0.2, 0.2, 0.2), 0.4)
MATS = [M_CANVAS, M_LINING, M_LEATHER, M_METAL]

def new_obj(name, bm, mats):
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me); col.objects.link(o)
    for m in mats: o.data.materials.append(m)
    for p in o.data.polygons: p.use_smooth = True
    return o

def solidify(o, t, offset=-1.0, rim_mat=1, inner_mat=1):
    s = o.modifiers.new("solid", "SOLIDIFY"); s.thickness = t; s.offset = offset
    s.use_even_offset = True; s.use_quality_normals = True
    s.material_offset = inner_mat; s.material_offset_rim = rim_mat
    return s

def smooth01(x): x = max(0.0, min(1.0, x)); return x * x * (3 - 2 * x)

RX, RY, RZ, CZ = 0.083, 0.100, 0.100, 0.0
def ell(phi, psi):
    d = Vector((math.sin(phi), -math.cos(psi) * math.cos(phi), math.sin(psi) * math.cos(phi)))
    return Vector((RX * d.x, RY * d.y, CZ + RZ * d.z)), Vector((d.x / RX, d.y / RY, d.z / RZ)).normalized()

PHI = math.radians(80)
NR = 5; ROLL_W = math.radians(150) / NR
PSI0, PSI1 = math.radians(12), math.radians(226)
NP, NS = 40, 20
bm = bmesh.new(); grid = []
for j in range(NS + 1):
    psi = PSI0 + (PSI1 - PSI0) * j / NS
    row = []
    pm = PHI - math.radians(14) * (1 - smooth01((psi - PSI0) / math.radians(30)))
    for i in range(NP + 1):
        phi = -pm + 2 * pm * i / NP
        p, n = ell(phi, psi)
        d = 0.0
        a = smooth01((psi - math.radians(30)) / math.radians(10)) * smooth01((math.radians(196) - psi) / math.radians(18))
        u = (phi + math.radians(75)) / ROLL_W
        if 0 <= u <= NR:
            fr = u - math.floor(u)
            d += 0.015 * a * (math.sin(math.pi * fr) ** 0.45)
        b = smooth01((psi - PSI0) / math.radians(4)) * smooth01((math.radians(28) - psi) / math.radians(6))
        d += 0.008 * b * smooth01((math.radians(70) - abs(phi)) / math.radians(15))
        d += 0.006 * smooth01((psi - math.radians(190)) / math.radians(35))
        row.append(bm.verts.new(p + n * d))
    grid.append(row)
for j in range(NS):
    for i in range(NP):
        bm.faces.new((grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]))
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
cap = new_obj("Cap", bm, MATS)
solidify(cap, 0.006, offset=-1.0)

def flap(side):
    bm = bmesh.new(); W, H = 8, 11
    y0, y1 = -0.050, 0.052
    z0, z1 = 0.030, -0.135
    rows = []
    for j in range(H + 1):
        t = j / H; z = z0 + (z1 - z0) * t
        k = 1.0 if t < 0.72 else math.sqrt(max(0.0, 1 - ((t - 0.72) / 0.28) ** 2))
        k = max(k, 0.18)
        yc = 0.004 + 0.012 * t
        row = []
        for i in range(W + 1):
            s = -1 + 2 * i / W
            y = yc + s * (y1 - y0) / 2 * k
            zz = max(-0.999, min(0.999, (z - CZ) / RZ))
            xr = RX * math.sqrt(max(0.0, 1 - zz * zz)) if z > CZ - 0.02 else RX * 0.98
            xr = max(xr, RX * 0.92)
            x = xr * math.sqrt(max(0.0, 1 - (y / (RY * 1.02)) ** 2)) + 0.001 + 0.012 * smooth01((t - 0.5) / 0.5)
            dz, dy = z + 0.030, y - 0.006
            r = math.sqrt(dz * dz + dy * dy)
            x += 0.007 * smooth01((0.034 - r) / 0.012)
            row.append(bm.verts.new((side * x, y, z)))
        rows.append(row)
    for j in range(H):
        for i in range(W):
            q = (rows[j][i], rows[j][i + 1], rows[j + 1][i + 1], rows[j + 1][i])
            bm.faces.new(tuple(reversed(q)) if side > 0 else q)
    o = new_obj("Flap%s" % ("R" if side > 0 else "L"), bm, MATS)
    solidify(o, 0.008, offset=-1.0)
    return o

flapL = flap(-1); flapR = flap(1)

def strip(name, pts, w, t, material_index):
    bm = bmesh.new(); prev = None
    for k, p in enumerate(pts):
        tng = (pts[min(k + 1, len(pts) - 1)] - pts[max(k - 1, 0)]).normalized()
        out = Vector((p.x, p.y * 0.3, 0)).normalized()
        side = tng.cross(out).normalized()
        ring = [bm.verts.new(p + side * sw * w / 2 + out * so * t / 2) for sw, so in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        if prev:
            for a in range(4): bm.faces.new((prev[a], prev[(a + 1) % 4], ring[(a + 1) % 4], ring[a]))
        else: bm.faces.new(tuple(reversed(ring)))
        prev = ring
    bm.faces.new(prev)
    o = new_obj(name, bm, MATS)
    for p in o.data.polygons: p.material_index = material_index; p.use_smooth = False
    return o

sL = [Vector((-0.093, 0.012, -0.128)), Vector((-0.088, 0.0, -0.150)), Vector((-0.074, -0.014, -0.168)), Vector((-0.056, -0.024, -0.176))]
sR = [Vector((0.093, 0.012, -0.128)), Vector((0.089, 0.002, -0.146)), Vector((0.082, -0.007, -0.158))]
strapL = strip("StrapL", sL, 0.017, 0.003, 0)
tab = strip("TabL", [Vector((-0.060, -0.022, -0.175)), Vector((-0.038, -0.030, -0.181))], 0.021, 0.004, 2)
strapR = strip("StrapR", sR, 0.017, 0.003, 0)
bpy.ops.mesh.primitive_torus_add(major_segments=4, minor_segments=4, major_radius=0.011, minor_radius=0.0018,
                                 location=(0.081, -0.008, -0.160), rotation=(math.radians(15), math.radians(80), math.radians(45)))
buckle = bpy.context.active_object; buckle.name = "Buckle"
for c in list(buckle.users_collection): c.objects.unlink(buckle)
col.objects.link(buckle)
buckle.data.materials.clear()
for m in MATS: buckle.data.materials.append(m)
for p in buckle.data.polygons: p.material_index = 3

bpy.ops.object.select_all(action="DESELECT")
parts = [cap, flapL, flapR, strapL, tab, strapR, buckle]
for o in parts: o.hide_set(False); o.select_set(True)
bpy.context.view_layer.objects.active = cap
bpy.ops.object.convert(target="MESH")
bpy.ops.object.join()
sm = bpy.context.active_object; sm.name = "SM_Shlemofon"
bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.01)
bpy.ops.object.mode_set(mode="OBJECT")
try:
    bpy.ops.object.shade_auto_smooth(angle=math.radians(50))
except Exception as ex:
    print("auto smooth:", ex)
tris = sum(len(p.vertices) - 2 for p in sm.data.polygons)
print("SM_Shlemofon tris", tris, "dims", tuple(round(v, 3) for v in sm.dimensions), "mats", [m.name for m in sm.data.materials])

os.makedirs(OUT, exist_ok=True)
bpy.ops.object.select_all(action="DESELECT"); sm.select_set(True); bpy.context.view_layer.objects.active = sm
bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, "SM_Shlemofon.fbx"), use_selection=True, apply_unit_scale=True,
                         apply_scale_options="FBX_SCALE_ALL", axis_forward="-Z", axis_up="Y", object_types={"MESH"},
                         use_mesh_modifiers=True, mesh_smooth_type="FACE", add_leaf_bones=False, bake_anim=False)
print("exported")
