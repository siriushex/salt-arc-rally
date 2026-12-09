# Render a UI concept HTML to PNG (dpr 2), inlining docs/ui_v1/src/icons.svg at <!--ICONS-->.
# python ui_render.py page.html out.png [width]
import sys, pathlib
from playwright.sync_api import sync_playwright
src = pathlib.Path(sys.argv[1]).resolve(); out = sys.argv[2]
w = int(sys.argv[3]) if len(sys.argv) > 3 else 1900
icons = (pathlib.Path(__file__).resolve().parent.parent / "docs/ui_v1/src/icons.svg").read_text()
html = src.read_text().replace("<!--ICONS-->", icons)
tmp = src.with_name("." + src.stem + ".r.html"); tmp.write_text(html)
with sync_playwright() as p:
    b = p.chromium.launch()
    pg = b.new_page(viewport={"width": w, "height": 1000}, device_scale_factor=2)
    pg.goto(tmp.as_uri()); pg.wait_for_timeout(400)
    pg.screenshot(path=out, full_page=True); b.close()
tmp.unlink(); print(out)
