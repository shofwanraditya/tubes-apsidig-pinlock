#!/usr/bin/env python3
"""Ringkas hasil satu run LibreLane: metrik utama, jalur kritis, dan net pelanggar slew.
Pakai: python3 ringkas_run.py runs/RUN_xxx   (tanpa argumen = run terbaru)"""
import glob, json, os, re, sys

run = sys.argv[1] if len(sys.argv) > 1 else sorted(glob.glob("runs/RUN_*"))[-1]
print("RUN:", run)
d = json.load(open(os.path.join(run, "final", "metrics.json")))
keys = ["timing__setup__ws", "timing__setup__tns", "timing__hold__ws",
        "design__max_slew_violation__count", "design__max_cap_violation__count",
        "design__max_fanout_violation__count", "design__instance__count__stdcell",
        "design__instance__count__class:sequential_cell", "design__die__bbox",
        "design__core__area", "design__instance__utilization", "power__total",
        "route__wirelength", "magic__drc_error__count", "design__lvs_error__count"]
for k in keys:
    print(f"  {k} = {d.get(k)}")
for k, v in d.items():
    if k.startswith("timing__setup__ws__corner:nom") or k.startswith("design__max_slew_violation__count__corner:nom"):
        print(f"  {k} = {v}")

sta = sorted(glob.glob(os.path.join(run, "*-openroad-stapostpnr")))
if not sta:
    sys.exit("folder stapostpnr tidak ditemukan")
corner = os.path.join(sta[-1], "max_ss_100C_1v60")
print("\n== Jalur kritis setup (max_ss_100C_1v60) ==")
for name in ("max.rpt", "max_timing.rpt"):
    p = os.path.join(corner, name)
    if os.path.exists(p):
        lines = open(p).read().splitlines()
        i = next((n for n, l in enumerate(lines) if "Startpoint" in l), 0)
        for l in lines[i:i + 70]:
            if l.strip():
                print(l)
        break
else:
    print("isi folder:", os.listdir(corner))

print("\n== Pelanggar max slew terbesar (max_ss_100C_1v60) ==")
for p in glob.glob(os.path.join(corner, "*.rpt")):
    txt = open(p).read()
    m = re.search(r"max slew.*?(?=\n\s*\n\s*\n|\Z)", txt, re.S | re.I)
    if m and "Pin" in m.group(0):
        print(f"[{os.path.basename(p)}]")
        print("\n".join(m.group(0).splitlines()[:25]))
        break
