# 은행 건물 만들기 (블렌더)
import bpy, bmesh, os, math
from mathutils import Vector, Matrix

OUT = r"./build/puppets"
EXPORTER = r"./tools/export_puppet.py"
BLEND = r"./assets/bank/bank2.blend"
FONT = r"C:/Windows/Fonts/georgiab.ttf"

bpy.ops.wm.read_factory_settings(use_empty=True)

SLOTS = ["brick", "plaster", "stone", "trim", "wood_dark", "wood_floor", "glass", "metal", "sign", "sign_text", "roof", "ceiling"]
COLORS = {
    "brick": (0.30, 0.085, 0.050), "plaster": (0.62, 0.55, 0.42), "stone": (0.30, 0.30, 0.28),
    "trim": (0.80, 0.80, 0.77), "wood_dark": (0.085, 0.045, 0.022), "wood_floor": (0.26, 0.15, 0.075),
    "glass": (0.33, 0.40, 0.43), "metal": (0.16, 0.16, 0.17), "sign": (0.012, 0.025, 0.075),
    "sign_text": (0.86, 0.84, 0.76), "roof": (0.075, 0.07, 0.07), "ceiling": (0.78, 0.76, 0.71),
}

def make_mat(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    rgb = COLORS[name]
    bsdf.inputs["Base Color"].default_value = (*rgb, 1)
    bsdf.inputs["Roughness"].default_value = {"glass": 0.05, "metal": 0.35, "sign_text": 0.4, "trim": 0.5}.get(name, 0.85)
    if name == "metal":
        bsdf.inputs["Metallic"].default_value = 0.9
    if name == "glass":
        bsdf.inputs["Transmission Weight"].default_value = 1.0
        bsdf.inputs["Base Color"].default_value = (*rgb, 1)
    if name in ("brick", "stone", "wood_floor", "roof"):
        uv = nt.nodes.new("ShaderNodeTexCoord")
        br = nt.nodes.new("ShaderNodeTexBrick")
        nt.links.new(uv.outputs["UV"], br.inputs["Vector"])
        br.inputs["Scale"].default_value = 1.0
        c1 = Vector(rgb);
        if name == "brick":
            br.inputs["Color1"].default_value = (*(c1 * 1.1), 1); br.inputs["Color2"].default_value = (*(c1 * 0.8), 1)
            br.inputs["Mortar"].default_value = (0.35, 0.32, 0.28, 1)
            br.inputs["Brick Width"].default_value = 0.25; br.inputs["Row Height"].default_value = 0.075
            br.inputs["Mortar Size"].default_value = 0.01
        elif name == "stone":
            br.inputs["Color1"].default_value = (*(c1 * 1.1), 1); br.inputs["Color2"].default_value = (*(c1 * 0.85), 1)
            br.inputs["Mortar"].default_value = (0.18, 0.18, 0.17, 1)
            br.inputs["Brick Width"].default_value = 0.6; br.inputs["Row Height"].default_value = 0.3
            br.inputs["Mortar Size"].default_value = 0.012
        elif name == "wood_floor":
            br.inputs["Color1"].default_value = (*(c1 * 1.1), 1); br.inputs["Color2"].default_value = (*(c1 * 0.8), 1)
            br.inputs["Mortar"].default_value = (*(c1 * 0.5), 1)
            br.inputs["Brick Width"].default_value = 1.2; br.inputs["Row Height"].default_value = 0.14
            br.inputs["Mortar Size"].default_value = 0.004
        else:
            br.inputs["Color1"].default_value = (*(c1 * 1.2), 1); br.inputs["Color2"].default_value = (*(c1 * 0.8), 1)
            br.inputs["Mortar"].default_value = (0.03, 0.03, 0.03, 1)
            br.inputs["Brick Width"].default_value = 0.3; br.inputs["Row Height"].default_value = 0.2
            br.inputs["Mortar Size"].default_value = 0.01
        nt.links.new(br.outputs["Color"], bsdf.inputs["Base Color"])
    return m

MATS = [make_mat(n) for n in SLOTS]
MI = {n: i for i, n in enumerate(SLOTS)}

GROUPS = {}

def grp(name):
    if name not in GROUPS:
        GROUPS[name] = bmesh.new()
    return GROUPS[name]

FACE_KEYS = {(0, -1): "-x", (0, 1): "+x", (1, -1): "-y", (1, 1): "+y", (2, -1): "-z", (2, 1): "+z"}

def box(g, x0, x1, y0, y1, z0, z1, m, faces=None):
    x0, x1 = min(x0, x1), max(x0, x1); y0, y1 = min(y0, y1), max(y0, y1); z0, z1 = min(z0, z1), max(z0, z1)
    bm = grp(g)
    vs = {}
    for ix, x in enumerate((x0, x1)):
        for iy, y in enumerate((y0, y1)):
            for iz, z in enumerate((z0, z1)):
                vs[ix, iy, iz] = bm.verts.new((x, y, z))
    quads = {
        "-x": [(0, 0, 0), (0, 0, 1), (0, 1, 1), (0, 1, 0)], "+x": [(1, 0, 0), (1, 1, 0), (1, 1, 1), (1, 0, 1)],
        "-y": [(0, 0, 0), (1, 0, 0), (1, 0, 1), (0, 0, 1)], "+y": [(0, 1, 0), (0, 1, 1), (1, 1, 1), (1, 1, 0)],
        "-z": [(0, 0, 0), (0, 1, 0), (1, 1, 0), (1, 0, 0)], "+z": [(0, 0, 1), (1, 0, 1), (1, 1, 1), (0, 1, 1)],
    }
    for k, q in quads.items():
        f = bm.faces.new([vs[c] for c in q])
        f.material_index = MI[(faces or {}).get(k, m)]

def pane(g, axis, c, a0, a1, z0, z1, face, m="glass"):
    bm = grp(g)
    if axis == "y":
        pts = [(a0, c, z0), (a1, c, z0), (a1, c, z1), (a0, c, z1)]
    else:
        pts = [(c, a0, z0), (c, a0, z1), (c, a1, z1), (c, a1, z0)]
    if face > 0:
        pts = pts[::-1]
    f = bm.faces.new([bm.verts.new(p) for p in pts])
    f.material_index = MI[m]

def hull(g, pts, m):
    bm = grp(g)
    vs = [bm.verts.new(p) for p in pts]
    res = bmesh.ops.convex_hull(bm, input=vs)
    for e in res["geom"]:
        if isinstance(e, bmesh.types.BMFace):
            e.material_index = MI[m]
    bmesh.ops.delete(bm, geom=[v for v in res.get("geom_interior", []) if isinstance(v, bmesh.types.BMVert)], context="VERTS")

def cyl(g, x, y, z0, z1, r, m, seg=8):
    bm = grp(g)
    h = z1 - z0
    mat = Matrix.Translation((x, y, (z0 + z1) / 2))
    res = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=seg, radius1=r, radius2=r, depth=h, matrix=mat)
    fs = {f for v in res["verts"] for f in v.link_faces}
    for f in fs:
        f.material_index = MI[m]

def cyl_y(g, x, y0, y1, z, r, m, seg=10):
    bm = grp(g)
    mat = Matrix.Translation((x, (y0 + y1) / 2, z)) @ Matrix.Rotation(math.pi / 2, 4, "X")
    res = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=seg, radius1=r, radius2=r, depth=y1 - y0, matrix=mat)
    for f in {f for v in res["verts"] for f in v.link_faces}:
        f.material_index = MI[m]

def cyl_x(g, x0, x1, y, z, r, m, seg=10):
    bm = grp(g)
    mat = Matrix.Translation(((x0 + x1) / 2, y, z)) @ Matrix.Rotation(math.pi / 2, 4, "Y")
    res = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=seg, radius1=r, radius2=r, depth=x1 - x0, matrix=mat)
    for f in {f for v in res["verts"] for f in v.link_faces}:
        f.material_index = MI[m]

def cone(g, x, y, z0, z1, r0, r1, m, seg=10):
    bm = grp(g)
    res = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=seg, radius1=r0, radius2=r1, depth=z1 - z0,
                                matrix=Matrix.Translation((x, y, (z0 + z1) / 2)))
    for f in {f for v in res["verts"] for f in v.link_faces}:
        f.material_index = MI[m]

def wall_holes(g, x0, x1, y0, y1, z0, z1, holes, m, faces=None):
    xs = sorted({x0, x1} | {h[0] for h in holes} | {h[1] for h in holes})
    xs = [x for x in xs if x0 <= x <= x1]
    for a, b in zip(xs, xs[1:]):
        mid = (a + b) / 2
        cut = sorted([(h[2], h[3]) for h in holes if h[0] < mid < h[1]])
        z = z0
        for hz0, hz1 in cut:
            if hz0 > z + 1e-6:
                box(g, a, b, y0, y1, z, hz0, m, faces)
            z = max(z, hz1)
        if z1 > z + 1e-6:
            box(g, a, b, y0, y1, z, z1, m, faces)

W2 = 4.0
D2 = 3.0
T_SIDE = 0.30
YF = -D2
Y_OUT = -2.86
Y_IN = -2.70
XI = W2 - T_SIDE
YB = D2 - T_SIDE
FL = 0.12
CEIL = 3.40
EAVE = 7.30
RIDGE = 8.90
ROOF_T = 0.15
SLOPE = (RIDGE - EAVE) / D2

DOOR = (-0.75, 0.75, 0.0, 3.00)
WIN_G = [(-3.40, -1.60, 0.92, 2.90), (1.60, 3.40, 0.92, 2.90)]
WIN_U = [(c - 0.55, c + 0.55, 4.32, 6.00) for c in (-2.60, 0.0, 2.60)]
HOLES = [DOOR] + WIN_G + WIN_U

wall_holes("shell", -W2, W2, YF, Y_OUT, 0, EAVE, HOLES, "brick")
wall_holes("shell", -XI, XI, Y_OUT, Y_IN, 0, EAVE, HOLES, "plaster")
box("shell", -XI + 0.01, XI - 0.01, YF, Y_OUT, EAVE, EAVE + 0.1, "brick")
box("shell", -XI + 0.01, XI - 0.01, Y_OUT, Y_IN, EAVE, EAVE + 0.1, "plaster")
box("shell", -W2, -XI, Y_OUT, D2, 0, EAVE, "brick", {"+x": "plaster"})
box("shell", XI, W2, Y_OUT, D2, 0, EAVE, "brick", {"-x": "plaster"})
box("shell", -XI, XI, YB, D2, 0, EAVE, "brick", {"-y": "plaster"})
hull("shell", [(x, y, z) for x in (-XI, XI) for (y, z) in ((YB, EAVE), (D2, EAVE), (YB, EAVE + (D2 - YB) * SLOPE))], "brick")
for s in (-1, 1):
    pts = []
    for x in (s * XI, s * W2):
        pts += [(x, YF, EAVE), (x, D2, EAVE), (x, 0, RIDGE)]
    hull("shell", pts, "brick")
box("shell", -XI, XI, Y_IN, YB, 0, FL, "wood_floor")
box("shell", -XI, XI, Y_IN, YB, CEIL, CEIL + 0.2, "plaster", {"-z": "ceiling"})
RX = W2 + 0.10
y_e = YF - 0.35; z_e = EAVE - 0.35 * SLOPE
front = [(x, y, z + dz) for x in (-RX, RX) for (y, z) in ((y_e, z_e), (0, RIDGE)) for dz in (0, ROOF_T)]
back = [(x, y, z + dz) for x in (-RX, RX) for (y, z) in ((0, RIDGE), (D2, EAVE)) for dz in (0, ROOF_T)]
hull("roof", front, "roof"); hull("roof", back, "roof")
box("roof", -RX + 0.01, RX - 0.01, -0.09, 0.09, RIDGE + ROOF_T - 0.02, RIDGE + ROOF_T + 0.07, "metal")
box("roof", 1.9, 2.5, 0.9, 1.5, 7.6, 9.9, "brick")
box("roof", 1.85, 2.55, 0.85, 1.55, 9.9, 10.0, "stone")
box("roof", -RX, RX, y_e - 0.06, y_e + 0.06, z_e - 0.12, z_e - 0.02, "metal")
for s in (-1, 1):
    cyl("roof", s * (W2 - 0.12), YF - 0.07, 0.15, z_e - 0.08, 0.045, "metal", seg=6)
    box("roof", s * (W2 - 0.12) - 0.06, s * (W2 - 0.12) + 0.06, YF - 0.12, YF, 0.10, 0.16, "metal")

for a, b in ((-W2, DOOR[0]), (DOOR[1], W2)):
    box("facade", a, b, YF - 0.04, YF, 0, 0.60, "stone")
    box("facade", a, b, YF - 0.06, YF, 0.60, 0.66, "stone")
box("facade", DOOR[0], DOOR[1], YF - 0.04, Y_IN, 0, FL, "stone")
box("facade", -1.05, 1.05, YF - 0.34, YF - 0.04, 0, FL, "stone")
box("facade", -W2, W2, YF - 0.05, YF, 3.80, 3.95, "trim")
for e in (0.02, 0.05):
    zz = (6.80, 6.95) if e == 0.02 else (6.95, 7.18)
    dy = 0.08 if e == 0.02 else 0.20
    box("facade", -W2, W2, YF - dy, YF, zz[0], zz[1], "trim")
    for s_ in (-1, 1):
        box("facade", s_ * W2, s_ * (W2 + e), YF - dy, YF, zz[0], zz[1], "trim")
def window(x0, x1, z0, z1, mull=(), trans=(), fw=0.08, yf=Y_OUT + 0.01, m="trim"):
    d = 0.07
    box("facade", x0, x0 + fw, yf, yf + d, z0, z1, m)
    box("facade", x1 - fw, x1, yf, yf + d, z0, z1, m)
    box("facade", x0 + fw, x1 - fw, yf, yf + d, z0, z0 + fw, m)
    box("facade", x0 + fw, x1 - fw, yf, yf + d, z1 - fw, z1, m)
    th = fw / 2 * 0.8
    cuts = [z0 + fw] + [v for tz in sorted(trans) for v in (tz - th, tz + th)] + [z1 - fw]
    for mx in mull:
        for za, zb in zip(cuts[0::2], cuts[1::2]):
            box("facade", mx - th, mx + th, yf, yf + d, za, zb, m)
    for tz in trans:
        box("facade", x0 + fw, x1 - fw, yf, yf + d, tz - th, tz + th, m)
    pane("facade", "y", yf + 0.035, x0 + fw - 0.01, x1 - fw + 0.01, z0 + fw - 0.01, z1 - fw + 0.01, -1)

for x0, x1, z0, z1 in WIN_G:
    window(x0, x1, z0, z1, mull=((x0 + x1) / 2,), trans=(z1 - 0.50,), fw=0.10, yf=YF + 0.12)
    box("facade", x0 - 0.08, x1 + 0.08, YF - 0.07, YF + 0.13, z0 - 0.09, z0 + 0.01, "stone")
    box("facade", x0 - 0.12, x1 + 0.12, YF - 0.03, YF, z1, z1 + 0.18, "stone")
    box("facade", x0 - 0.05, x1 + 0.05, YF + 0.18, Y_IN + 0.12, z0 - 0.025, z0 + 0.015, "wood_dark")
for x0, x1, z0, z1 in WIN_U:
    cx = (x0 + x1) / 2
    window(x0, x1, z0, z1, mull=(cx,), trans=(z1 - 0.45,), fw=0.07, yf=YF + 0.12)
    box("facade", x0 - 0.06, x1 + 0.06, YF - 0.07, YF + 0.13, z0 - 0.09, z0 + 0.01, "stone")
    for a, b in ((x0 - 0.12, x0), (x1, x1 + 0.12)):
        box("facade", a, b, YF - 0.025, YF, z0, z1, "trim")
    box("facade", x0 - 0.12, x1 + 0.12, YF - 0.025, YF, z1, z1 + 0.12, "trim")
    box("facade", x0 - 0.18, x1 + 0.18, YF - 0.09, YF, z1 + 0.12, z1 + 0.20, "trim")
    box("facade", x0 + 0.05, x1 - 0.05, Y_IN + 0.02, Y_IN + 0.04, z0 + 0.3, z1 - 0.02, "plaster")

dx0, dx1 = DOOR[0], DOOR[1]
DOOR_TOP = 2.55
box("facade", dx0, dx0 + 0.05, YF + 0.10, Y_IN, FL, DOOR[3], "wood_dark")
box("facade", dx1 - 0.05, dx1, YF + 0.10, Y_IN, FL, DOOR[3], "wood_dark")
box("facade", dx0 + 0.05, dx1 - 0.05, YF + 0.10, Y_IN, DOOR_TOP, DOOR_TOP + 0.08, "wood_dark")
box("facade", dx0 + 0.05, dx1 - 0.05, YF + 0.10, Y_IN, DOOR[3] - 0.05, DOOR[3], "wood_dark")
box("facade", -0.025, 0.025, YF + 0.10, YF + 0.17, DOOR_TOP + 0.08, DOOR[3] - 0.05, "wood_dark")
pane("facade", "y", YF + 0.135, dx0 + 0.04, dx1 - 0.04, DOOR_TOP + 0.07, DOOR[3] - 0.04, -1)
for a, b in ((dx0 - 0.14, dx0), (dx1, dx1 + 0.14)):
    box("facade", a, b, YF - 0.03, YF, 0.66, DOOR[3], "trim")
box("facade", dx0 - 0.14, dx1 + 0.14, YF - 0.03, YF, DOOR[3], DOOR[3] + 0.12, "trim")
LEAF_W, LEAF_T = 0.68, 0.05
for s in (-1, 1):
    a = s * (dx1 + 0.01); b = s * (dx1 + 0.01 + LEAF_W)
    y0 = Y_IN; y1 = Y_IN + LEAF_T
    box("interior", a, b, y0, y1, FL + 0.01, DOOR_TOP - 0.01, "wood_dark")
    lo, hi = min(a, b), max(a, b)
    box("interior", lo + 0.10, hi - 0.10, y1, y1 + 0.02, FL + 0.15, FL + 0.95, "wood_dark")
    pane("interior", "y", y1 + 0.01, lo + 0.10, hi - 0.10, FL + 1.10, DOOR_TOP - 0.15, +1)
    hx = s * (dx1 + 0.01 + LEAF_W - 0.07)
    box("interior", hx - 0.02, hx + 0.02, y1, y1 + 0.07, 1.00, 1.20, "metal")

SX = 1.45
box("facade", -SX - 0.05, SX + 0.05, YF - 0.035, YF, 3.13, 3.72, "trim")
box("facade", -SX, SX, YF - 0.06, YF, 3.18, 3.67, "sign")
for s in (1,):
    lx = s * 1.25
    box("facade", lx - 0.04, lx + 0.04, YF - 0.30, YF, 2.62, 2.66, "metal")
    cone("facade", lx, YF - 0.30, 2.35, 2.63, 0.09, 0.05, "metal", seg=8)
    cyl("facade", lx, YF - 0.30, 2.40, 2.56, 0.075, "glass", seg=8)

for x0, x1, y0, y1 in ((-XI, -XI + 0.02, Y_IN, YB), (XI - 0.02, XI, Y_IN, YB), (-XI + 0.02, XI - 0.02, YB - 0.02, YB)):
    box("interior", x0, x1, y0, y1, FL, FL + 0.12, "wood_dark")
for x0, x1 in ((-XI + 0.02, -3.40), (-1.60, dx0), (dx1, 1.60), (3.40, XI - 0.02)):
    box("interior", x0, x1, Y_IN, Y_IN + 0.02, FL, FL + 0.12, "wood_dark")
for x0, x1, y0, y1 in ((-XI, -XI + 0.03, Y_IN, 0.97), (XI - 0.03, XI, Y_IN, 0.97)):
    box("interior", x0, x1, y0, y1, 0.98, 1.03, "wood_dark")
for x0, x1 in ((-XI + 0.03, -3.40), (-1.60, -1.47), (1.47, 1.60), (3.40, XI - 0.03)):
    box("interior", x0, x1, Y_IN, Y_IN + 0.03, 0.98, 1.03, "wood_dark")
for x0, x1, y0, y1 in ((-XI, -XI + 0.06, Y_IN, YB), (XI - 0.06, XI, Y_IN, YB), (-XI + 0.06, XI - 0.06, Y_IN, Y_IN + 0.06)):
    box("interior", x0, x1, y0, y1, CEIL - 0.08, CEIL, "trim")

CF = 0.55
TOP = 1.08
box("interior", -XI, XI, CF + 0.08, 1.25, FL, FL + 0.10, "wood_dark")
box("interior", -XI, XI, CF + 0.04, 1.25, FL + 0.10, TOP - 0.06, "wood_dark")
box("interior", -XI, XI, CF + 0.02, 1.25, TOP - 0.06, TOP - 0.02, "wood_dark")
box("interior", -XI, XI, CF, 1.30, TOP - 0.02, TOP + 0.03, "wood_dark")
px = [-XI + 0.15 + i * 0.92 for i in range(8)]
for x in px:
    if x + 0.74 > XI - 0.1:
        break
    box("interior", x, x + 0.74, CF + 0.025, CF + 0.04, FL + 0.22, TOP - 0.16, "wood_dark")
PY0, PY1 = 0.97, 1.05
TOP_T = TOP + 0.03
RAIL_HI = 2.30
posts = [-XI + 0.04, -2.45, -1.20, -0.45, 0.45, 1.20, 2.45, XI - 0.04]
for x in posts:
    box("interior", x - 0.04, x + 0.04, PY0 - 0.01, PY1 + 0.01, TOP_T, RAIL_HI + 0.08, "wood_dark")
box("interior", -XI, XI, PY0, PY1, TOP_T, TOP_T + 0.10, "wood_dark")
box("interior", -XI, XI, PY0 - 0.02, PY1 + 0.02, RAIL_HI, RAIL_HI + 0.10, "wood_dark")
for a, b in zip(posts, posts[1:]):
    g0 = TOP_T + 0.10
    if a == -0.45:
        g0 = TOP_T + 0.46
        box("interior", a + 0.04, b - 0.04, PY0, PY1, g0 - 0.06, g0, "wood_dark")
    pane("interior", "y", 1.01, a + 0.03, b - 0.03, g0 - 0.01, RAIL_HI + 0.01, -1)
box("interior", -0.32, 0.32, 0.85, 1.20, TOP_T, TOP_T + 0.012, "metal")
for k in range(5):
    x = -0.24 + k * 0.12
    box("interior", x - 0.008, x + 0.008, 1.005, 1.015, TOP_T + 0.12, TOP_T + 0.40, "metal")
box("interior", -XI, XI, PY0, PY1, RAIL_HI + 0.10, CEIL, "plaster")
box("interior", -0.65, 0.65, PY0 - 0.025, PY0, 2.55, 2.85, "sign")
box("interior", -0.69, 0.69, PY0 - 0.012, PY0, 2.51, 2.89, "trim")

box("interior", 2.1, 3.5, YB - 0.6, YB, FL, 2.0, "metal")
box("interior", 2.25, 3.35, YB - 0.62, YB - 0.6, FL + 0.15, 1.85, "metal")
cyl_y("interior", 2.8, YB - 0.70, YB - 0.62, 1.05, 0.16, "metal")
cyl_y("interior", 2.8, YB - 0.74, YB - 0.70, 1.05, 0.04, "metal")
box("interior", -3.6, -1.9, YB - 0.45, YB, FL, 2.2, "wood_dark")
for z in (0.9, 1.5):
    box("interior", -3.55, -1.95, YB - 0.47, YB - 0.45, z - 0.01, z + 0.01, "wood_dark")
box("interior", -0.8, 0.8, 1.75, 2.35, 0.74, 0.78, "wood_dark")
for x in (-0.75, 0.70):
    box("interior", x, x + 0.05, 1.80, 2.30, FL, 0.74, "wood_dark")

box("interior", -XI, -XI + 0.42, -2.0, -0.4, 0.44, 0.49, "wood_dark")
box("interior", -XI, -XI + 0.05, -2.0, -0.4, 0.49, 0.95, "wood_dark")
for y in (-1.95, -0.50):
    box("interior", -XI + 0.05, -XI + 0.38, y, y + 0.05, FL, 0.44, "wood_dark")
box("interior", XI - 0.50, XI, -1.6, -0.6, 1.05, 1.10, "wood_dark")
box("interior", XI - 0.08, XI, -1.6, -0.6, FL, 1.05, "wood_dark")
box("interior", XI - 0.45, XI - 0.40, -1.55, -0.65, FL, 1.05, "wood_dark")
box("interior", XI - 0.02, XI, -1.45, -0.75, 1.40, 1.95, "sign")
box("interior", XI - 0.01, XI, -1.50, -0.70, 1.35, 2.00, "trim")
cyl_x("interior", -XI, -XI + 0.05, 0.0, 2.55, 0.17, "trim", seg=12)
cyl_x("interior", -XI + 0.05, -XI + 0.06, 0.0, 2.55, 0.15, "sign_text", seg=12)
for lx in (-1.4, 1.4):
    box("interior", lx - 0.01, lx + 0.01, -1.0, -0.98, 2.75, CEIL, "metal")
    cone("interior", lx, -0.99, 2.55, 2.78, 0.24, 0.05, "metal", seg=10)
    cyl("interior", lx, -0.99, 2.50, 2.58, 0.07, "glass", seg=8)

def text_mesh(body, size, center, extrude, spacing=1.0):
    cu = bpy.data.curves.new("txt", "FONT")
    try:
        cu.font = bpy.data.fonts.load(FONT)
    except Exception:
        pass
    cu.body = body; cu.size = size; cu.extrude = extrude
    cu.align_x = "CENTER"; cu.align_y = "CENTER"
    cu.space_character = spacing
    cu.resolution_u = 2
    ob = bpy.data.objects.new("tmp_txt", cu); bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(ob); bpy.data.curves.remove(cu)
    me.transform(Matrix.Translation(center) @ Matrix.Rotation(math.pi / 2, 4, "X"))
    return me

def add_text(name, body, size, center, extrude, spacing=1.0, flip=False):
    me = text_mesh(body, size, center, extrude, spacing)
    if flip:
        pass
    me.materials.clear(); me.materials.append(MATS[MI["sign_text"]])
    o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o)
    return o

txt1 = add_text("SignText", "BANK", 0.40, (0, YF - 0.06 - 0.012, 3.425), 0.012, spacing=1.25)
txt2 = add_text("CashText", "CASHIER", 0.15, (0, PY0 - 0.025 - 0.006, 2.70), 0.006, spacing=1.1)

from mathutils.geometry import tessellate_polygon

def _clip2(subj, clip):
    out = subj
    for i in range(len(clip)):
        a, b = clip[i], clip[(i + 1) % len(clip)]
        inp, out = out, []
        if not inp:
            break
        def ins(p):
            return (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0]) >= -1e-12
        s = inp[-1]
        for e in inp:
            if ins(e):
                if not ins(s):
                    out.append(_isect(s, e, a, b))
                out.append(e)
            elif ins(s):
                out.append(_isect(s, e, a, b))
            s = e
    return out

def _isect(p, q, a, b):
    den = (p[0] - q[0]) * (a[1] - b[1]) - (p[1] - q[1]) * (a[0] - b[0])
    if abs(den) < 1e-15:
        return q
    t = ((p[0] - a[0]) * (a[1] - b[1]) - (p[1] - a[1]) * (a[0] - b[0])) / den
    return (p[0] + t * (q[0] - p[0]), p[1] + t * (q[1] - p[1]))

def _area2(P):
    return sum(P[i][0] * P[(i + 1) % len(P)][1] - P[(i + 1) % len(P)][0] * P[i][1] for i in range(len(P))) / 2

def _in_tri(p, t):
    (ax, ay), (bx, by), (cx, cy) = t
    d1 = (bx - ax) * (p[1] - ay) - (by - ay) * (p[0] - ax)
    d2 = (cx - bx) * (p[1] - by) - (cy - by) * (p[0] - bx)
    d3 = (ax - cx) * (p[1] - cy) - (ay - cy) * (p[0] - cx)
    return (d1 >= -1e-10 and d2 >= -1e-10 and d3 >= -1e-10) or (d1 <= 1e-10 and d2 <= 1e-10 and d3 <= 1e-10)

def cull_hidden(bms, tol=0.002):
    import bisect
    glass = MI["glass"]
    recs = {}
    for bi, bm in enumerate(bms):
        bm.normal_update()
        for f in bm.faces:
            if f.material_index == glass or f.calc_area() < 1e-9:
                continue
            n = f.normal.copy()
            sg = 1
            for k in range(3):
                if abs(n[k]) > 1e-4:
                    if n[k] < 0:
                        n = -n; sg = -1
                    break
            key = tuple(round(x, 2) for x in n)
            u = n.orthogonal().normalized(); v = n.cross(u)
            co = [l.vert.co for l in f.loops]
            P = [(c.dot(u), c.dot(v)) for c in co]
            tris = [[P[i] for i in t] for t in tessellate_polygon([co])]
            tris = [t if _area2(t) > 0 else t[::-1] for t in tris if abs(_area2(t)) > 1e-12]
            bb = (min(p[0] for p in P), min(p[1] for p in P), max(p[0] for p in P), max(p[1] for p in P))
            recs.setdefault(key, []).append((n.dot(co[0]), sg, bi, f, tris, bb, sum(abs(_area2(t)) for t in tris), (u, v)))
    kill = []
    for key, lst in recs.items():
        lst.sort(key=lambda r: r[0])
        ds = [r[0] for r in lst]
        for r in lst:
            d, sg, bi, f, tris, bb, ar, _ = r
            lo = bisect.bisect_left(ds, d - tol); hi = bisect.bisect_right(ds, d + tol)
            cov = [q for q in lst[lo:hi] if q[1] != sg and not (q[5][2] <= bb[0] or q[5][0] >= bb[2] or q[5][3] <= bb[1] or q[5][1] >= bb[3])]
            if not cov or not tris:
                continue
            s = 0.0
            for q in cov:
                for t in tris:
                    for t2 in q[4]:
                        c = _clip2(t, t2)
                        if len(c) >= 3:
                            s += abs(_area2(c))
            if s < ar * 0.9999 - 1e-8:
                continue
            ok = True
            for t in tris:
                for (wa, wb) in ((1 / 3, 1 / 3), (0.8, 0.1), (0.1, 0.8), (0.1, 0.1), (0.45, 0.45), (0.45, 0.1), (0.1, 0.45)):
                    p = (t[0][0] * (1 - wa - wb) + t[1][0] * wa + t[2][0] * wb, t[0][1] * (1 - wa - wb) + t[1][1] * wa + t[2][1] * wb)
                    if not any(_in_tri(p, t2) for q in cov for t2 in q[4]):
                        ok = False; break
                if not ok:
                    break
            if ok:
                kill.append((bi, f))
    for bi, bm in enumerate(bms):
        fs = [f for b, f in kill if b == bi]
        if fs:
            bmesh.ops.delete(bm, geom=fs, context="FACES")
    print("CULL hidden contact faces:", len(kill))

TEXT_BMS = []
for o in (txt1, txt2):
    b = bmesh.new(); b.from_mesh(o.data)
    TEXT_BMS.append(b)
for b in TEXT_BMS:
    for f in b.faces:
        f.material_index = MI["sign_text"]
for bm in GROUPS.values():
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
cull_hidden(list(GROUPS.values()) + TEXT_BMS)
for o, b in zip((txt1, txt2), TEXT_BMS):
    for f in b.faces:
        f.material_index = 0
    b.to_mesh(o.data); b.free()

objs = []
for g, bm in GROUPS.items():
    me = bpy.data.meshes.new(g)
    bm.to_mesh(me); bm.free()
    for m in MATS:
        me.materials.append(m)
    o = bpy.data.objects.new(g, me); bpy.context.scene.collection.objects.link(o)
    objs.append(o)
objs += [txt1, txt2]

def world_uv(me):
    if not me.uv_layers:
        me.uv_layers.new(name="UVMap")
    uvl = me.uv_layers.active.data
    Z = Vector((0, 0, 1))
    for p in me.polygons:
        n = p.normal
        if abs(n.z) > 0.98:
            t = Vector((1, 0, 0)); b = Vector((0, 1 if n.z > 0 else -1, 0))
        else:
            t = Z.cross(n).normalized(); b = n.cross(t).normalized()
            if b.z < 0:
                b = -b
        for li in p.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            uvl[li].uv = (co.dot(t), co.dot(b))

for o in objs:
    if o not in (txt1, txt2):
        world_uv(o.data)
    else:
        if not o.data.uv_layers:
            o.data.uv_layers.new(name="UVMap")
    for p in o.data.polygons:
        p.use_smooth = False

names = [o.name for o in objs]
tris = sum(len(o.data.polygons) and sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs)
print("BANK2 objects", names, "tris", tris)

pts = [o.matrix_world @ v.co for o in objs for v in o.data.vertices]
mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
print("BBOX", tuple(round(c, 3) for c in mn), tuple(round(c, 3) for c in mx))
target = max(mx.x - mn.x, mx.y - mn.y) * 100
chk = {}
exec(open(os.path.join(os.path.dirname(EXPORTER), "check_coplanar.py"), encoding="utf-8").read(), chk)
chk["check"](objs)
ns = {}
exec(open(EXPORTER, encoding="utf-8").read(), ns)
print("EXPORT", ns["export_prop"]("bank", names, OUT, target, 1.0, by_slot=True))
pcy = (mn.y + mx.y) / 2
print("PIVOT_Y_BLENDER", round(pcy, 3), "counter front UE X =", round(-(CF - pcy) * 100, 1),
      "back wall UE X =", round(-(D2 - pcy) * 100, 1), "facade UE X =", round(-(YF - pcy) * 100, 1))
os.makedirs(os.path.dirname(BLEND), exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=BLEND)
