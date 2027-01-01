#!/usr/bin/env python3
"""Process and pixel-align the 7 Pixiv-style abdominal impact 4x2 (8-frame) sprite sheets
to exact idle8_loop_sheet.png framing (256x352 per cell, top=89, bot=352, cx=128).
Pure PIL (no numpy).
"""
import os
from collections import deque
from PIL import Image

BRAIN_DIR = "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/120436a6-c1b0-48fa-9258-cecf889a3249"
OUT_DIR = "/home/antigravity/KowlooniaTaiwan/Boxer/assets/sprites/ab32_transparent"
CELL_W, CELL_H = 256, 352
COLS, ROWS = 4, 2
ANCHOR_TOP, ANCHOR_BOT = 89, 352

JOBS = [
    ("ab_pixiv_solar_8f_1798756345405.jpg",   "ab32_solar_sheet.png"),
    ("ab_pixiv_liver_8f_1798756354010.jpg",   "ab32_liver_sheet.png"),
    ("ab_pixiv_stomach_8f_1798756351109.jpg", "ab32_stomach_sheet.png"),
    ("ab_pixiv_navel_8f_1798756352899.jpg",   "ab32_navel_sheet.png"),
    ("ab_pixiv_lower_8f_1798756423414.jpg",   "ab32_lower_sheet.png"),
    ("ab_pixiv_spleen_8f_1798756426430.jpg",  "ab32_spleen_sheet.png"),
    ("ab_pixiv_oblique_8f_1798756427382.jpg", "ab32_oblique_sheet.png"),
]


def remove_white_bg(img: Image.Image, thresh: int = 238, soft: int = 212) -> Image.Image:
    rgba = img.convert("RGBA")
    w, h = rgba.size
    px = rgba.load()
    visited = bytearray(w * h)
    bg = bytearray(w * h)
    q = deque()

    def is_bg_cand(r, g, b):
        mx = max(r, g, b)
        mn = min(r, g, b)
        return mn >= thresh and (mx - mn) <= 22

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

    for y in range(h):
        row = y * w
        for x in range(w):
            if bg[row + x]:
                px[x, y] = (0, 0, 0, 0)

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
    alpha = im.getchannel("A")
    mask = alpha.point(lambda v: 255 if v > 24 else 0)
    return mask.getbbox()


def process_sheet(src_name, out_name):
    im = Image.open(os.path.join(BRAIN_DIR, src_name)).convert("RGBA")
    sw, sh = im.size
    cw, ch = sw / COLS, sh / ROWS

    cells, bboxes = [], []
    for idx in range(COLS * ROWS):
        c, r = idx % COLS, idx // COLS
        x0 = int(round(c * cw)) + 2
        y0 = int(round(r * ch)) + 2
        x1 = int(round((c + 1) * cw)) - 2
        y1 = int(round((r + 1) * ch)) - 2
        cell = remove_white_bg(im.crop((x0, y0, x1, y1)))
        cells.append(cell)
        bboxes.append(get_bbox(cell))

    # Derive uniform scale from F0 so head/torso/shorts stay 1:1 locked to idle8_loop F0 (top=89, bot=352)
    abb = bboxes[0]
    a_h = abb[3] - abb[1]
    a_w = abb[2] - abb[0]
    target_h = ANCHOR_BOT - ANCHOR_TOP
    base_scale = target_h / float(a_h)
    if a_w * base_scale > CELL_W - 6:
        base_scale = (CELL_W - 6) / float(a_w)

    sheet = Image.new("RGBA", (CELL_W * COLS, CELL_H * ROWS), (0, 0, 0, 0))
    for idx, (cell, bb) in enumerate(zip(cells, bboxes)):
        if bb is None:
            continue
        crop = cell.crop(bb)
        bw, bh = crop.size
        scale = base_scale
        if bw * scale > CELL_W - 2:
            scale = (CELL_W - 2) / float(bw)
        nw = max(1, int(round(bw * scale)))
        nh = max(1, int(round(bh * scale)))
        resized = crop.resize((nw, nh), Image.Resampling.LANCZOS)
        px_x = (CELL_W - nw) // 2
        px_y = ANCHOR_BOT - nh
        px_y = max(4, min(CELL_H - nh, px_y))
        c, r = idx % COLS, idx // COLS
        sheet.paste(resized, (c * CELL_W + px_x, r * CELL_H + px_y), resized)

    out_path = os.path.join(OUT_DIR, out_name)
    sheet.save(out_path, optimize=True)
    print(f"Saved {out_name}: {sheet.size}, scale={base_scale:.3f}, F0_bbox={abb}")


if __name__ == "__main__":
    for src, out in JOBS:
        process_sheet(src, out)
