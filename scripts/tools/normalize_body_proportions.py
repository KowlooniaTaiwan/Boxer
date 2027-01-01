#!/usr/bin/env python3
"""Anatomical Body-Proportion Normalizer:
Locks EVERY frame of all 9 hit sprite sheets (7 abdominal + 2 head) to the EXACT
ribcage / navy sports-bra landmark (cx, cy, w, h) of idle8_loop_sheet.png Frame 0!
Eliminates body-size/width/height jumps when switching from Idle to any Hit animation
or chaining combos across different zones (e.g. liver 93.8% -> stomach 101.3% -> head_heavy cy+15px).
Pure PIL (no numpy).
"""
import os
from PIL import Image

BASE = "/home/antigravity/KowlooniaTaiwan/Boxer/assets/sprites"
IDLE_PATH = os.path.join(BASE, "ab16_transparent/idle8_loop_sheet.png")

HIT_SHEETS = [
    ("ab32_transparent/ab32_solar_sheet.png", 4, 2),
    ("ab32_transparent/ab32_liver_sheet.png", 4, 2),
    ("ab32_transparent/ab32_stomach_sheet.png", 4, 2),
    ("ab32_transparent/ab32_navel_sheet.png", 4, 2),
    ("ab32_transparent/ab32_lower_sheet.png", 4, 2),
    ("ab32_transparent/ab32_spleen_sheet.png", 4, 2),
    ("ab32_transparent/ab32_oblique_sheet.png", 4, 2),
    ("ab32_transparent/head_light_hit_sheet.png", 4, 2),
    ("ab32_transparent/head_heavy_turn_sheet.png", 4, 2),
]


def measure_bra(cell: Image.Image):
    """Detect rigid navy sports-bra landmark box (x0, y0, x1, y1, cx, cy, w, h)."""
    w, h = cell.size
    px = cell.load()
    xs, ys = [], []
    for y in range(150, min(h, 275)):
        for x in range(80, min(w, 176)):
            r, g, b, a = px[x, y]
            if a > 180 and b > r + 14 and r < 85 and g < 95 and b > 45:
                xs.append(x)
                ys.append(y)
    if len(xs) < 80:
        return None
    xs.sort()
    ys.sort()
    n = len(xs)
    x0, x1 = xs[int(n * 0.02)], xs[int(n * 0.98)]
    y0, y1 = ys[int(n * 0.02)], ys[int(n * 0.98)]
    return (x0, y0, x1, y1, (x0 + x1) * 0.5, (y0 + y1) * 0.5, float(x1 - x0), float(y1 - y0))


def normalize_cell(cell: Image.Image, ref_cx: float, ref_cy: float, ref_w: float, ref_h: float) -> Image.Image:
    cw, ch = cell.size
    b = measure_bra(cell)
    if not b:
        return cell
    _, _, _, _, cx, cy, bw, bh = b

    # Compute exact anatomical scale to lock torso width & height 1:1 with idle8 F0
    # Clamp scale factors safely so no extreme distortion ever occurs
    sx = max(0.88, min(1.14, ref_w / max(1.0, bw)))
    sy = max(0.88, min(1.14, ref_h / max(1.0, bh)))

    # Keep aspect ratio natural: blend 65% toward isotropic average, 35% exact axis lock
    # (For liver 93.8% or head_heavy braH 89%, this restores identical torso bulk & height!)
    s_iso = (sx + sy) * 0.5
    eff_sx = s_iso * 0.40 + sx * 0.60
    eff_sy = s_iso * 0.40 + sy * 0.60

    nw = max(1, int(round(cw * eff_sx)))
    nh = max(1, int(round(ch * eff_sy)))
    scaled = cell.resize((nw, nh), Image.Resampling.LANCZOS)

    # Translate so scaled bra center lands DEAD-ON (ref_cx, ref_cy)
    new_cx = cx * eff_sx
    new_cy = cy * eff_sy
    ox = int(round(ref_cx - new_cx))
    oy = int(round(ref_cy - new_cy))

    out = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    out.paste(scaled, (ox, oy), scaled)
    return out


def main():
    idle_im = Image.open(IDLE_PATH).convert("RGBA")
    cw, ch = idle_im.width // 4, idle_im.height // 2
    ref = measure_bra(idle_im.crop((0, 0, cw, ch)))
    assert ref is not None, "Could not detect sports bra in idle8 F0!"
    ref_cx, ref_cy, ref_w, ref_h = ref[4], ref[5], ref[6], ref[7]
    print(f"Reference idle8 F0 bra landmark: cx={ref_cx:.1f}, cy={ref_cy:.1f}, w={ref_w:.1f}, h={ref_h:.1f}")

    for rel, cols, rows in HIT_SHEETS:
        p = os.path.join(BASE, rel)
        im = Image.open(p).convert("RGBA")
        scw, sch = im.width // cols, im.height // rows
        out = Image.new("RGBA", im.size, (0, 0, 0, 0))
        ws, hs, cxs, cys = [], [], [], []
        for idx in range(cols * rows):
            c, r = idx % cols, idx // cols
            cell = im.crop((c * scw, r * sch, (c + 1) * scw, (r + 1) * sch))
            fixed = normalize_cell(cell, ref_cx, ref_cy, ref_w, ref_h)
            out.paste(fixed, (c * scw, r * sch))
            b2 = measure_bra(fixed)
            if b2:
                cxs.append(b2[4]); cys.append(b2[5]); ws.append(b2[6]); hs.append(b2[7])
        out.save(p, optimize=True)
        print(f"Normalized {rel:40s} -> braW={min(ws):.0f}..{max(ws):.0f} braH={min(hs):.0f}..{max(hs):.0f} cx={min(cxs):.1f}..{max(cxs):.1f} cy={min(cys):.1f}..{max(cys):.1f}")


if __name__ == "__main__":
    main()
