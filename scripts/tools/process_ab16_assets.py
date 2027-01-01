#!/usr/bin/env python3
"""
Surgical Chroma-Key + Green-Despill + Auto-Alignment Pipeline for all 124 Slow-Motion Sakuga Frames:
- 7 Abdominal Zones x 16 frames (4x4 sheet, 1024x1408, 256x352 per cell)
- Head Heavy Hit x 8 frames (4x2 sheet, 1024x704, 256x352 per cell)
- Sakura Counter-Strike x 4 frames (4x1 sheet, 1024x352, 256x352 per cell)
"""
import json
import os
import sys
from PIL import Image

sys.path.insert(0, "scripts/tools")
from process_live2d_assets import chroma_key_green

ART_DIR = "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/120436a6-c1b0-48fa-9258-cecf889a3249"
OUT_DIR = "assets/sprites/ab16_transparent"
os.makedirs(OUT_DIR, exist_ok=True)

CELL_W, CELL_H = 256, 352

AB16_SOURCES = {
    "solar":   ("ab16_solar_a_1798708068927.jpg",   "ab16_solar_b_1798708066256.jpg"),
    "liver":   ("ab16_liver_a_1798708073728.jpg",   "ab16_liver_b_1798708071505.jpg"),
    "stomach": ("ab16_stomach_a_1798708215986.jpg", "ab16_stomach_b_1798708215583.jpg"),
    "navel":   ("ab16_navel_a_1798708217288.jpg",   "ab16_navel_b_1798708219912.jpg"),
    "lower":   ("ab16_lower_a_1798708374433.jpg",   "ab16_lower_b_1798708374011.jpg"),
    "spleen":  ("ab16_spleen_a_1798708392510.jpg",  "ab16_spleen_b_1798708382153.jpg"),
    "oblique": ("ab16_oblique_a_1798708554692.jpg", "ab16_oblique_b_1798708556493.jpg"),
}
HEAD8_SRC = "head8_hit_slowmo_1798708555613.jpg"
COUNTER4_SRC = "counter4_strike_sheet_1798708567132.jpg"


def align_cell(raw_cell: Image.Image) -> Image.Image:
    clean = chroma_key_green(raw_cell, keep_largest_cc=True, min_cc_ratio=0.04)
    scale = min(CELL_W / max(1, raw_cell.width), CELL_H / max(1, raw_cell.height))
    nw = int(round(raw_cell.width * scale))
    nh = int(round(raw_cell.height * scale))
    resized = clean.resize((nw, nh), Image.LANCZOS)

    rpx = resized.load()
    bot_y = nh - 1
    for yy in range(nh - 1, -1, -1):
        if any(rpx[xx, yy][3] >= 40 for xx in range(nw)):
            bot_y = yy
            break
    hip_sum_x, hip_cnt = 0, 0
    for yy in range(int(bot_y * 0.65), bot_y + 1):
        for xx in range(nw):
            if rpx[xx, yy][3] >= 40:
                hip_sum_x += xx
                hip_cnt += 1
    hip_cx = (hip_sum_x / hip_cnt) if hip_cnt > 0 else (nw * 0.5)

    ox = max(-22, min(22, int(round(CELL_W * 0.5 - hip_cx))))
    oy = max(-8, min(24, (CELL_H - 1) - bot_y))

    out = Image.new("RGBA", (CELL_W, CELL_H), (0, 0, 0, 0))
    out.alpha_composite(resized, (ox, oy))
    return out


def slice_grid(path: str, cols: int, rows: int, y_pad_top: float = 0.0):
    im = Image.open(path).convert("RGB")
    sw, sh = im.size
    y_start = int(sh * y_pad_top)
    cw = sw / cols
    ch = (sh - y_start) / rows
    cells = []
    for r in range(rows):
        for c in range(cols):
            x0 = int(round(c * cw)) + 2
            y0 = y_start + int(round(r * ch)) + 2
            x1 = int(round((c + 1) * cw)) - 2
            y1 = y_start + int(round((r + 1) * ch)) - 2
            cells.append(align_cell(im.crop((x0, y0, x1, y1))))
    return cells


def main():
    meta_out = {"cell_size": [CELL_W, CELL_H], "ab16_sheets": {}}
    # 1. Process all 7 x 16-frame abdominal slow-motion sheets (4x4)
    for zk, (fa, fb) in AB16_SOURCES.items():
        cells_a = slice_grid(os.path.join(ART_DIR, fa), 4, 2)
        cells_b = slice_grid(os.path.join(ART_DIR, fb), 4, 2)
        all16 = cells_a + cells_b
        sheet = Image.new("RGBA", (CELL_W * 4, CELL_H * 4), (0, 0, 0, 0))
        for idx, cell in enumerate(all16):
            r, c = divmod(idx, 4)
            sheet.paste(cell, (c * CELL_W, r * CELL_H))
        out_p = os.path.join(OUT_DIR, f"ab16_{zk}_sheet.png")
        sheet.save(out_p)
        meta_out["ab16_sheets"][zk] = out_p
        print(f"Packed 16-frame sheet: {out_p} ({sheet.size})")

    # 2. Process 8-frame slow-motion head whip (4x2)
    head_cells = slice_grid(os.path.join(ART_DIR, HEAD8_SRC), 4, 2)
    head_sheet = Image.new("RGBA", (CELL_W * 4, CELL_H * 2), (0, 0, 0, 0))
    for idx, cell in enumerate(head_cells):
        r, c = divmod(idx, 4)
        head_sheet.paste(cell, (c * CELL_W, r * CELL_H))
    head_p = os.path.join(OUT_DIR, "head8_hit_sheet.png")
    head_sheet.save(head_p)
    meta_out["head8_sheet"] = head_p
    print(f"Packed 8-frame head sheet: {head_p} ({head_sheet.size})")

    # 3. Process 4-frame counter-strike (4x1, crop top 14% pure green margin so scale matches!)
    cnt_cells = slice_grid(os.path.join(ART_DIR, COUNTER4_SRC), 4, 1, y_pad_top=0.14)
    cnt_sheet = Image.new("RGBA", (CELL_W * 4, CELL_H), (0, 0, 0, 0))
    for idx, cell in enumerate(cnt_cells):
        cnt_sheet.paste(cell, (idx * CELL_W, 0))
    cnt_p = os.path.join(OUT_DIR, "counter4_strike_sheet.png")
    cnt_sheet.save(cnt_p)
    meta_out["counter4_sheet"] = cnt_p
    print(f"Packed 4-frame counter sheet: {cnt_p} ({cnt_sheet.size})")

    # Update data/live2d_rig.json
    with open("data/live2d_rig.json", "r", encoding="utf-8") as f:
        rig = json.load(f)
    rig["slowmo_16f"] = meta_out
    with open("data/live2d_rig.json", "w", encoding="utf-8") as f:
        json.dump(rig, f, indent=2, ensure_ascii=False)
    print("Updated data/live2d_rig.json with all 124 aligned slow-motion frames!")


if __name__ == "__main__":
    main()
