"""Original branding art for Stick Battle: a blue stick army charging a x2 gate.

Writes icon.svg (512 square, rounded), splash.svg (540x960 boot splash) and social.svg (1200x630
link preview). Render with `make branding` (rsvg-convert) into game/branding/*.png.
"""

import math
from pathlib import Path

OUT = Path(__file__).resolve().parent


def stick(x: float, y: float, s: float, color: str, phase: float = 0.0, outline: str = "#0b1530") -> str:
    """A running stick figure with a carbine; feet at (x, y), about 1.9*s tall."""
    sw = s * 0.16
    hy = y - 1.62 * s
    hip = (x, y - 0.82 * s)
    neck = (x + 0.10 * s, y - 1.38 * s)
    a = math.sin(phase) * 0.6
    leg1 = (x + math.sin(a) * 0.55 * s, y)
    leg2 = (x - math.sin(a) * 0.55 * s, y - 0.05 * s)
    arm1 = (neck[0] + 0.55 * s, neck[1] + 0.25 * s)
    arm2 = (neck[0] - 0.35 * s, neck[1] + 0.45 * s)
    d = (f"M{neck[0]:.1f},{neck[1]:.1f} L{hip[0]:.1f},{hip[1]:.1f} M{hip[0]:.1f},{hip[1]:.1f} L{leg1[0]:.1f},{leg1[1]:.1f} "
         f"M{hip[0]:.1f},{hip[1]:.1f} L{leg2[0]:.1f},{leg2[1]:.1f} M{neck[0]:.1f},{neck[1]:.1f} L{arm1[0]:.1f},{arm1[1]:.1f} "
         f"M{neck[0]:.1f},{neck[1]:.1f} L{arm2[0]:.1f},{arm2[1]:.1f}")
    body = "".join(f'<path d="{d}" stroke="{c}" stroke-width="{w:.1f}" stroke-linecap="round" stroke-linejoin="round" fill="none"/>'
                   for c, w in ((outline, sw * 1.7), (color, sw)))
    gun = (f'<line x1="{arm1[0] - 0.1 * s:.1f}" y1="{arm1[1]:.1f}" x2="{arm1[0] + 0.5 * s:.1f}" y2="{arm1[1] - 0.12 * s:.1f}" '
           f'stroke="{outline}" stroke-width="{sw * 0.9:.1f}" stroke-linecap="round"/>')
    head = f'<circle cx="{x + 0.12 * s:.1f}" cy="{hy:.1f}" r="{0.26 * s:.1f}" fill="{color}" stroke="{outline}" stroke-width="{sw * 0.35:.1f}"/>'
    return body + gun + head


def scene(w: float, h: float, title: bool, horizon_frac: float = 0.40) -> list[str]:
    horizon = h * horizon_frac
    ground = h - horizon
    out = [
        '<defs><linearGradient id="sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#5ab8ff"/><stop offset="1" stop-color="#cfeeff"/></linearGradient>',
        '<linearGradient id="field" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#8fd36a"/><stop offset="1" stop-color="#3f9a3a"/></linearGradient>',
        '<linearGradient id="road" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#b59a78"/><stop offset="1" stop-color="#7a5f45"/></linearGradient>',
        '<linearGradient id="gate" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#7fd0ff" stop-opacity="0.95"/><stop offset="1" stop-color="#2f7dff" stop-opacity="0.9"/></linearGradient>',
        '<radialGradient id="glow"><stop offset="0" stop-color="#fff6b0" stop-opacity="0.9"/><stop offset="1" stop-color="#fff6b0" stop-opacity="0"/></radialGradient></defs>',
        f'<rect width="{w}" height="{h}" fill="url(#sky)"/>',
        f'<ellipse cx="{w * 0.22}" cy="{h * 0.12}" rx="{w * 0.16}" ry="{h * 0.035}" fill="#fff" opacity="0.9"/>',
        f'<ellipse cx="{w * 0.78}" cy="{h * 0.2}" rx="{w * 0.2}" ry="{h * 0.03}" fill="#fff" opacity="0.8"/>',
        f'<path d="M0,{horizon} L{w * 0.25},{horizon - h * 0.06} L{w * 0.45},{horizon - h * 0.01} L{w * 0.7},{horizon - h * 0.08} L{w},{horizon - h * 0.02} L{w},{horizon} Z" fill="#9fb7c9"/>',
        f'<rect y="{horizon}" width="{w}" height="{ground}" fill="url(#field)"/>',
        f'<path d="M{w * 0.46},{horizon} L{w * 0.54},{horizon} L{w * 1.05},{h} L{-w * 0.05},{h} Z" fill="url(#road)"/>',
    ]
    unit = min(w, h)
    # Red enemies on the far side of the gate.
    gy = horizon + ground * 0.10
    for i in range(5):
        out.append(stick(w * 0.5 + (i - 2) * unit * 0.08, gy, unit * 0.028, "#ff3b3b", i, "#4a0b0b"))
    # The gate strip: a glowing blue x2 and a red /2.
    gh = unit * 0.17
    gw = unit * 0.30
    gx = w * 0.5 - gw * 0.55
    gy += unit * 0.01
    out.append(f'<circle cx="{gx}" cy="{gy + gh * 0.5}" r="{gw * 0.95}" fill="url(#glow)"/>')
    out.append(f'<rect x="{gx - gw / 2}" y="{gy}" width="{gw}" height="{gh}" rx="{gw * 0.08}" fill="url(#gate)" stroke="#e6f6ff" stroke-width="{unit * 0.01}"/>')
    rx = gx + gw / 2 + unit * 0.015
    out.append(f'<rect x="{rx}" y="{gy}" width="{gw * 0.8}" height="{gh}" rx="{gw * 0.08}" fill="#ff5a5a" fill-opacity="0.88" stroke="#ffe1e1" stroke-width="{unit * 0.01}"/>')
    fs = gh * 0.62
    out.append(f'<text x="{gx}" y="{gy + gh * 0.72}" font-family="DejaVu Sans" font-weight="bold" font-size="{fs:.0f}" text-anchor="middle" '
               f'fill="#fff" stroke="#0b1530" stroke-width="{fs * 0.06:.1f}" paint-order="stroke">×2</text>')
    out.append(f'<text x="{rx + gw * 0.4}" y="{gy + gh * 0.72}" font-family="DejaVu Sans" font-weight="bold" font-size="{fs * 0.8:.0f}" text-anchor="middle" '
               f'fill="#fff" stroke="#5a0b0b" stroke-width="{fs * 0.05:.1f}" paint-order="stroke">÷2</text>')
    # The blue army below the gate, nearer rows bigger; the nearest row runs off the bottom edge.
    gate_bottom = gy + gh
    rows = [(0.050, 5, 0.15), (0.068, 4, 0.20), (0.088, 3, 0.27)]
    y = gate_bottom
    for s, n, spread in rows:
        size = unit * s
        y += size * 2.05
        for i in range(n):
            out.append(stick(w * 0.5 + (i - (n - 1) / 2) * unit * spread, y, size, "#2f7dff", i * 1.3 + s * 40))
    if title:
        fs_t = unit * 0.13
        ty = h * 0.04 + fs_t
        for text, fill, dy in (("STICK", "#ffd166", 0.0), ("BATTLE", "#ffffff", fs_t * 1.08)):
            out.append(f'<text x="{w / 2}" y="{ty + dy:.0f}" font-family="DejaVu Sans" font-weight="bold" font-size="{fs_t:.0f}" text-anchor="middle" '
                       f'fill="{fill}" stroke="#0b1530" stroke-width="{fs_t * 0.14:.1f}" paint-order="stroke" letter-spacing="2">{text}</text>')
    return out


def wrap(w: int, h: int, body: list[str], radius: float = 0.0) -> str:
    head = f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">'
    if radius > 0:
        return head + f'<clipPath id="rr"><rect width="{w}" height="{h}" rx="{radius}"/></clipPath><g clip-path="url(#rr)">' + "".join(body) + "</g></svg>"
    return head + "".join(body) + "</svg>"


def main() -> None:
    (OUT / "icon.svg").write_text(wrap(512, 512, scene(512, 512, False, 0.36), 512 * 0.2))
    (OUT / "splash.svg").write_text(wrap(540, 960, scene(540, 960, True, 0.42)))
    (OUT / "social.svg").write_text(wrap(1200, 630, scene(1200, 630, True, 0.45)))


if __name__ == "__main__":
    main()
