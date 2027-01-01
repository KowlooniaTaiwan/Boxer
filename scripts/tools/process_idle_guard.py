#!/usr/bin/env python3
"""
Chroma-key + Despill + Exact Reference-Height Normalization for:
- idle8_loop_sheet.png  (4x2 = 8 frames, 1024x704, 256x352 per cell)
- guard4_block_sheet.png (4x1 = 4 frames, 1024x352, 256x352 per cell)
Matches Sakura's exact head-to-shorts pixel height and hip center of ab16_solar_sheet.png F16!
"""
import json
import os
import sys
from PIL import Image

sys.path.insert(0, "scripts/tools")
from process_live2d_assets import chroma_key_green

ART_DIR = "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/120436a6-c1b0-48fa-9258-cecf889a3249"
OUT_DIR = "assets/sprites/ab16_transparent"
CELL_W, CELL_H = 256, 352

IDLE8_SRC = os.path.join(ART_DIR, "idle8_loop_sheet_1798710952886.jpg")
GUARD4_SRC = os.path.join(ART_DIR, "guard4_block_sheet_1798710949726.jpg")


def measure_cell_bounds(cell: Image.Image):
    px = cell.load()
    w, h = cell.size
    top_y, bot_y = h, 0
    for y in range(h):
        row_has = False
        for x in range(w):
            if px[x, y][3] >= 40:
                row_has = True
                break
        if row_has:
            if y < top_y:
                top_y = y
            if y > bot_y:
                bot_y = y
    if top_y >= bot_y:
        return 0, h - 1, h, w * 0.5
    hip_sum_x, hip_cnt = 0, 0
    for y in range(int(top_y + (bot_y - top_y) * 0.65), bot_y + 1):
        for x in range(w):
            if px[x, y][3] >= 40:
                hip_sum_x += x
                hip_cnt += 1
    hip_cx = (hip_sum_x / hip_cnt) if hip_cnt > 0 else w * 0.5
    return top_y, bot_y, (bot_y - top_y + 1), hip_cx


def align_to_ref_height(raw_cell: Image.Image, ref_fig_h: float, max_w: int = 248) -> Image.Image:
    clean = chroma_key_green(raw_cell, keep_largest_cc=True, min_cc_ratio=0.03)
    bbox = clean.getbbox()
    if not bbox:
        return Image.new("RGBA", (CELL_W, CELL_H), (0, 0, 0, 0))
    tight = clean.crop(bbox)
    tw, th = tight.size
    scale = ref_fig_h / max(1, th)
    if tw * scale > max_w:
        scale = max_w / max(1, tw)
    nw = max(1, int(round(tw * scale)))
    nh = max(1, int(round(th * scale)))
    resized = tight.resize((nw, nh), Image.LANCZOS)

    _, bot_y, _, hip_cx = measure_cell_bounds(resized)
    ox = int(round(CELL_W * 0.5 - hip_cx))
    oy = (CELL_H - 1) - bot_y

    out = Image.new("RGBA", (CELL_W, CELL_H), (0, 0, 0, 0))
    out.alpha_composite(resized, (ox, oy))
    return out


def pack_sheet(src_path: str, cols: int, rows: int, ref_fig_h: float, out_path: str):
    im = Image.open(src_path).convert("RGB")
    sw, sh = im.size
    cw, ch = sw / cols, sh / rows
    sheet = Image.new("RGBA", (CELL_W * cols, CELL_H * rows), (0, 0, 0, 0))
    heights = []
    for r in range(rows):
        for c in range(cols):
            x0, y0 = int(round(c * cw)) + 2, int(round(r * ch)) + 2
            x1, y1 = int(round((c + 1) * cw)) - 2, int(round((r + 1) * ch)) - 2
            cell = align_to_ref_height(im.crop((x0, y0, x1, y1)), ref_fig_h)
            _, _, fh, _ = measure_cell_bounds(cell)
            heights.append(fh)
            sheet.paste(cell, (c * CELL_W, r * CELL_H))
    sheet.save(out_path)
    print(f"Packed {out_path} ({sheet.size}) | figure heights: {heights}")


def main():
    # Measure exact reference standing figure height from ab16_solar_sheet.png F16 (row 3, col 3)
    ref_sheet = Image.open(os.path.join(OUT_DIR, "ab16_solar_sheet.png")).convert("RGBA")
    f16 = ref_sheet.crop((3 * CELL_W, 3 * CELL_H, 4 * CELL_W, 4 * CELL_H))
    top_y, bot_y, ref_h, hip_cx = measure_cell_bounds(f16)
    print(f"Reference ab16_solar F16: top={top_y}, bot={bot_y}, fig_h={ref_h}, hip_cx={hip_cx:.1f}")

    idle_p = os.path.join(OUT_DIR, "idle8_loop_sheet.png")
    guard_p = os.path.join(OUT_DIR, "guard4_block_sheet.png")
    pack_sheet(IDLE8_SRC, 4, 2, ref_h, idle_p)
    pack_sheet(GUARD4_SRC, 4, 1, ref_h, guard_p)

    # Also audit counter4 F04 and head8 F08 heights for exact ratio comparison
    for name, fname, col, row in [
        ("counter4 F04", "counter4_strike_sheet.png", 3, 0),
        ("head8 F08", "head8_hit_sheet.png", 3, 1),
        ("ab16_liver F16", "ab16_liver_sheet.png", 3, 3),
    ]:
        s = Image.open(os.path.join(OUT_DIR, fname)).convert("RGBA")
        cell = s.crop((col * CELL_W, row * CELL_H, (col + 1) * CELL_W, (row + 1) * CELL_H))
        ty, by, fh, cx = measure_cell_bounds(cell)
        print(f"Audit {name:15s}: top={ty:3d}, bot={by:3d}, fig_h={fh:3d} (ratio vs ref = {fh/ref_h:.3f})")

    # Register in data/live2d_rig.json
    with open("data/live2d_rig.json", "r", encoding="utf-8") as f:
        rig = json.load(f)
    rig["slowmo_16f"]["idle8_sheet"] = idle_p
    rig["slowmo_16f"]["guard4_sheet"] = guard_p
    with open("data/live2d_rig.json", "w", encoding="utf-8") as f:
        json.dump(rig, f, indent=2, ensure_ascii=False)
    print("Updated data/live2d_rig.json with idle8_sheet and guard4_sheet!")


if __name__ == "__main__":
    main()
