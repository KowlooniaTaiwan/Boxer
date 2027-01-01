#!/usr/bin/env python3
"""
Quantitative Motion-Smoothness Quality Gate for all 2D cel sprite sheets.
Measures frame-to-frame Head, Body, Left Glove, Right Glove displacements (in 256x352 cell px)
and Silhouette IoU across idle8, head16, kd16, and all 7 ab32 sheets.
"""
import math
import os
import sys
from PIL import Image

CELL_W, CELL_H = 256, 352
DW, DH = 128, 176


def measure_cell_features(cell: Image.Image):
    small = cell.resize((DW, DH), Image.NEAREST)
    px = small.load()
    top_y, bot_y = DH, 0
    mask = set()
    for y in range(DH):
        for x in range(DW):
            if px[x, y][3] >= 40:
                mask.add((x, y))
                if y < top_y:
                    top_y = y
                if y > bot_y:
                    bot_y = y
    h = max(1, bot_y - top_y)
    hx = hy = hc = bx = by = bc = 0
    lx = ly = lc = rx = ry = rc = 0
    for (x, y) in mask:
        if y <= top_y + h * 0.35:
            hx += x; hy += y; hc += 1
        else:
            bx += x; by += y; bc += 1
        R, G, B, _ = px[x, y]
        # Strict deep-red boxing glove detector (excludes pink hair & skin)
        if y > top_y + h * 0.25 and R > 120 and G < 70 and B < 70:
            if x < DW // 2:
                lx += x; ly += y; lc += 1
            else:
                rx += x; ry += y; rc += 1
    return dict(
        top_y=top_y * 2,
        h=h * 2,
        head=(hx / max(1, hc) * 2, hy / max(1, hc) * 2),
        body=(bx / max(1, bc) * 2, by / max(1, bc) * 2),
        lg=(lx / lc * 2, ly / lc * 2) if lc > 8 else None,
        rg=(rx / rc * 2, ry / rc * 2) if rc > 8 else None,
        mask=mask,
    )


def pair_metrics(s1, s2):
    dh = math.hypot(s2["head"][0] - s1["head"][0], s2["head"][1] - s1["head"][1])
    db = math.hypot(s2["body"][0] - s1["body"][0], s2["body"][1] - s1["body"][1])
    dlg = math.hypot(s2["lg"][0] - s1["lg"][0], s2["lg"][1] - s1["lg"][1]) if (s1["lg"] and s2["lg"]) else 0.0
    drg = math.hypot(s2["rg"][0] - s1["rg"][0], s2["rg"][1] - s1["rg"][1]) if (s1["rg"] and s2["rg"]) else 0.0
    dtop = abs(s2["top_y"] - s1["top_y"])
    inter = len(s1["mask"] & s2["mask"])
    union = len(s1["mask"] | s2["mask"])
    iou = inter / max(1, union)
    return dh, db, dlg, drg, dtop, iou


def analyze_sheet(path: str, cols: int, rows: int, is_loop: bool = False):
    im = Image.open(path).convert("RGBA")
    feats = []
    for r in range(rows):
        for c in range(cols):
            cell = im.crop((c * CELL_W, r * CELL_H, (c + 1) * CELL_W, (r + 1) * CELL_H))
            feats.append(measure_cell_features(cell))
    jumps = []
    n = len(feats)
    pairs = [(i, i + 1) for i in range(n - 1)]
    if is_loop:
        pairs.append((n - 1, 0))
    for i, j in pairs:
        dh, db, dlg, drg, dtop, iou = pair_metrics(feats[i], feats[j])
        jumps.append((i + 1, j + 1, dh, db, dlg, drg, dtop, iou, max(dh, db, dlg, drg, dtop)))
    max_h = max(x[2] for x in jumps)
    max_b = max(x[3] for x in jumps)
    max_g = max(max(x[4], x[5]) for x in jumps)
    min_iou = min(x[7] for x in jumps)
    worst = sorted(jumps, key=lambda x: -x[8])[:3]
    print(f"[{os.path.basename(path):24s}] maxHead={max_h:4.1f}px  maxBody={max_b:4.1f}px  maxGlove={max_g:4.1f}px  minIoU={min_iou:.2f}")
    for f1, f2, dh, db, dlg, drg, dtop, iou, _ in worst:
        print(f"   worst F{f1:02d}->F{f2:02d}: head={dh:4.1f}  body={db:4.1f}  Lg={dlg:4.1f}  Rg={drg:4.1f}  dTop={dtop:2d}  IoU={iou:.2f}")


def main():
    analyze_sheet("assets/sprites/ab16_transparent/idle8_loop_sheet.png", 4, 2, is_loop=True)
    analyze_sheet("assets/sprites/ab32_transparent/head16_hit_sheet.png", 4, 4)
    analyze_sheet("assets/sprites/ab32_transparent/kd16_clutch_sheet.png", 4, 4)
    for zk in ["solar", "liver", "stomach", "navel", "lower", "spleen", "oblique"]:
        analyze_sheet(f"assets/sprites/ab32_transparent/ab32_{zk}_sheet.png", 8, 4)


if __name__ == "__main__":
    main()
