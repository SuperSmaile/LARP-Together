# 인형 전부 내보내기
import sys
ns = {}
exec(open(r"./tools/export_puppet.py", encoding="utf-8").read(), ns)
for r in ns["export_all"](r"./build/puppets"):
    print("EXPORT", r["name"], "rigid", r["verts"], "seam", r["seam_verts"], "unknown", r["unknown_bones"])
