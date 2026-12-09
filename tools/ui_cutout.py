# Cut grey-background renders into transparent PNGs (flood fill from edges).
# python ui_cutout.py out_dir file[:crop x0,y0,x1,y1] ...
import sys
from PIL import Image, ImageDraw, ImageFilter
out = sys.argv[1]
for arg in sys.argv[2:]:
    path, _, box = arg.partition(":")
    im = Image.open(path).convert("RGB")
    w, h = im.size
    key = (255, 0, 255)
    m = im.copy()
    for p in [(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1), (w // 2, 0)]:
        if m.getpixel(p) != key:
            ImageDraw.floodfill(m, p, key, thresh=28)
    a = Image.new("L", (w, h), 255)
    px, pa = m.load(), a.load()
    for y in range(h):
        for x in range(w):
            if px[x, y] == key: pa[x, y] = 0
    a = a.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(.7))
    rgba = im.copy(); rgba.putalpha(a)
    if box: rgba = rgba.crop(tuple(int(v) for v in box.split(",")))
    rgba = rgba.crop(rgba.getbbox())
    name = path.rsplit("/", 1)[1].rsplit(".", 1)[0] + ("_head" if box else "")
    rgba.save(f"{out}/{name}.png"); print(name, rgba.size)
