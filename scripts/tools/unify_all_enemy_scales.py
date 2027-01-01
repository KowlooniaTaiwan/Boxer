#!/usr/bin/env python3
"""
Unify Sakura's anatomical scale (face, fists, shoulders, chest/bra, abdomen) 1:1 across
ALL 23 active combat/guard/attack/hit/knockdown/getup sprite sheets using idle8_loop F0
as the single canonical reference.
"""
from collections import deque
import os
import statistics
from PIL import Image, ImageDraw, ImageFilter

W, H = 256, 352


def find_upper_bra_cc(im):
    """
    Find the UPPERMOST large dark-navy connected component (the sports bra),
    cleanly excluding small blue eye pupils and the lower navy shorts!
    Returns dict {x0, y0, x1, y1, w, h, cx, cy, area} or None.
    """
    w, h = im.size
    px = im.load()
    vis = bytearray(w * h)
    comps = []

    # Strictly dark navy fabric (excludes bright cyan-blue eyes: eyes have g>85, b>125)
    def is_navy(r, g, b, a):
        return a > 128 and b > r + 14 and b > g + 4 and r < 82 and g < 92

    for y in range(int(h * 0.25), int(h * 0.88)):
        for x in range(int(w * 0.12), int(w * 0.88)):
            idx = y * w + x
            if vis[idx]:
                continue
            if is_navy(*px[x, y]):
                q = deque([(x, y)])
                vis[idx] = 1
                min_x = max_x = x
                min_y = max_y = y
                area = 0
                sum_x = sum_y = 0
                while q:
                    cx, cy = q.popleft()
                    area += 1
                    sum_x += cx
                    sum_y += cy
                    if cx < min_x: min_x = cx
                    if cx > max_x: max_x = cx
                    if cy < min_y: min_y = cy
                    if cy > max_y: max_y = cy
                    for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                        nx, ny = cx + dx, cy + dy
                        if 0 <= nx < w and 0 <= ny < h and not vis[ny * w + nx]:
                            if is_navy(*px[nx, ny]):
                                vis[ny * w + nx] = 1
                                q.append((nx, ny))
                # Ignore tiny speckles/eye dark shadows (< 160px at 256x352)
                if area >= 160:
                    comps.append({
                        "x0": min_x, "y0": min_y, "x1": max_x, "y1": max_y,
                        "w": max_x - min_x, "h": max_y - min_y,
                        "cx": (min_x + max_x) * 0.5, "cy": (min_y + max_y) * 0.5,
                        "mcx": sum_x / area, "mcy": sum_y / area,
                        "area": area,
                    })

    if not comps:
        return None
    # Sports bra is ALWAYS the uppermost large navy component (above abdomen & shorts!)
    # Filter to components with cy < 0.78 * h and pick the uppermost substantial one (area >= 320, or largest among upper)
    upper = [c for c in comps if c["mcy"] < h * 0.76]
    if not upper:
        upper = comps
    # Sort by vertical center (topmost first), preferring substantial bra clusters (>= 400px)
    big_upper = [c for c in upper if c["area"] >= 400]
    pool = big_upper if big_upper else upper
    pool.sort(key=lambda c: c["mcy"])
    best = pool[0]

    # Merge any sibling strap/cup cluster that belongs to the SAME bra (within 18px vertically & horizontally)
    x0, y0, x1, y1, area = best["x0"], best["y0"], best["x1"], best["y1"], best["area"]
    for c in comps:
        if c is best:
            continue
        if c["y1"] <= y1 + 12 and c["y0"] >= y0 - 24 and c["x0"] >= x0 - 28 and c["x1"] <= x1 + 28:
            # Make sure it's NOT the shorts (shorts start > 24px below bra bottom)
            if c["mcy"] < y1 + 10:
                x0 = min(x0, c["x0"]); y0 = min(y0, c["y0"])
                x1 = max(x1, c["x1"]); y1 = max(y1, c["y1"])
                area += c["area"]

    return {
        "x0": x0, "y0": y0, "x1": x1, "y1": y1,
        "w": x1 - x0, "h": y1 - y0,
        "cx": (x0 + x1) * 0.5, "cy": (y0 + y1) * 0.5,
        "area": area,
    }


def scale_and_place(frame, scale, dx, dy, sharpen=False):
    nw = max(1, int(round(frame.size[0] * scale)))
    nh = max(1, int(round(frame.size[1] * scale)))
    resized = frame.resize((nw, nh), Image.Resampling.LANCZOS)
    if sharpen and scale > 1.08:
        # Gentle RGB-only unsharp mask to preserve crisp anime lineart after upscaling
        r, g, b, a = resized.split()
        rgb = Image.merge("RGB", (r, g, b)).filter(ImageFilter.UnsharpMask(radius=0.8, percent=48, threshold=3))
        rr, gg, bb = rgb.split()
        resized = Image.merge("RGBA", (rr, gg, bb, a))
    out = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    out.paste(resized, (int(round(dx)), int(round(dy))), resized)
    return out


def main():
    idle_sheet = Image.open("assets/sprites/ab16_transparent/idle8_loop_sheet.png").convert("RGBA")
    idle_f0 = idle_sheet.crop((0, 0, W, H))
    ref = find_upper_bra_cc(idle_f0)
    print(f"CANONICAL REF (idle8_loop F0): bra=({ref['x0']},{ref['y0']})..({ref['x1']},{ref['y1']}) "
          f"w={ref['w']} h={ref['h']} cx={ref['cx']:.1f} cy={ref['cy']:.1f} area={ref['area']}")
    REF_W, REF_H = float(ref["w"]), float(ref["h"])
    REF_CX, REF_CY = float(ref["cx"]), float(ref["cy"])
    REF_Y0 = float(ref["y0"])
    REF_RATIO = REF_H / REF_W  # ~0.78

    # 1) Upright combat sheets: sheet-median uniform scale + per-frame bra-anchored placement
    #    (preserves clean posture/recoil motion while locking 100% unified body scale!)
    upright_sheets = [
        ("guard4_block",      "assets/sprites/ab16_transparent/guard4_block_sheet.png",     4, 1, True),
        ("head_light_hit",    "assets/sprites/ab32_transparent/head_light_hit_sheet.png",   4, 2, False),
        ("head_heavy_turn",   "assets/sprites/ab32_transparent/head_heavy_turn_sheet.png",  4, 2, False),
        ("head_jaw_uppercut", "assets/sprites/ab32_transparent/head_jaw_uppercut_sheet.png",4, 2, False),
        ("head16_hit",        "assets/sprites/ab32_transparent/head16_hit_sheet.png",       4, 2, False),
        ("ab32_solar",        "assets/sprites/ab32_transparent/ab32_solar_sheet.png",       4, 2, False),
        ("ab32_liver",        "assets/sprites/ab32_transparent/ab32_liver_sheet.png",       4, 2, True),
        ("ab32_stomach",      "assets/sprites/ab32_transparent/ab32_stomach_sheet.png",     4, 2, False),
        ("ab32_navel",        "assets/sprites/ab32_transparent/ab32_navel_sheet.png",       4, 2, True),
        ("ab32_lower",        "assets/sprites/ab32_transparent/ab32_lower_sheet.png",       4, 2, False),
        ("ab32_spleen",       "assets/sprites/ab32_transparent/ab32_spleen_sheet.png",      4, 2, False),
        ("ab32_oblique",        "assets/sprites/ab32_transparent/ab32_oblique_sheet.png",         4, 2, False),
        ("ab_unguarded_center", "assets/sprites/ab32_transparent/ab_unguarded_center_sheet.png",  4, 2, False),
        ("ab_unguarded_liver",  "assets/sprites/ab32_transparent/ab_unguarded_liver_sheet.png",   4, 2, False),
        ("ab_unguarded_stomach","assets/sprites/ab32_transparent/ab_unguarded_stomach_sheet.png", 4, 2, False),
        ("ab_heavy_gag_center", "assets/sprites/ab32_transparent/ab_heavy_gag_center_sheet.png",  4, 2, True),
        ("ab_heavy_gag_liver",  "assets/sprites/ab32_transparent/ab_heavy_gag_liver_sheet.png",   4, 2, True),
        ("ab_heavy_gag_stomach","assets/sprites/ab32_transparent/ab_heavy_gag_stomach_sheet.png", 4, 2, False),
        ("ab_flank_liver",      "assets/sprites/ab32_transparent/ab_flank_liver_sheet.png",       4, 2, True),
        ("ab_flank_spleen",     "assets/sprites/ab32_transparent/ab_flank_spleen_sheet.png",      4, 2, False),
        ("atk_side_head",     "assets/sprites/ab16_transparent/atk_side_head_sheet.png",    4, 1, True),
        ("atk_center_head",   "assets/sprites/ab16_transparent/atk_center_head_sheet.png",  4, 1, True),
        ("atk_side_body",     "assets/sprites/ab16_transparent/atk_side_body_sheet.png",    4, 1, True),
        ("atk_center_body",   "assets/sprites/ab16_transparent/atk_center_body_sheet.png",  4, 1, True),
        ("counter4_strike",   "assets/sprites/ab16_transparent/counter4_strike_sheet.png",  4, 1, True),
    ]

    for name, path, cols, rows, may_occlude_bra in upright_sheets:
        im = Image.open(path).convert("RGBA")
        fw, fh = im.size[0] // cols, im.size[1] // rows
        cells = []
        bras = []
        scales = []
        for i in range(cols * rows):
            c, r = i % cols, i // cols
            fr = im.crop((c * fw, r * fh, (c + 1) * fw, (r + 1) * fh))
            if fr.size != (W, H):
                fr = fr.resize((W, H), Image.Resampling.LANCZOS)
            b = find_upper_bra_cc(fr)
            cells.append(fr)
            bras.append(b)
            if b and b["w"] >= 35 and b["h"] >= 28:
                sw = REF_W / b["w"]
                sh = REF_H / b["h"]
                aspect = b["h"] / max(1.0, b["w"])
                if may_occlude_bra and aspect < REF_RATIO * 0.80:
                    # Glove partially covers lower bra (e.g. guard4_block): trust bra width!
                    scales.append(sw)
                elif may_occlude_bra and aspect > REF_RATIO * 1.22:
                    # Glove partially covers side of bra (e.g. atk_side_body / liver / counter): trust bra height!
                    scales.append(sh)
                else:
                    scales.append((sw + sh) * 0.5)

        if not scales:
            print(f"[SKIP] {name}: no bra detected")
            continue

        # Robust sheet-level canonical scale (prevents intra-clip zoom pumping!)
        s_sheet = max(0.86, min(1.42, statistics.median(scales)))
        valid_bras = [b for b in bras if b and b["w"] >= 35 and b["h"] >= 28]
        med_w = statistics.median([b["w"] for b in valid_bras]) if valid_bras else REF_W
        med_h = statistics.median([b["h"] for b in valid_bras]) if valid_bras else REF_H
        unocc_dxs = [REF_CX - b["cx"] * s_sheet for b in valid_bras if b["w"] >= med_w * 0.88]
        unocc_dys = [REF_CY - b["cy"] * s_sheet for b in valid_bras if b["h"] >= med_h * 0.88]
        fallback_dx = statistics.median(unocc_dxs) if unocc_dxs else 0.0
        fallback_dy = statistics.median(unocc_dys) if unocc_dys else 0.0

        out_sheet = Image.new("RGBA", (cols * W, rows * H), (0, 0, 0, 0))
        dx_list, dy_list = [], []
        max_abs_shift = 0.0
        for i, (fr, b) in enumerate(zip(cells, bras)):
            if b:
                aspect = b["h"] / max(1.0, b["w"])
                s_i = s_sheet
                if not may_occlude_bra and b["w"] >= 45 and b["h"] >= 45:
                    s_raw = (REF_W / b["w"] + REF_H / b["h"]) * 0.5
                    s_i = max(s_sheet * 0.96, min(s_sheet * 1.04, s_raw))
                if may_occlude_bra and b["w"] < med_w * 0.88 and unocc_dxs:
                    dx = fallback_dx
                else:
                    dx = REF_CX - b["cx"] * s_i
                # If lower bra is occluded by guarding/drooping gloves, anchor by bra TOP or unoccluded median dy!
                if may_occlude_bra and b["h"] < med_h * 0.88 and unocc_dys:
                    dy = fallback_dy
                elif may_occlude_bra and aspect < REF_RATIO * 0.80:
                    dy = REF_Y0 - b["y0"] * s_i
                else:
                    dy = REF_CY - b["cy"] * s_i
                dx_list.append(dx); dy_list.append(dy)
                max_abs_shift = max(max_abs_shift, abs(dx), abs(dy))
                placed = scale_and_place(fr, s_i, dx, dy, sharpen=True)
            else:
                placed = fr
            c, r = i % cols, i // cols
            out_sheet.paste(placed, (c * W, r * H))
        if abs(s_sheet - 1.0) < 0.012 and max_abs_shift < 1.5 and im.size == (cols * W, rows * H):
            print(f"[LOCKED ] {name:18s} | scale={s_sheet:.3f} | avg_off=({statistics.mean(dx_list):+5.1f},{statistics.mean(dy_list):+5.1f}) (already 1:1)")
        else:
            out_sheet.save(path)
            print(f"[UPRIGHT] {name:18s} | scale={s_sheet:.3f} | avg_off=({statistics.mean(dx_list):+5.1f},{statistics.mean(dy_list):+5.1f})")

    # 2) Knockdowns & Ground Getup: anchor-frame uniform scale across ENTIRE sequence!
    #    Guarantees F0 of every KD and F7 of Getup match Idle F0 100.0% in size and fall/rise naturally!
    kd_sheets = [
        ("kd_ab_solar",   "assets/sprites/ab32_transparent/kd_ab_solar_sheet.png",   4, 2, [0, 1]),
        ("kd_ab_flank",   "assets/sprites/ab32_transparent/kd_ab_flank_sheet.png",   4, 2, [0, 1]),
        ("kd16_clutch",   "assets/sprites/ab32_transparent/kd16_clutch_sheet.png",   4, 4, [0, 1, 2]),
        ("kd_head_dazed", "assets/sprites/ab32_transparent/kd_head_dazed_sheet.png", 4, 2, [0, 1]),
        ("kd_head_side",  "assets/sprites/ab32_transparent/kd_head_side_sheet.png",  4, 2, [0]),
        ("kd_head_back",  "assets/sprites/ab32_transparent/kd_head_back_sheet.png",  4, 2, [0]),
        ("getup_ground",  "assets/sprites/ab32_transparent/getup_ground_sheet.png",  4, 2, [7, 6]),
    ]

    for name, path, cols, rows, anchor_idxs in kd_sheets:
        im = Image.open(path).convert("RGBA")
        fw, fh = im.size[0] // cols, im.size[1] // rows
        cells = []
        for i in range(cols * rows):
            c, r = i % cols, i // cols
            fr = im.crop((c * fw, r * fh, (c + 1) * fw, (r + 1) * fh))
            if fr.size != (W, H):
                fr = fr.resize((W, H), Image.Resampling.LANCZOS)
            cells.append(fr)

        anchor_scales, anchor_dxs, anchor_dys = [], [], []
        for ai in anchor_idxs:
            b = find_upper_bra_cc(cells[ai])
            if b and b["w"] >= 28 and b["h"] >= 18:
                sw = REF_W / b["w"]
                sh = REF_H / b["h"]
                aspect = b["h"] / max(1.0, b["w"])
                s_a = sw if aspect < REF_RATIO * 0.78 else (sh if aspect > REF_RATIO * 1.25 else (sw + sh) * 0.5)
                anchor_scales.append(s_a)
                anchor_dxs.append(REF_CX - b["cx"] * s_a)
                anchor_dys.append(REF_CY - b["cy"] * s_a)

        if not anchor_scales:
            print(f"[SKIP KD] {name}: no anchor bra detected")
            continue

        # Use anchor frame 0 (or 7 for getup) exact placement + median anchor scale
        s_kd = max(0.95, min(2.65, statistics.median(anchor_scales)))
        b0 = find_upper_bra_cc(cells[anchor_idxs[0]])
        dx0 = REF_CX - b0["cx"] * s_kd
        dy0 = REF_CY - b0["cy"] * s_kd

        if abs(s_kd - 1.0) < 0.012 and abs(dx0) < 1.5 and abs(dy0) < 1.5 and im.size == (cols * W, rows * H):
            print(f"[LOCKED ] {name:18s} | scale={s_kd:.3f} | anchor_off=({dx0:+5.1f},{dy0:+5.1f}) (already 1:1)")
            continue
        out_sheet = Image.new("RGBA", (cols * W, rows * H), (0, 0, 0, 0))
        for i, fr in enumerate(cells):
            # Apply the EXACT SAME uniform human scale & anchor to all frames so she falls/rises without shrinking!
            placed = scale_and_place(fr, s_kd, dx0, dy0, sharpen=True)
            c, r = i % cols, i // cols
            out_sheet.paste(placed, (c * W, r * H))
        out_sheet.save(path)
        print(f"[KD/UP  ] {name:18s} | scale={s_kd:.3f} | anchor_off=({dx0:+5.1f},{dy0:+5.1f})")

    # 3) Render AFTER 12-panel comparison grid with identical anatomical guide lines!
    samples = [
        ("Idle F0 (REF)",  "assets/sprites/ab16_transparent/idle8_loop_sheet.png",       4, 2, 0),
        ("Guard F1",       "assets/sprites/ab16_transparent/guard4_block_sheet.png",     4, 1, 1),
        ("HeadLight F2",   "assets/sprites/ab32_transparent/head_light_hit_sheet.png",   4, 2, 2),
        ("HeadHeavy F3",   "assets/sprites/ab32_transparent/head_heavy_turn_sheet.png",  4, 2, 3),
        ("Solar F4",       "assets/sprites/ab32_transparent/ab32_solar_sheet.png",       4, 2, 4),
        ("Lower F4",       "assets/sprites/ab32_transparent/ab32_lower_sheet.png",       4, 2, 4),
        ("AtkSideHead F1", "assets/sprites/ab16_transparent/atk_side_head_sheet.png",    4, 1, 1),
        ("AtkSideBody F1", "assets/sprites/ab16_transparent/atk_side_body_sheet.png",    4, 1, 1),
        ("Counter F1",     "assets/sprites/ab16_transparent/counter4_strike_sheet.png",  4, 1, 1),
        ("KD Solar F0",    "assets/sprites/ab32_transparent/kd_ab_solar_sheet.png",      4, 2, 0),
        ("KD HeadSide F0", "assets/sprites/ab32_transparent/kd_head_side_sheet.png",     4, 2, 0),
        ("Getup F7",       "assets/sprites/ab32_transparent/getup_ground_sheet.png",     4, 2, 7),
    ]
    gcols, grows = 6, 2
    grid = Image.new("RGBA", (W * gcols, (H + 22) * grows), (30, 36, 48, 255))
    draw = ImageDraw.Draw(grid)
    for i, (lbl, path, sc, sr, idx) in enumerate(samples):
        im = Image.open(path).convert("RGBA")
        fw, fh = im.size[0] // sc, im.size[1] // sr
        fr = im.crop(((idx % sc) * fw, (idx // sc) * fh, ((idx % sc) + 1) * fw, ((idx // sc) + 1) * fh))
        gx = (i % gcols) * W
        gy = (i // gcols) * (H + 22)
        grid.alpha_composite(fr, (gx, gy + 22))
        draw.rectangle([(gx, gy), (gx + W - 1, gy + 21)], fill=(14, 18, 26, 255))
        draw.text((gx + 6, gy + 5), f"AFTER {lbl}", fill=(140, 255, 180, 255))
        for ly, col in [(134, (0,255,255,150)), (194, (120,255,120,150)), (265, (255,220,0,170)), (312, (255,100,140,170))]:
            draw.line([(gx, gy + 22 + ly), (gx + W - 1, gy + 22 + ly)], fill=col, width=1)
    grid.resize((W * gcols // 2, (H + 22) * grows // 2), Image.Resampling.LANCZOS).save("/tmp/scale_after_grid.png")
    print("Saved /tmp/scale_after_grid.png")


if __name__ == "__main__":
    main()
