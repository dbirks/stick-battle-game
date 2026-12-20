import re, sys, time
from playwright.sync_api import sync_playwright
url, label, args = sys.argv[1], sys.argv[2], sys.argv[3:]
with sync_playwright() as p:
    b = p.chromium.launch(headless=True, args=args)
    ctx = b.new_context(viewport={"width": 390, "height": 844}, device_scale_factor=3, is_mobile=True, has_touch=True)
    pg = ctx.new_page(); fps = []; info = []
    pg.on("console", lambda m: (fps.append(float(re.search(r"FPS ([\d.]+)", m.text).group(1))) if m.text.startswith("FPS") else info.append(m.text)))
    pg.goto(url); time.sleep(25)
    r = pg.evaluate("""() => { const c=document.createElement('canvas').getContext('webgl2'); const d=c&&c.getExtension('WEBGL_debug_renderer_info'); return d?c.getParameter(d.UNMASKED_RENDERER_WEBGL):String(!!c) }""")
    print(label, "renderer:", r); print(label, "fps:", fps[-8:]); print([i for i in info if 'OpenGL' in i or 'rror' in i][:3])
    b.close()
