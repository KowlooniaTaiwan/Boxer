#!/usr/bin/env python3
"""
Packs TRUE 32-Frame Abdominal Slow-Motion Sheets (8x4, 2048x1408, 7 zones = 224 frames)
and TRUE 16-Frame Head Slow-Motion Sheet (4x4, 1024x1408, 16 frames)
by chroma-keying the 15 newly generated middle-climax/aftershock sheets and splicing them
with the existing aligned A/B frames — all pinned to exact bot=351, cx=128, ref_h=267!
"""
import json
import os
import sys
from PIL import Image

sys.path.insert(0, "scripts/tools")
from process_live2d_assets import chroma_key_green
from process_idle_guard import measure_cell_bounds

from check_motion_smoothness import measure_cell_features, pair_metrics

ART_DIR = "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/120436a6-c1b0-48fa-9258-cecf889a3249"
AB16_DIR = "assets/sprites/ab16_transparent"
OUT_DIR = "assets/sprites/ab32_transparent"
os.makedirs(OUT_DIR, exist_ok=True)

CELL_W, CELL_H = 256, 352

IDLE8_RAW_SRC = "idle8_heroine_v3_1798729679146.jpg"
CG_AB_SOURCES = {
    "solar":   ("cg_solar_a_1798719368666.jpg",   "cg_solar_m1_1798719385501.jpg",   "cg_solar_r_1798720980002.jpg"),
    "liver":   ("cg_liver_a_1798719377032.jpg",   "cg_liver_m1_1798719386127.jpg",   "cg_liver_r_1798720982328.jpg"),
    "stomach": ("cg_stomach_a_1798719529506.jpg", "cg_stomach_m1_1798719529325.jpg", "cg_stomach_r_1798721030233.jpg"),
    "navel":   ("cg_navel_a_1798719534073.jpg",   "cg_navel_m1_1798719534033.jpg",   "cg_navel_r_1798721034595.jpg"),
    "lower":   ("cg_lower_a_1798719690632.jpg",   "cg_lower_m1_1798719694606.jpg",   "cg_lower_r_1798721033680.jpg"),
    "spleen":  ("cg_spleen_a_1798719694294.jpg",  "cg_spleen_m1_1798719694655.jpg",  "cg_spleen_r_1798721036623.jpg"),
    "oblique": ("cg_oblique_a_1798719856374.jpg", "cg_oblique_m1_1798719856959.jpg", "cg_oblique_r_1798721037177.jpg"),
}
CG_HEAD_SOURCES = ("cg_head_a_1798719862484.jpg", "cg_head_b_1798719866892.jpg")
KD16_CLUTCH_SOURCES = ("kd16_clutch_a_1798720970130.jpg", "kd16_clutch_b_v2_1798722405088.jpg")


def slice_4x2_aligned(path: str, ref_fig_h: float, ref_idx: int = 0, fixed_scale: float = 0.0):
    """Chroma-key all 8 cells of a 4x2 sheet and scale uniformly so the reference frame matches idle8 ref_fig_h."""
    im = Image.open(path).convert("RGB")
    sw, sh = im.size
    cw, ch = sw / 4.0, sh / 2.0
    cleans = []
    heights = []
    widths = []
    for r in range(2):
        for c in range(4):
            x0, y0 = int(round(c * cw)) + 2, int(round(r * ch)) + 2
            x1, y1 = int(round((c + 1) * cw)) - 2, int(round((r + 1) * ch)) - 2
            clean = chroma_key_green(im.crop((x0, y0, x1, y1)), keep_largest_cc=True, min_cc_ratio=0.04)
            bbox = clean.getbbox()
            if bbox:
                tight = clean.crop(bbox)
                cleans.append(tight)
                widths.append(tight.width)
                heights.append(tight.height)
            else:
                cleans.append(Image.new("RGBA", (1, 1), (0, 0, 0, 0)))
                widths.append(1)
                heights.append(1)

    max_w = max(widths)
    max_h = max(heights)
    if fixed_scale > 0.0:
        scale = fixed_scale
    else:
        sorted_h = sorted(heights)
        sheet_stand_h = max(heights[ref_idx], sorted_h[5])
        scale = ref_fig_h / max(1, sheet_stand_h)

    if max_w * scale > CELL_W - 4:
        scale = min(scale, (CELL_W - 4) / max(1, max_w))
    if max_h * scale > CELL_H - 4:
        scale = min(scale, (CELL_H - 4) / max(1, max_h))

    cells = []
    for tight in cleans:
        nw = max(1, int(round(tight.width * scale)))
        nh = max(1, int(round(tight.height * scale)))
        resized = tight.resize((nw, nh), Image.LANCZOS)
        _, bot_y, _, hip_cx = measure_cell_bounds(resized)
        ox = int(round(CELL_W * 0.5 - hip_cx))
        ox = max(0, min(CELL_W - nw, ox))
        oy = (CELL_H - 1) - bot_y
        out = Image.new("RGBA", (CELL_W, CELL_H), (0, 0, 0, 0))
        out.alpha_composite(resized, (ox, oy))
        cells.append(out)
    return cells, scale


def pose_cost(f1, f2):
    dh, db, dlg, drg, dtop, iou = pair_metrics(f1, f2)
    return dh * 1.4 + db * 1.2 + max(dlg, drg) * 1.1 + dtop * 0.6 + (1.0 - iou) * 45.0


def build_smooth_phase(cells, target_len: int, prev_feat=None, max_glove_px: float = 12.0, max_head_px: float = 7.5):
    """
    Build a smooth sequence of length `target_len` from `cells` without EVER jumping across
    disjoint glove clusters (> max_glove_px) or large head jumps (> max_head_px).
    Preserves natural chronological order whenever steps are smooth, and skips rogue outlier cells.
    """
    feats = [measure_cell_features(c) for c in cells]
    n = len(cells)

    # Pick starting frame closest to prev_feat (or index 0 if first phase)
    if prev_feat is None:
        start_idx = 0
    else:
        start_idx = min(range(n), key=lambda i: pose_cost(prev_feat, feats[i]))

    # Collect all cells reachable via smooth steps (glove <= max_glove_px, head <= max_head_px)
    # preserving forward progression as much as possible
    chosen = [start_idx]
    used = {start_idx}
    cur = start_idx
    while len(chosen) < n:
        cands = []
        for i in range(n):
            if i in used:
                continue
            dh, db, dlg, drg, dtop, iou = pair_metrics(feats[cur], feats[i])
            g = max(dlg, drg)
            if g <= max_glove_px and dh <= max_head_px and db <= 4.5 and iou >= 0.82:
                # Prefer smooth step + mild preference for chronological forward order
                chrono_bias = abs(i - cur) * 0.45
                cands.append((pose_cost(feats[cur], feats[i]) + chrono_bias, i))
        if not cands:
            break
        cands.sort()
        nxt = cands[0][1]
        chosen.append(nxt)
        used.add(nxt)
        cur = nxt

    # Resample `chosen` evenly to `target_len` (smooth holds on peak/transitional frames, zero choppy skips!)
    if len(chosen) == target_len:
        out_idx = chosen
    else:
        out_idx = []
        for k in range(target_len):
            pos = k * (len(chosen) - 1) / max(1, target_len - 1)
            out_idx.append(chosen[int(round(pos))])

    return [cells[i] for i in out_idx], [feats[i] for i in out_idx]


def main():
    # 0. Rebuild idle8_loop_sheet.png from raw source using smooth high-guard Cluster B loop
    ref_fig_h = 267.0
    raw_idle, _ = slice_4x2_aligned(os.path.join(ART_DIR, IDLE8_RAW_SRC), ref_fig_h, ref_idx=0)
    # Boxing Heroines-style 8-frame active raised-fists boxing bounce loop (max glove jump <= 8.3px, wrap 2.2px!)
    idle_loop_idx = [0, 1, 2, 5, 6, 3, 1, 7]
    idle_cells = [raw_idle[i] for i in idle_loop_idx]
    idle_feats = [measure_cell_features(c) for c in idle_cells]
    idle_sheet = Image.new("RGBA", (CELL_W * 4, CELL_H * 2), (0, 0, 0, 0))
    for idx, cell in enumerate(idle_cells):
        r, c = divmod(idx, 4)
        idle_sheet.paste(cell, (c * CELL_W, r * CELL_H))
    idle_p = os.path.join(AB16_DIR, "idle8_loop_sheet.png")
    idle_sheet.save(idle_p)
    print(f"Smoothed idle8_loop_sheet.png: {idle_p} ({idle_sheet.size})")

    meta_out = {
        "cell_size": [CELL_W, CELL_H],
        "ab32_sheets": {},
        "compact_guard": True,
        "no_hit_stomach_clutch": True,
        "motion_smoothed": True,
    }

    # 1. Pack all 7 x 32-frame abdominal sheets (8x4, 2048x1408) with strict motion-budget gating!
    for zk, (fa, fm1, fr) in CG_AB_SOURCES.items():
        cells_a, _ = slice_4x2_aligned(os.path.join(ART_DIR, fa), ref_fig_h, ref_idx=0)
        cells_m1, _ = slice_4x2_aligned(os.path.join(ART_DIR, fm1), ref_fig_h, ref_idx=7)
        cells_r, _ = slice_4x2_aligned(os.path.join(ART_DIR, fr), ref_fig_h, ref_idx=7)

        # Anchor Phase 1 start to idle8[0] so Idle -> Hit F01 is seamless!
        p1, f1 = build_smooth_phase(cells_a, 8, prev_feat=idle_feats[0], max_glove_px=12.0, max_head_px=7.0)
        p2, f2 = build_smooth_phase(cells_m1, 8, prev_feat=f1[-1], max_glove_px=12.0, max_head_px=7.0)
        # Anchor Phase 3 (recovery) to stay in the high-guard cluster closest to idle8[0] so F24->F25 never jumps!
        p3, f3 = build_smooth_phase(cells_r, 8, prev_feat=idle_feats[0], max_glove_px=12.0, max_head_px=7.0)
        # Bridge p2[-1] -> p3[0] by ensuring p2 ends on the Cluster-B frame closest to p3[0] if needed
        if max(pair_metrics(f2[-1], f3[0])[2:4]) > 12.5:
            p2, f2 = build_smooth_phase(cells_m1, 8, prev_feat=f3[0], max_glove_px=12.0, max_head_px=7.0)
            p2, f2 = list(reversed(p2)), list(reversed(f2))
        best_rot = min(range(len(idle_cells)), key=lambda k: pose_cost(f3[-1], idle_feats[k]))
        p4 = idle_cells[best_rot:] + idle_cells[:best_rot]

        all32 = p1 + p2 + p3 + p4
        assert len(all32) == 32

        sheet = Image.new("RGBA", (CELL_W * 8, CELL_H * 4), (0, 0, 0, 0))
        for idx, cell in enumerate(all32):
            r, c = divmod(idx, 8)
            sheet.paste(cell, (c * CELL_W, r * CELL_H))
        out_p = os.path.join(OUT_DIR, f"ab32_{zk}_sheet.png")
        sheet.save(out_p)
        meta_out["ab32_sheets"][zk] = out_p
        print(f"Packed motion-gated 32f sheet: {out_p} ({sheet.size})")

    # 2. Pack 16-frame compact-guard head hit sheet (4x4, 1024x1408) with strict motion-budget gating
    head_a, _ = slice_4x2_aligned(os.path.join(ART_DIR, CG_HEAD_SOURCES[0]), ref_fig_h, ref_idx=0)
    head_b, _ = slice_4x2_aligned(os.path.join(ART_DIR, CG_HEAD_SOURCES[1]), ref_fig_h, ref_idx=7)
    hp1, hf1 = build_smooth_phase(head_a, 8, prev_feat=idle_feats[0], max_glove_px=12.0, max_head_px=7.5)
    hp2, _ = build_smooth_phase(head_b, 8, prev_feat=hf1[-1], max_glove_px=12.0, max_head_px=7.5)
    all_head16 = hp1 + hp2
    assert len(all_head16) == 16
    head_sheet = Image.new("RGBA", (CELL_W * 4, CELL_H * 4), (0, 0, 0, 0))
    for idx, cell in enumerate(all_head16):
        r, c = divmod(idx, 4)
        head_sheet.paste(cell, (c * CELL_W, r * CELL_H))
    head_p = os.path.join(OUT_DIR, "head16_hit_sheet.png")
    head_sheet.save(head_p)
    meta_out["head16_sheet"] = head_p
    print(f"Packed motion-gated 16f head sheet: {head_p} ({head_sheet.size})")

    # 3. Pack 16-frame Slow-Motion Stomach-Clutch Knockdown sheet (4x4, 1024x1408)
    #    Use EXACT SAME uniform scale across kd_a (F01..F08) and kd_b_v2 (F09..F16) -> ZERO camera cut jump!
    kd_a, kd_scale = slice_4x2_aligned(os.path.join(ART_DIR, KD16_CLUTCH_SOURCES[0]), ref_fig_h, ref_idx=0)
    kd_b, _ = slice_4x2_aligned(os.path.join(ART_DIR, KD16_CLUTCH_SOURCES[1]), ref_fig_h, ref_idx=0, fixed_scale=kd_scale)
    # Keep natural smooth progressive sinking of kd_b_v2 (no artificial extra shift)
    all_kd16 = kd_a + kd_b
    assert len(all_kd16) == 16
    kd_sheet = Image.new("RGBA", (CELL_W * 4, CELL_H * 4), (0, 0, 0, 0))
    for idx, cell in enumerate(all_kd16):
        r, c = divmod(idx, 4)
        kd_sheet.paste(cell, (c * CELL_W, r * CELL_H))
    kd_p = os.path.join(OUT_DIR, "kd16_clutch_sheet.png")
    kd_sheet.save(kd_p)
    meta_out["kd16_sheet"] = kd_p
    print(f"Packed seamless slow-mo 16f KD sheet: {kd_p} ({kd_sheet.size})")

    # Reference idle8, guard4, counter4
    meta_out["idle8_sheet"] = idle_p
    meta_out["guard4_sheet"] = os.path.join(AB16_DIR, "guard4_block_sheet.png")
    meta_out["counter4_sheet"] = os.path.join(AB16_DIR, "counter4_strike_sheet.png")

    with open("data/live2d_rig.json", "r", encoding="utf-8") as f:
        rig = json.load(f)
    rig["slowmo_32f"] = meta_out
    with open("data/live2d_rig.json", "w", encoding="utf-8") as f:
        json.dump(rig, f, indent=2, ensure_ascii=False)
    print("Updated data/live2d_rig.json with motion-gated 32f/16f/KD16 sheets!")


if __name__ == "__main__":
    main()




