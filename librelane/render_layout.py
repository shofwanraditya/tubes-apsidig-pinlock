# Render layout GDS menjadi gambar PNG tanpa membuka jendela KLayout.
# Pemakaian (dari folder librelane, di dalam nix-shell LibreLane):
#   klayout -z -nc -rx -rd gds=<file.gds> -rd lyp=<sky130A.lyp> -rd out=<file.png> -r render_layout.py
import pya

lv = pya.LayoutView()
lv.set_config("background-color", "#000000")
lv.set_config("grid-visible", "false")
lv.load_layout(gds, True)
lv.load_layer_props(lyp)
lv.max_hier()
lv.zoom_fit()
lv.save_image(out, 2400, 2400)
print("Gambar disimpan:", out)
