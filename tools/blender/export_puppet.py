# 블렌더 -> model.lua (인형). 블렌더 안에서 실행
import bpy, os, shutil, struct, zlib
from mathutils import Vector

SEGMENTS = [
    ("pelvis",   "root.x",               None,      ["root.x"]),
    ("spine1",   "spine_01.x",           "pelvis",  ["spine_01.x"]),
    ("spine2",   "spine_02.x",           "spine1",  ["spine_02.x"]),
    ("spine3",   "spine_03.x",           "spine2",  ["spine_03.x"]),
    ("neck",     "neck.x",               "spine3",  ["neck.x"]),
    ("head",     "head.x",               "neck",    ["head.x"]),
]
for s in ("l", "r"):
    SEGMENTS += [
        (f"clav_{s}",  f"shoulder.{s}",           "spine3",     [f"shoulder.{s}"]),
        (f"upper_{s}", f"c_arm_twist_offset.{s}", f"clav_{s}",  [f"c_arm_twist_offset.{s}", f"arm_stretch.{s}"]),
        (f"fore_{s}",  f"forearm_stretch.{s}",    f"upper_{s}", [f"forearm_stretch.{s}", f"forearm_twist.{s}"]),
        (f"hand_{s}",  f"hand.{s}",               f"fore_{s}",  [f"hand.{s}", f"index1.{s}", f"middle1.{s}", f"ring1.{s}",
                                                                 f"pinky1.{s}", f"thumb1.{s}"] +
                                                                [f"c_{f}{i}{suf}.{s}" for f in ("index", "middle", "ring", "pinky")
                                                                 for i, suf in ((1, "_base"), (2, ""), (3, ""))] +
                                                                [f"c_thumb2.{s}", f"c_thumb3.{s}"]),
        (f"thigh_{s}", f"thigh_twist.{s}",        "pelvis",     [f"thigh_twist.{s}", f"thigh_stretch.{s}"]),
        (f"shin_{s}",  f"leg_stretch.{s}",        f"thigh_{s}", [f"leg_stretch.{s}", f"leg_twist.{s}"]),
        (f"foot_{s}",  f"foot.{s}",               f"shin_{s}",  [f"foot.{s}", f"toes_01.{s}"]),
    ]
SEGMENTS += [
    ("eyes", "head.x", "head", []),
    ("eyelid", "head.x", "head", []),
    ("lash", "head.x", "head", []),
    ("upperlid", "head.x", "head", []),
    ("hairtail", "head.x", "head", []),
]
MESH_SEGMENT = {"Eyes Miku.001": "eyes", "Eyes.001": "eyes", "Hair_004.001": "hairtail"}
SEG_INDEX = {s[0]: i for i, s in enumerate(SEGMENTS)}
DETAIL_STD = 0.06
SEAM_SHARE = 0.05
HEAD_RIGID = 0.5
SKIN_TEX = "t_Gray.png"
EYE_WHITE_MAT = "White"
LID_LINE_MAT = "Black"

def mixed(acc):
    if len(acc) < 2:
        return False
    w = sorted(acc.values(), reverse=True)
    return w[1] / sum(w) > SEAM_SHARE

def influences(acc):
    items = sorted(acc.items(), key=lambda kv: -kv[1])[:4] or [("pelvis", 1.0)]
    s = sum(w for _, w in items)
    out = [(SEG_INDEX[n] + 1, w / s) for n, w in items]
    while len(out) < 4:
        out.append((0, 0.0))
    return out
BONE_TO_SEG = {b: s[0] for s in SEGMENTS for b in s[3]}

def to_ue(v, origin, scale):
    d = v - origin
    return (-d.y * 100 * scale, -d.x * 100 * scale, d.z * 100 * scale)

def to_ue_dir(n):
    return (-n.y, -n.x, n.z)

def solid_png(path, rgb):
    w = h = 4
    px = bytes(int(max(0, min(1, c)) * 255 + 0.5) for c in rgb[:3])
    raw = b"".join(b"\x00" + px * w for _ in range(h))
    def ch(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + ch(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) +
                ch(b"IDAT", zlib.compress(raw)) + ch(b"IEND", b""))

def material_texture(mat, out_dir, cache):
    if mat is None:
        key = "_none"
    else:
        key = mat.name
    if key in cache:
        return cache[key]
    fname = None
    if mat and mat.use_nodes:
        bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        img = None
        if bsdf and bsdf.inputs["Base Color"].is_linked:
            src = bsdf.inputs["Base Color"].links[0].from_node
            if src.type == "TEX_IMAGE":
                img = src.image
        if img and img.size[0] > 0:
            fname = "t_" + "".join(c if c.isalnum() else "_" for c in mat.name) + ".png"
            dst = os.path.join(out_dir, fname)
            srcp = bpy.path.abspath(img.filepath)
            if srcp.lower().endswith(".png") and os.path.exists(srcp):
                shutil.copyfile(srcp, dst)
            else:
                tmp = img.copy(); tmp.filepath_raw = dst; tmp.file_format = "PNG"; tmp.save(); bpy.data.images.remove(tmp)
        elif bsdf:
            fname = "c_" + "".join(c if c.isalnum() else "_" for c in mat.name) + ".png"
            solid_png(os.path.join(out_dir, fname), bsdf.inputs["Base Color"].default_value)
    if fname is None:
        fname = "c_none.png"
        solid_png(os.path.join(out_dir, fname), (0.8, 0.8, 0.8))
    cache[key] = fname
    return fname

def texture_stats(path):
    import numpy as np
    img = bpy.data.images.load(path, check_existing=False)
    img.colorspace_settings.name = "sRGB"
    px = np.array(img.pixels[:], dtype=np.float32).reshape(-1, 4)
    bpy.data.images.remove(img)
    a = px[:, 3] > 0.5
    rgb = px[a, :3] if a.any() else px[:, :3]
    lin = np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)
    avg = lin.mean(axis=0)
    lum = rgb @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
    return [float(x) for x in avg], float(lum.std())

def export_character(name, rig_name, out_root, scale=1.0, skip=()):
    out_dir = os.path.join(out_root, name)
    os.makedirs(out_dir, exist_ok=True)
    rig = bpy.data.objects[rig_name]
    old_pp = rig.data.pose_position
    rig.data.pose_position = "REST"
    bpy.context.view_layer.update()
    arm_inv = rig.matrix_world.inverted()
    bones = rig.data.bones
    root_head = bones["root.x"].head_local
    meshes = [o for o in bpy.data.objects if o.type == "MESH" and o.visible_get() and o.name not in skip
              and any(m.type == "ARMATURE" and m.object == rig for m in o.modifiers)]
    dg = bpy.context.evaluated_depsgraph_get()
    zmin = 1e9
    for o in meshes:
        ev = o.evaluated_get(dg); me = ev.to_mesh()
        mw = arm_inv @ o.matrix_world
        for v in me.vertices:
            zmin = min(zmin, (mw @ v.co).z)
        ev.to_mesh_clear()
    origin = Vector((root_head.x, root_head.y, zmin))

    segdata = {s[0]: {} for s in SEGMENTS}
    seamdata = {}
    pts_by_seg = {}
    tex_cache = {}
    unknown = {}
    for o in meshes:
        ev = o.evaluated_get(dg); me = ev.to_mesh()
        me.calc_loop_triangles()
        mw = arm_inv @ o.matrix_world
        nm = mw.to_3x3().inverted().transposed()
        gname = {g.index: g.name for g in o.vertex_groups}
        vseg_w = []
        for v in me.vertices:
            acc = {}
            for g in v.groups:
                bn = gname.get(g.group)
                sg = BONE_TO_SEG.get(bn)
                if sg is None:
                    if g.weight > 1e-4:
                        unknown[bn] = unknown.get(bn, 0) + 1
                    continue
                acc[sg] = acc.get(sg, 0) + g.weight
            tot = sum(acc.values())
            if tot > 0 and acc.get("head", 0) >= HEAD_RIGID * tot:
                acc = {"head": 1.0}
            vseg_w.append(acc)
        uvl = me.uv_layers.active.data if me.uv_layers.active else None
        corner_n = me.corner_normals if hasattr(me, "corner_normals") else None
        forced = MESH_SEGMENT.get(o.name)
        eye_boxes = []
        names_m = [ms.material.name if ms.material else None for ms in o.material_slots]
        if EYE_WHITE_MAT in names_m:
            wi = names_m.index(EYE_WHITE_MAT)
            for side in (1, -1):
                pts_w = [mw @ me.vertices[v].co for t in me.loop_triangles if t.material_index == wi for v in t.vertices
                         if (mw @ me.vertices[v].co).x * side > 0]
                if pts_w:
                    eye_boxes.append((min(q.x for q in pts_w) - 0.006, max(q.x for q in pts_w) + 0.006,
                                      min(q.z for q in pts_w), max(q.z for q in pts_w)))
        for tri in me.loop_triangles:
            acc = {}
            for vi in tri.vertices:
                for sg, w in vseg_w[vi].items():
                    acc[sg] = acc.get(sg, 0) + w
            seg = forced or (max(acc, key=acc.get) if acc else "pelvis")
            mat = o.material_slots[tri.material_index].material if o.material_slots else None
            if eye_boxes and mat is not None and mat.name == LID_LINE_MAT and not forced:
                c = mw @ tri.center
                for x0, x1, z0, z1 in eye_boxes:
                    if x0 < c.x < x1 and (z0 + z1) / 2 < c.z < z1 + 0.03 and c.y < -0.02:
                        seg = "upperlid"; forced = "upperlid"
                        pts_by_seg.setdefault("upperlid_box", []).append((z0, z1))
                        break
            tex = material_texture(mat, out_dir, tex_cache)
            is_seam = (not forced) and any(mixed(vseg_w[vi]) for vi in tri.vertices)
            if forced == "upperlid" and MESH_SEGMENT.get(o.name) != "upperlid":
                forced_tri = True
            else:
                forced_tri = False
            if mat is not None and mat.name == EYE_WHITE_MAT:
                for seg_name, key_tex, dx in (("eyelid", "__skin__", 0.2), ("lash", "__lash__", 0.3)):
                    sec2 = segdata[seg_name].setdefault(key_tex, {"v": [], "n": [], "uv": [], "i": [], "k": {}})
                    for li in tri.loops:
                        vi = me.loops[li].vertex_index
                        pp = to_ue(mw @ me.vertices[vi].co, origin, scale)
                        nn = to_ue_dir((nm @ (corner_n[li].vector if corner_n else me.loops[li].normal)).normalized())
                        pp = (pp[0] + nn[0] * dx, pp[1] + nn[1] * dx, pp[2] + nn[2] * dx)
                        k2 = (o.name, vi)
                        idx2 = sec2["k"].get(k2)
                        if idx2 is None:
                            idx2 = len(sec2["v"]); sec2["k"][k2] = idx2
                            sec2["v"].append(pp); sec2["n"].append(nn); sec2["uv"].append((0.5, 0.5))
                        sec2["i"].append(idx2)
                        pts_by_seg.setdefault(seg_name, []).append(pp)
            if forced:
                for vi in tri.vertices:
                    pts_by_seg.setdefault(forced, []).append(to_ue(mw @ me.vertices[vi].co, origin, scale))
            if forced_tri:
                forced = MESH_SEGMENT.get(o.name)

            if is_seam:
                sec = seamdata.setdefault(tex, {"v": [], "n": [], "uv": [], "i": [], "k": {}, "inf": []})
                for li in tri.loops:
                    vi = me.loops[li].vertex_index
                    p = to_ue(mw @ me.vertices[vi].co, origin, scale)
                    n = to_ue_dir((nm @ (corner_n[li].vector if corner_n else me.loops[li].normal)).normalized())
                    uv = (uvl[li].uv.x, 1.0 - uvl[li].uv.y) if uvl else (0.0, 0.0)
                    key = (o.name, vi, round(uv[0], 4), round(uv[1], 4), round(n[0], 2), round(n[1], 2), round(n[2], 2))
                    idx = sec["k"].get(key)
                    if idx is None:
                        idx = len(sec["v"]); sec["k"][key] = idx
                        sec["v"].append(p); sec["n"].append(n); sec["uv"].append(uv)
                        sec["inf"].append(influences(vseg_w[vi]))
                    sec["i"].append(idx)
                continue
            sec = segdata[seg].setdefault(tex, {"v": [], "n": [], "uv": [], "i": [], "k": {}})
            for li in tri.loops:
                vi = me.loops[li].vertex_index
                p = to_ue(mw @ me.vertices[vi].co, origin, scale)
                n = (nm @ (corner_n[li].vector if corner_n else me.loops[li].normal)).normalized()
                n = to_ue_dir(n)
                uv = (uvl[li].uv.x, 1.0 - uvl[li].uv.y) if uvl else (0.0, 0.0)
                key = (vi, round(uv[0], 4), round(uv[1], 4), round(n[0], 2), round(n[1], 2), round(n[2], 2))
                idx = sec["k"].get(key)
                if idx is None:
                    idx = len(sec["v"]); sec["k"][key] = idx
                    sec["v"].append(p); sec["n"].append(n); sec["uv"].append(uv)
                sec["i"].append(idx)
        ev.to_mesh_clear()

    def f(x):
        return ("%.3f" % x).rstrip("0").rstrip(".") if abs(x) > 1e-6 else "0"
    lines = ["-- generated by export_puppet.py; do not edit", "return {", f'name="{name}",', "segments={"]
    total_v = total_t = 0
    stats = {}
    def custom_pivot(sname):
        pts = pts_by_seg.get(sname)
        if not pts:
            return None
        mn = [min(p[i] for p in pts) for i in range(3)]; mx = [max(p[i] for p in pts) for i in range(3)]
        if sname == "eyes":
            return tuple((mn[i] + mx[i]) / 2 for i in range(3))
        if sname == "upperlid":
            return tuple((mn[i] + mx[i]) / 2 for i in range(3))
        if sname in ("eyelid", "lash"):
            return ((mn[0] + mx[0]) / 2, (mn[1] + mx[1]) / 2, mx[2] + 0.3)
        if sname == "hairtail":
            top = [p for p in pts if p[2] > mx[2] - 12]
            return (sum(p[0] for p in top) / len(top), 0.0, mx[2] - 10)
        return None
    for sname, bone, parent, _ in SEGMENTS:
        piv = custom_pivot(sname) or to_ue(bones[bone].head_local, origin, scale)
        lines.append(f'{{name="{sname}",parent={("\"" + parent + "\"") if parent else "nil"},'
                     f'pivot={{{f(piv[0])},{f(piv[1])},{f(piv[2])}}},sections={{')
        for tex, sec in segdata[sname].items():
            if tex == "__skin__":
                tex = SKIN_TEX
            if tex == "__lash__":
                tex = "t_Black.png"
            if tex not in stats:
                stats[tex] = texture_stats(os.path.join(out_dir, tex))
            avg, sd = stats[tex]
            mode = "tex" if (sd > DETAIL_STD or "Eyes" in tex) else "color"
            if sname in ("eyelid", "lash"):
                mode = "color"
            if sname in ("eyelid", "lash") and pts_by_seg.get("eyes"):
                front = max(q[0] for q in pts_by_seg["eyes"]) + (0.15 if sname == "eyelid" else 0.25)
                sec["v"] = [(max(q[0], front), q[1], q[2]) for q in sec["v"]]
            flat_v = ",".join(f"{f(p[0]-piv[0])},{f(p[1]-piv[1])},{f(p[2]-piv[2])}" for p in sec["v"])
            flat_n = ",".join(f"{f(n[0])},{f(n[1])},{f(n[2])}" for n in sec["n"])
            flat_uv = ",".join(f"{f(u[0])},{f(u[1])}" for u in sec["uv"])
            flat_i = ",".join(str(i) for i in sec["i"])
            lines.append(f'{{tex="{tex}",mode="{mode}",col={{{avg[0]:.4f},{avg[1]:.4f},{avg[2]:.4f}}},v={{{flat_v}}},n={{{flat_n}}},uv={{{flat_uv}}},i={{{flat_i}}}}},')
            total_v += len(sec["v"]); total_t += len(sec["i"]) // 3
        lines.append("}},")
    lines.append("},")
    seam_v = 0
    lines.append("seam={")
    for tex, sec in seamdata.items():
        if tex not in stats:
            stats[tex] = texture_stats(os.path.join(out_dir, tex))
        avg, sd = stats[tex]
        mode = "tex" if (sd > DETAIL_STD or "Eyes" in tex) else "color"
        flat_v = ",".join(f"{f(p[0])},{f(p[1])},{f(p[2])}" for p in sec["v"])
        flat_n = ",".join(f"{f(n[0])},{f(n[1])},{f(n[2])}" for n in sec["n"])
        flat_uv = ",".join(f"{f(u[0])},{f(u[1])}" for u in sec["uv"])
        flat_i = ",".join(str(i) for i in sec["i"])
        flat_w = ",".join(f"{s},{f(w)}" for inf in sec["inf"] for s, w in inf)
        lines.append(f'{{tex="{tex}",mode="{mode}",col={{{avg[0]:.4f},{avg[1]:.4f},{avg[2]:.4f}}},v={{{flat_v}}},n={{{flat_n}}},uv={{{flat_uv}}},i={{{flat_i}}},w={{{flat_w}}}}},')
        seam_v += len(sec["v"]); total_t += len(sec["i"]) // 3
    lines.append("},}")
    with open(os.path.join(out_dir, "model.lua"), "w", encoding="utf-8") as fh:
        fh.write("\n".join(lines))
    rig.data.pose_position = old_pp
    return {"name": name, "meshes": [o.name for o in meshes], "verts": total_v, "seam_verts": seam_v, "tris": total_t,
            "unknown_bones": unknown,
            "materials": {t: ("tex" if sd > DETAIL_STD else "color", round(sd, 3)) for t, (a, sd) in stats.items()}}

def base_color(mat):
    if mat and mat.use_nodes:
        bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if bsdf:
            c = bsdf.inputs["Base Color"].default_value
            return [float(c[0]), float(c[1]), float(c[2])]
    return [0.8, 0.8, 0.8]

def export_prop(name, obj_names, out_root, target_len_cm, decimate_ratio=1.0, by_slot=False):
    out_dir = os.path.join(out_root, name)
    os.makedirs(out_dir, exist_ok=True)
    dg = bpy.context.evaluated_depsgraph_get()
    objs = [bpy.data.objects[n] for n in obj_names]
    added = []
    if decimate_ratio < 1.0:
        for o in objs:
            md = o.modifiers.new("ExportDecimate", "DECIMATE"); md.ratio = decimate_ratio; added.append((o, md))
        dg.update()
    pts = []
    for o in objs:
        ev = o.evaluated_get(dg); me = ev.to_mesh()
        pts += [o.matrix_world @ v.co for v in me.vertices]
        ev.to_mesh_clear()
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    origin = Vector(((mn.x + mx.x) / 2, (mn.y + mx.y) / 2, mn.z))
    scale = target_len_cm / (max(mx.x - mn.x, mx.y - mn.y) * 100)
    secs, tex_cache, stats = {}, {}, {}
    for o in objs:
        ev = o.evaluated_get(dg); me = ev.to_mesh(); me.calc_loop_triangles()
        mw = o.matrix_world; nm = mw.to_3x3().inverted().transposed()
        uvl = me.uv_layers.active.data if me.uv_layers.active else None
        for tri in me.loop_triangles:
            mat = o.material_slots[tri.material_index].material if o.material_slots else None
            if by_slot:
                tex = mat.name if mat else "_none"
                if tex not in secs:
                    secs[tex] = {"v": [], "n": [], "uv": [], "i": [], "k": {}, "col": base_color(mat)}
            else:
                tex = material_texture(mat, out_dir, tex_cache)
            sec = secs.setdefault(tex, {"v": [], "n": [], "uv": [], "i": [], "k": {}})
            for li in tri.loops:
                vi = me.loops[li].vertex_index
                p = to_ue(mw @ me.vertices[vi].co, origin, scale)
                n = to_ue_dir((nm @ me.corner_normals[li].vector).normalized())
                uv = (uvl[li].uv.x, 1.0 - uvl[li].uv.y) if uvl else (0.0, 0.0)
                key = (o.name, vi, round(uv[0], 4), round(uv[1], 4), round(n[0], 2), round(n[1], 2), round(n[2], 2))
                idx = sec["k"].get(key)
                if idx is None:
                    idx = len(sec["v"]); sec["k"][key] = idx
                    sec["v"].append(p); sec["n"].append(n); sec["uv"].append(uv)
                sec["i"].append(idx)
        ev.to_mesh_clear()
    for o, md in added:
        o.modifiers.remove(md)
    def f(x):
        return ("%.3f" % x).rstrip("0").rstrip(".") if abs(x) > 1e-6 else "0"
    lines = ["-- generated by export_puppet.py (prop); do not edit", "return {", f'name="{name}",',
             'segments={{name="root",parent=nil,pivot={0,0,0},sections={']
    tv = tt = 0
    for tex, sec in secs.items():
        if by_slot:
            avg = sec["col"]; stats[tex] = (avg, 0.0)
            head = f'{{slot="{tex}",tex="",mode="color",'
        else:
            stats[tex] = texture_stats(os.path.join(out_dir, tex))
            avg, sd = stats[tex]
            mode = "tex" if sd > DETAIL_STD else "color"
            head = f'{{tex="{tex}",mode="{mode}",'
        lines.append(head + f'col={{{avg[0]:.4f},{avg[1]:.4f},{avg[2]:.4f}}},'
                     f'v={{{",".join(f"{f(p[0])},{f(p[1])},{f(p[2])}" for p in sec["v"])}}},'
                     f'n={{{",".join(f"{f(n[0])},{f(n[1])},{f(n[2])}" for n in sec["n"])}}},'
                     f'uv={{{",".join(f"{f(u[0])},{f(u[1])}" for u in sec["uv"])}}},'
                     f'i={{{",".join(str(i) for i in sec["i"])}}}}},')
        tv += len(sec["v"]); tt += len(sec["i"]) // 3
    lines.append("}}},seam={},}")
    with open(os.path.join(out_dir, "model.lua"), "w", encoding="utf-8") as fh:
        fh.write("\n".join(lines))
    size = [(mx - mn)[i] * 100 * scale for i in range(3)]
    return {"name": name, "verts": tv, "tris": tt, "size_cm": [round(s, 1) for s in size],
            "materials": {t: ("tex" if sd > DETAIL_STD else "color", round(sd, 3)) for t, (a, sd) in stats.items()}}

def export_all(out_root, scale=1.0):
    res = []
    res.append(export_character("teto", "rig.003", out_root, scale))
    res.append(export_character("miku", "rig.001", out_root, scale))
    return res
