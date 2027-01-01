#!/usr/bin/env python3
"""Process and align the 6 new 4x2 (8-frame) knockdown & ground-getup sprite sheets.
Uses pure PIL (no numpy) with flood-fill white background removal + gentle edge defringe,
and uniform per-sheet scaling anchored to Sakura's upright idle frame (top=89, bot=352, cx=128)
so characters never shrink/grow weirdly while collapsing or standing up.
"""
import os
from collections import deque
from PIL import Image

BRAIN_DIR = "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/120436a6-c1b0-48fa-9258-cecf889a3249"
OUT_DIR = "/home/antigravity/KowlooniaTaiwan/Boxer/assets/sprites/ab32_transparent"
CELL_W, CELL_H = 256, 352
COLS, ROWS = 4, 2

# (source_jpg, out_png, anchor_frame_idx, anchor_top, anchor_bot, mode)
# mode:
#   'waist_up'  -> anchor frame is waist/thigh-up upright (align F_anchor top=89, bot=352; other frames preserve uniform scale & floor baseline)
#   'full_body' -> anchor frame includes legs/boots (back fall); scale gently so F0 upper body connects well and F7 fits inside 256x352
JOBS = [
    ("kd_ab_flank_8f_1798754788845.jpg",   "kd_ab_flank_sheet.png",   0, 89, 352, "waist_up"),
    ("kd_ab_solar_8f_1798754791190.jpg",   "kd_ab_solar_sheet.png",   0, 89, 352, "waist_up"),
    ("kd_head_dazed_8f_1798754801850.jpg", "kd_head_dazed_sheet.png", 0, 89, 352, "waist_up"),
    ("kd_head_side_8f_1798754838313.jpg",  "kd_head_side_sheet.png",  0, 89, 352, "side_fall"),
    ("kd_head_back_8f_1798754857747.jpg",  "kd_head_back_sheet.png",  0, 96, 344, "full_body"),
    ("getup_ground_8f_1798754840642.jpg",  "getup_ground_sheet.png",  7, 89, 352, "waist_up"),
]


def remove_white_bg(img: Image.Image, thresh: int = 238, soft: int = 212) -> Image.Image:
    """Flood-fill background removal from cell borders to preserve interior white wrist tape/eyes."""
    rgba = img.convert("RGBA")
    w, h = rgba.size
    px = rgba.load()
    visited = bytearray(w * h)
    bg = bytearray(w * h)
    q = deque()

    def is_bg_cand(r, g, b):
        # High brightness & low saturation (near-white or faint cool/warm JPEG shadow)
        mx = max(r, g, b)
        mn = min(r, g, b)
        return mn >= thresh and (mx - mn) <= 22

    # Seed from all 4 borders
    for x in range(w):
        for y in (0, h - 1):
            r, g, b, _ = px[x, y]
            if is_bg_cand(r, g, b):
                idx = y * w + x
                if not visited[idx]:
                    visited[idx] = 1
                    q.append((x, y))
    for y in range(h):
        for x in (0, w - 1):
            r, g, b, _ = px[x, y]
            if is_bg_cand(r, g, b):
                idx = y * w + x
                if not visited[idx]:
                    visited[idx] = 1
                    q.append((x, y))

    while q:
        x, y = q.popleft()
        bg[y * w + x] = 1
        for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
            if 0 <= nx < w and 0 <= ny < h:
                idx = ny * w + nx
                if not visited[idx]:
                    r, g, b, _ = px[nx, ny]
                    if is_bg_cand(r, g, b):
                        visited[idx] = 1
                        q.append((nx, ny))

    # Clear background pixels & softly feather immediate 1px boundary to remove white JPEG halo
    for y in range(h):
        row = y * w
        for x in range(w):
            if bg[row + x]:
                px[x, y] = (0, 0, 0, 0)

    # 1-pass soft anti-halo on pixels adjacent to transparent background
    for y in range(1, h - 1):
        row = y * w
        for x in range(1, w - 1):
            if not bg[row + x]:
                r, g, b, a = px[x, y]
                mn = min(r, g, b)
                mx = max(r, g, b)
                if mn >= soft and (mx - mn) <= 26:
                    if bg[row + x - 1] or bg[row + x + 1] or bg[row - w + x] or bg[row + w + x]:
                        t = max(0.0, min(1.0, (thresh - mn) / float(max(1, thresh - soft))))
                        px[x, y] = (r, g, b, int(a * t))
    return rgba


def get_bbox(im: Image.Image):
    """Return non-transparent bounding box (x0, y0, x1, y1) ignoring tiny stray specks."""
    alpha = im.getchannel("A")
    # Threshold alpha > 24 to ignore faint edge specks
    mask = alpha.point(lambda v: 255 if v > 24 else 0)
    return mask.getbbox()


def process_sheet(src_name, out_name, anchor_idx, anchor_top, anchor_bot, mode):
    src_path = os.path.join(BRAIN_DIR, src_name)
    im = Image.open(src_path).convert("RGBA")
    sw, sh = im.size
    cw, ch = sw / COLS, sh / ROWS

    # Slice 8 cells & remove white background
    cells = []
    bboxes = []
    for idx in range(COLS * ROWS):
        c = idx % COLS
        r = idx // COLS
        # Slight 2px inner inset avoids cross-cell bleed
        x0 = int(round(c * cw)) + 2
        y0 = int(round(r * ch)) + 2
        x1 = int(round((c + 1) * cw)) - 2
        y1 = int(round((r + 1) * ch)) - 2
        cell = remove_white_bg(im.crop((x0, y0, x1, y1)))
        bb = get_bbox(cell)
        cells.append(cell)
        bboxes.append(bb)

    abb = bboxes[anchor_idx]
    assert abb is not None, f"Empty anchor frame in {src_name}"
    a_w = abb[2] - abb[0]
    a_h = abb[3] - abb[1]

    target_h = anchor_bot - anchor_top
    base_scale = target_h / float(a_h)
    # Prevent anchor frame from exceeding cell width
    if a_w * base_scale > CELL_W - 8:
        base_scale = (CELL_W - 8) / float(a_w)

    sheet = Image.new("RGBA", (CELL_W * COLS, CELL_H * ROWS), (0, 0, 0, 0))

    for idx, (cell, bb) in enumerate(zip(cells, bboxes)):
        if bb is None:
            continue
        crop = cell.crop(bb)
        bw, bh = crop.size
        scale = base_scale

        # If a horizontal fall frame (e.g. side_fall F5..F7 or back_fall F4..F7) is wider than CELL_W,
        # scale just enough to fit cleanly inside 252px width without clipping limbs.
        if bw * scale > CELL_W - 4:
            scale = (CELL_W - 4) / float(bw)
        if bh * scale > CELL_H - 12:
            scale = min(scale, (CELL_H - 12) / float(bh))

        nw = max(1, int(round(bw * scale)))
        nh = max(1, int(round(bh * scale)))
        resized = crop.resize((nw, nh), Image.Resampling.LANCZOS)

        # Horizontal centering
        px_x = (CELL_W - nw) // 2
        # Vertical placement: anchor to floor baseline so kneeling/falling frames naturally sink downward!
        if mode == "full_body":
            # Back fall: F0..F3 stay near floor y=344; F4..F7 settle smoothly onto mat y=346
            px_y = anchor_bot - nh
        else:
            # Waist-up & side-fall: floor baseline at anchor_bot (352) so head/torso drops down naturally
            px_y = anchor_bot - nh

        px_y = max(4, min(CELL_H - nh, px_y))

        c = idx % COLS
        r = idx // COLS
        sheet.paste(resized, (c * CELL_W + px_x, r * CELL_H + px_y), resized)

    os.makedirs(OUT_DIR, exist_ok=True)
    out_path = os.path.join(OUT_DIR, out_name)
    sheet.save(out_path, optimize=True)
    print(f"Saved {out_name}: {sheet.size}, base_scale={base_scale:.3f}, anchor_bbox={abb}")


if __name__ == "__main__":
    for job in JOBS:
        process_sheet(*job)
