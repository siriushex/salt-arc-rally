# Split docs/ui_v1/src/icons.svg into per-icon SVGs for Godot (white body,
# secondary tones baked; tinted with modulate at draw time). Khachapuri keeps colour.
import re, pathlib
src = pathlib.Path("docs/ui_v1/src/icons.svg").read_text()
out = pathlib.Path("assets/ui/icons"); out.mkdir(parents=True, exist_ok=True)
for m in re.finditer(r'<symbol id="i-([a-z0-9]+)" viewBox="([^"]+)">(.*?)</symbol>', src, re.S):
    name, vb, body = m.groups()
    if name == "khach":
        body = body.replace("currentColor", "#B97A34")
        body = re.sub(r'var\(--ic2,[^)]+\)', "#F3E3B8", body); body = re.sub(r'var\(--ic3,[^)]+\)', "#E0A93B", body)
    else:
        body = body.replace("currentColor", "#ffffff")
        body = re.sub(r'var\(--ic\d,(#[0-9a-fA-F]+)\)', r'\1', body)
    (out / f"{name}.svg").write_text(f'<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96" viewBox="{vb}">{body}</svg>')
    print(name)
