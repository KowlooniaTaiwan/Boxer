#!/usr/bin/env python3
"""Fixes 3 sprite-level visual defects found in the 120-action live playtest & pixel audit:
1. Removes enclosed pure-white background holes trapped under armpits / between arms & torso
   (e.g., getup_ground F02-F04, kd_*, ab32_*) while preserving eyes and white wrist tape.
2. Removes detached floating specks/yellow ribbon fragments disconnected from Sakura's body.
3. Re-aligns head_heavy_turn_sheet.png so bot=352 (matching idle8_loop 1:1 with zero 30px vertical pop).
Pure PIL (no numpy).
"""
import os
from collections import deque
from PIL import Image

BASE = "/home/antigravity/KowlooniaTaiwan/Boxer/assets/sprites"

SHEETS = [
    ("ab16_transparent/idle8_loop_sheet.png", 4, 2, False),
    ("ab32_transparent/ab32_solar_sheet.png", 4, 2, True),
    ("ab32_transparent/ab32_liver_sheet.png", 4, 2, True),
    ("ab32_transparent/ab32_stomach_sheet.png", 4, 2, True),
    ("ab32_transparent/ab32_navel_sheet.png", 4, 2, True),
    ("ab32_transparent/ab32_lower_sheet.png", 4, 2, True),
    ("ab32_transparent/ab32_spleen_sheet.png", 4, 2, True),
    ("ab32_transparent/ab32_oblique_sheet.png", 4, 2, True),
    ("ab32_transparent/head_light_hit_sheet.png", 4, 2, True),
    ("ab32_transparent/head_heavy_turn_sheet.png", 4, 2, True),
    ("ab16_transparent/atk_side_head_sheet.png", 4, 1, True),
    ("ab16_transparent/atk_center_head_sheet.png", 4, 1, True),
    ("ab16_transparent/atk_side_body_sheet.png", 4, 1, True),
    ("ab16_transparent/atk_center_body_sheet.png", 4, 1, True),
    ("ab32_transparent/kd16_clutch_sheet.png", 4, 4, True),
    ("ab32_transparent/kd_ab_flank_sheet.png", 4, 2, True),
    ("ab32_transparent/kd_ab_solar_sheet.png", 4, 2, True),
    ("ab32_transparent/kd_head_dazed_sheet.png", 4, 2, True),
    ("ab32_transparent/kd_head_side_sheet.png", 4, 2, True),
    ("ab32_transparent/kd_head_back_sheet.png", 4, 2, True),
    ("ab32_transparent/getup_ground_sheet.png", 4, 2, True),
]


def clean_enclosed_white_pockets(cell: Image.Image) -> int:
    """Remove enclosed pure-white background pockets (armpit triangles, inner-arm gaps)
    without touching sclera/eyes or white wrist wraps."""
    w, h = cell.size
    px = cell.load()
    visited = bytearray(w * h)
    removed_px = 0

    def is_pure_white_bg(r, g, b, a):
        if a < 180:
            return False
        mn = min(r, g, b)
        mx = max(r, g, b)
        # Pure flat white background trapped inside closed arm loops (very high brightness, near-zero chroma)
        return mn >= 244 and (mx - mn) <= 10

    for y in range(h):
        row = y * w
        for x in range(w):
            idx = row + x
            if visited[idx]:
                continue
            r, g, b, a = px[x, y]
            if not is_pure_white_bg(r, g, b, a):
                continue

            # Flood-fill this pure-white connected component
            q = deque([(x, y)])
            visited[idx] = 1
            comp = []
            min_x, max_x, min_y, max_y = x, x, y, y
            adj_red_glove = 0
            adj_total = 0

            while q:
                cx, cy = q.popleft()
                comp.append((cx, cy))
                if cx < min_x: min_x = cx
                if cx > max_x: max_x = cx
                if cy < min_y: min_y = cy
                if cy > max_y: max_y = cy
                for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
                    if 0 <= nx < w and 0 <= ny < h:
                        nidx = ny * w + nx
                        nr, ng, nb, na = px[nx, ny]
                        if not visited[nidx] and is_pure_white_bg(nr, ng, nb, na):
                            visited[nidx] = 1
                            q.append((nx, ny))
                        elif na >= 180 and not is_pure_white_bg(nr, ng, nb, na):
                            adj_total += 1
                            # Red glove leather next to white wrist tape has high R and low G/B
                            if nr > 110 and nr > ng + 45 and nr > nb + 45:
                                adj_red_glove += 1

            area = len(comp)
            # Protect tiny highlights, eye sclera (small area < 85px), and wrist tape (heavily bordered by red glove)
            if area < 95:
                continue
            red_ratio = adj_red_glove / float(max(1, adj_total))
            if red_ratio > 0.22 and area < 360:
                continue

            # This is an enclosed white background pocket (e.g. armpit / under-arm / between thighs)!
            comp_set = set(comp)
            for cx, cy in comp:
                px[cx, cy] = (0, 0, 0, 0)
            removed_px += area

            # 1px soft anti-halo around removed pocket border
            for cx, cy in comp:
                for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
                    if 0 <= nx < w and 0 <= ny < h and (nx, ny) not in comp_set:
                        nr, ng, nb, na = px[nx, ny]
                        if na > 0 and min(nr, ng, nb) >= 218 and (max(nr, ng, nb) - min(nr, ng, nb)) <= 24:
                            px[nx, ny] = (nr, ng, nb, int(na * 0.25))

    return removed_px


def remove_detached_specks(cell: Image.Image) -> int:
    """Remove small disconnected floating artifacts (e.g., detached yellow ribbon flecks or stray dots)
    while keeping the main body silhouette intact."""
    w, h = cell.size
    px = cell.load()
    visited = bytearray(w * h)
    comps = []

    for y in range(h):
        row = y * w
        for x in range(w):
            idx = row + x
            if visited[idx] or px[x, y][3] < 24:
                continue
            q = deque([(x, y)])
            visited[idx] = 1
            comp = []
            while q:
                cx, cy = q.popleft()
                comp.append((cx, cy))
                for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
                    if 0 <= nx < w and 0 <= ny < h:
                        nidx = ny * w + nx
                        if not visited[nidx] and px[nx, ny][3] >= 24:
                            visited[nidx] = 1
                            q.append((nx, ny))
            comps.append(comp)

    if len(comps) <= 1:
        return 0

    comps.sort(key=len, reverse=True)
    main_size = len(comps[0])
    removed = 0
    for comp in comps[1:]:
        # Delete any disconnected fragment smaller than 220px (or < 1.5% of main body)
        if len(comp) < 220 and len(comp) < main_size * 0.015:
            for cx, cy in comp:
                px[cx, cy] = (0, 0, 0, 0)
            removed += len(comp)
    return removed


def fix_head_heavy_turn_alignment(im: Image.Image, cols: int, rows: int) -> Image.Image:
    """Re-align head_heavy_turn_sheet.png from bot=322 -> bot=352 (matching idle8_loop 1:1)."""
    cw, ch = im.width // cols, im.height // rows
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    # Compute uniform scale from F0 so height goes from 233 -> 263 (top=89, bot=352)
    f0 = im.crop((0, 0, cw, ch))
    bb0 = f0.getchannel("A").point(lambda v: 255 if v > 24 else 0).getbbox()
    f0_h = bb0[3] - bb0[1]
    scale = (352 - 89) / float(f0_h)  # ~1.1288
    for idx in range(cols * rows):
        c, r = idx % cols, idx // cols
        cell = im.crop((c * cw, r * ch, (c + 1) * cw, (r + 1) * ch))
        bb = cell.getchannel("A").point(lambda v: 255 if v > 24 else 0).getbbox()
        if not bb:
            continue
        crop = cell.crop(bb)
        bw, bh = crop.size
        sc = min(scale, (cw - 2) / float(bw))
        nw = max(1, int(round(bw * sc)))
        nh = max(1, int(round(bh * sc)))
        resized = crop.resize((nw, nh), Image.Resampling.LANCZOS)
        px_x = (cw - nw) // 2
        px_y = max(4, 352 - nh)
        out.paste(resized, (c * cw + px_x, r * ch + px_y), resized)
    return out


def main():
    for rel, cols, rows, clean_specks in SHEETS:
        p = os.path.join(BASE, rel)
        if not os.path.exists(p):
            continue
        im = Image.open(p).convert("RGBA")
        cw, ch = im.width // cols, im.height // rows
        out = Image.new("RGBA", im.size, (0, 0, 0, 0))
        tot_white = 0
        tot_specks = 0
        for idx in range(cols * rows):
            c, r = idx % cols, idx // cols
            cell = im.crop((c * cw, r * ch, (c + 1) * cw, (r + 1) * ch))
            tot_white += clean_enclosed_white_pockets(cell)
            if clean_specks:
                tot_specks += remove_detached_specks(cell)
            out.paste(cell, (c * cw, r * ch))

        if rel.endswith("head_heavy_turn_sheet.png"):
            out = fix_head_heavy_turn_alignment(out, cols, rows)
            print(f"Re-aligned {rel} to bot=352 (1:1 idle scale)")

        if tot_white > 0 or tot_specks > 0 or rel.endswith("head_heavy_turn_sheet.png"):
            out.save(p, optimize=True)
            print(f"Cleaned {rel:42s} | white_holes_removed={tot_white:5d}px | specks_removed={tot_specks:4d}px")


if __name__ == "__main__":
    main()
