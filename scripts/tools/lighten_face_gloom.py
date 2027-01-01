#!/usr/bin/env python3
"""
Surgically lightens overly dark facial gloom / black stress lines ("臉有黑線")
across the 15 abdominal expression sprite sheets while 100% preserving:
- Crimson/pink hair strands & hair shadows
- Crisp dark eye outlines, eyelashes, eyebrows, and pupils
- Pinpoint irises inside white sclera & half-lidded iris cores
- Bright sclera, tears, warm anime skin, and 1:1 sprite alignment
"""

import glob
import os
from PIL import Image, ImageDraw

BASE_DIR = "/home/antigravity/KowlooniaTaiwan/Boxer/assets/sprites/ab32_transparent"


def smoothstep(e0: float, e1: float, x: float) -> float:
    if e1 == e0:
        return 1.0 if x >= e1 else 0.0
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3.0 - 2.0 * t)


def lighten_face_gloom_cell(cell: Image.Image, strength: float = 0.72) -> Image.Image:
    w, h = cell.size  # 256x352
    px = cell.load()
    # Soft warm-ivory anime skin blend target (keeps translucent cool/lavender gloom feel!)
    skin_r, skin_g, skin_b = 248.0, 226.0, 215.0

    # Dynamically locate sclera & eye row per frame (handles crouch/lean shifts across F1..F7)
    sclera = [[False] * w for _ in range(h)]
    eye_ys = []
    for y in range(104, 186):
        for x in range(82, 174):
            r, g, b, a = px[x, y]
            if a > 200 and r > 214 and g > 214 and b > 216 and abs(r - b) < 22:
                sclera[y][x] = True
                eye_ys.append(y)

    if len(eye_ys) >= 12:
        eye_ys.sort()
        eye_y = eye_ys[len(eye_ys) // 2]
    else:
        lash_ys = []
        for y in range(114, 170):
            for x in range(92, 164):
                r, g, b, a = px[x, y]
                if a > 200 and (0.299 * r + 0.587 * g + 0.114 * b) < 62 and (r - g) < 35:
                    lash_ys.append(y)
        eye_y = lash_ys[len(lash_ys) // 2] if lash_ys else 138

    y_top = max(104, eye_y - 24)
    y_bot = min(182, eye_y + 22)

    def is_inside_sclera(x: int, y: int) -> bool:
        hits = 0
        for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            for d in range(1, 7):
                nx, ny = x + dx * d, y + dy * d
                if 0 <= nx < w and 0 <= ny < h and sclera[ny][nx]:
                    hits += 1
                    break
        return hits >= 3

    out = cell.copy()
    opx = out.load()

    for y in range(y_top, y_bot + 1):
        vy = smoothstep(y_top, y_top + 5, y) * smoothstep(y_bot, y_bot - 6, y)
        if vy <= 0.001:
            continue
        for x in range(86, 170):
            vx = smoothstep(86, 92, x) * smoothstep(170, 164, x)
            if vx <= 0.001:
                continue

            r, g, b, a = px[x, y]
            if a < 180:
                continue

            lum = 0.299 * r + 0.587 * g + 0.114 * b
            if lum < 68 or lum >= 224:
                continue

            # Protect pinpoint irises surrounded by white sclera
            if is_inside_sclera(x, y):
                continue

            # Protect half-lidded eye iris cores directly under dark upper eyelash
            if lum < 102 and (eye_y - 4) <= y <= (eye_y + 3):
                near_lash = False
                for dy in range(1, 5):
                    ny = y - dy
                    if ny >= 0:
                        rr, gg, bb, aa = px[x, ny]
                        if aa > 200 and (0.299 * rr + 0.587 * gg + 0.114 * bb) < 58 and (rr - gg) < 35:
                            near_lash = True
                            break
                if near_lash:
                    continue

            rg = r - g
            rb = r - b

            # Smooth continuous crimson hair guard (zero speckles on mauve gloom!)
            hair_w = smoothstep(42.0, 58.0, rg) * smoothstep(26.0, 42.0, rb)
            non_hair = 1.0 - hair_w
            if non_hair <= 0.01:
                continue

            # Exclude clean warm sunlit skin & blush pixels smoothly
            warm_clean = smoothstep(34.0, 48.0, rb) * smoothstep(168.0, 196.0, lum)
            not_warm_clean = 1.0 - warm_clean

            # Detect heavy cool-gray / slate-blue / mauve-brown gloom & vertical stress lines
            dark_w = smoothstep(224.0, 118.0, lum)
            cool_w = smoothstep(42.0, 12.0, rb)
            mauve_w = 0.92 * smoothstep(44.0, 20.0, rg)
            gloom_w = max(cool_w, mauve_w) * (0.38 + 0.62 * dark_w)

            # Smooth ink guard so crisp dark lashes/brows stay razor sharp
            ink_guard = smoothstep(68.0, 92.0, lum)

            w_eff = min(0.84, strength * gloom_w * ink_guard * non_hair * not_warm_clean * vx * vy)
            if w_eff <= 0.01:
                continue

            nr = int(round(r + (skin_r - r) * w_eff))
            ng = int(round(g + (skin_g - g) * w_eff))
            nb = int(round(b + (skin_b - b) * w_eff))
            opx[x, y] = (max(0, min(255, nr)), max(0, min(255, ng)), max(0, min(255, nb)), a)

    return out


def main():
    targets = sorted(
        glob.glob(f"{BASE_DIR}/ab32_*_sheet.png")
        + glob.glob(f"{BASE_DIR}/ab_flank_*_sheet.png")
        + glob.glob(f"{BASE_DIR}/ab_heavy_gag_*_sheet.png")
        + glob.glob(f"{BASE_DIR}/ab_unguarded_*_sheet.png")
    )

    audit_rows = []
    for path in targets:
        name = os.path.basename(path).replace("_sheet.png", "")
        strength = 0.76 if name.startswith("ab32_") else 0.68
        im = Image.open(path).convert("RGBA")
        w, h = im.size
        if (w, h) != (1024, 704):
            print(f"[SKIP] {name}: unexpected size {w}x{h}")
            continue
        fw, fh = 256, 352
        out = im.copy()
        # Keep F0 (neutral) untouched; lighten gloom on F1..F7
        sample_cells = []
        for idx in range(1, 8):
            cx = (idx % 4) * fw
            cy = (idx // 4) * fh
            cell = im.crop((cx, cy, cx + fw, cy + fh))
            lit = lighten_face_gloom_cell(cell, strength=strength)
            out.paste(lit, (cx, cy))
            if idx in (2, 3, 4):
                sample_cells.append(lit.crop((78, 96, 178, 184)))
        out.save(path)
        audit_rows.append((name, sample_cells))
        print(f"[OK] {name} (strength={strength:.2f}, frames F1..F7)")

    # Generate full 15-sheet visual audit grid (F2, F3, F4 for every sheet)
    cols = 3
    rows = len(audit_rows)
    gw, gh = 104, 92
    grid = Image.new("RGBA", (170 + cols * gw, rows * gh), (22, 26, 34, 255))
    draw = ImageDraw.Draw(grid)
    for r, (name, cells) in enumerate(audit_rows):
        draw.text((8, r * gh + 36), name, fill=(220, 238, 255, 255))
        for c, cell in enumerate(cells):
            grid.paste(cell, (170 + c * gw + 2, r * gh + 2), cell)
    grid.save("/tmp/all_15_gloom_after.png")
    print("Saved /tmp/all_15_gloom_after.png")


if __name__ == "__main__":
    main()
