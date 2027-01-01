#!/usr/bin/env python3
"""
Surgical Chroma-Key + Green-Despill + Auto-Alignment Pipeline for Live2D Sakura & 7x10 Transparent Sakuga Sheets.
Outputs clean RGBA assets into assets/sprites/live2d/ and assets/sprites/ab10_transparent/, plus anchor JSON data/live2d_rig.json.
"""
import json
import math
import os
from collections import deque
from PIL import Image, ImageDraw, ImageFilter

ART_DIR = "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/120436a6-c1b0-48fa-9258-cecf889a3249"
OUT_L2D = "assets/sprites/live2d"
OUT_AB10 = "assets/sprites/ab10_transparent"
os.makedirs(OUT_L2D, exist_ok=True)
os.makedirs(OUT_AB10, exist_ok=True)

SOURCES = {
    "base": os.path.join(ART_DIR, "live2d_sakura_base_1798694994558.jpg"),
    "arms": os.path.join(ART_DIR, "live2d_sakura_arms_1798695023375.jpg"),
    "faces": os.path.join(ART_DIR, "live2d_sakura_faces_1798695091634.jpg"),
    "ab10_solar": os.path.join(ART_DIR, "ab10_tr_solar_1798695098859.jpg"),
    "ab10_liver": os.path.join(ART_DIR, "ab10_tr_liver_1798695097650.jpg"),
    "ab10_stomach": os.path.join(ART_DIR, "ab10_tr_stomach_1798695101771.jpg"),
    "ab10_navel": os.path.join(ART_DIR, "ab10_tr_navel_1798695182705.jpg"),
    "ab10_lower": os.path.join(ART_DIR, "ab10_tr_lower_1798695179594.jpg"),
    "ab10_spleen": os.path.join(ART_DIR, "ab10_tr_spleen_1798695186031.jpg"),
    "ab10_oblique": os.path.join(ART_DIR, "ab10_tr_oblique_1798695187013.jpg"),
}


def chroma_key_green(im: Image.Image, keep_largest_cc: bool = False, min_cc_ratio: float = 0.04) -> Image.Image:
    """High-precision green chroma key + edge green-spill suppression (zero green halo!)."""
    rgb = im.convert("RGB")
    w, h = rgb.size
    px = rgb.load()
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    opx = out.load()

    # Pass 1: Continuous alpha matte from green excess (g - max(r, b))
    for y in range(h):
        for x in range(w):
            r, g, b = px[x, y]
            rb_max = r if r > b else b
            green_ex = g - rb_max
            # Strong pure chroma green (#00FF00) has green_ex > 150
            if green_ex > 46 and g > 85:
                # Fully background or soft edge transition
                if green_ex >= 88:
                    continue
                # Smooth anti-aliased edge ramp (46..88)
                t = (88 - green_ex) / 42.0
                a = int(max(0, min(255, t * 255)))
                # Aggressive green despill on semi-transparent boundary pixels
                g_clean = min(g, int((r + b) * 0.48))
                opx[x, y] = (r, g_clean, b, a)
            else:
                # Foreground pixel — still apply mild green despill if noticeable green bounce exists
                if green_ex > 18 and g > 65:
                    g_clean = min(g, rb_max + 8)
                    opx[x, y] = (r, g_clean, b, 255)
                else:
                    opx[x, y] = (r, g, b, 255)

    # Pass 2: Erode 1px outer green-contaminated rim slightly & despill immediate boundary
    alpha = out.split()[3]
    eroded = alpha.filter(ImageFilter.MinFilter(3))
    epx = eroded.load()
    apx = alpha.load()
    for y in range(h):
        for x in range(w):
            a = apx[x, y]
            if a == 0:
                continue
            if epx[x, y] < 200:
                r, g, b, _ = opx[x, y]
                rb_max = r if r > b else b
                if g > rb_max + 6:
                    g = min(g, int((r + b) * 0.46) + 4)
                # Slightly tighten soft fringe
                a2 = int(a * 0.88) if a < 220 else a
                if a2 < 24:
                    opx[x, y] = (0, 0, 0, 0)
                else:
                    opx[x, y] = (r, g, b, a2)

    if keep_largest_cc:
        # Remove tiny detached specks or neighbor-cell glove edge clips via BFS connected components
        visited = bytearray(w * h)
        comps = []
        for y in range(h):
            row_off = y * w
            for x in range(w):
                idx = row_off + x
                if visited[idx] or opx[x, y][3] < 40:
                    continue
                q = deque([(x, y)])
                visited[idx] = 1
                pts = []
                while q:
                    cx, cy = q.popleft()
                    pts.append((cx, cy))
                    for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
                        if 0 <= nx < w and 0 <= ny < h:
                            nidx = ny * w + nx
                            if not visited[nidx] and opx[nx, ny][3] >= 40:
                                visited[nidx] = 1
                                q.append((nx, ny))
                comps.append(pts)
        if comps:
            comps.sort(key=len, reverse=True)
            main_len = len(comps[0])
            for pts in comps[1:]:
                # Keep secondary components only if they are reasonably large AND not touching far left/right cell border
                xs = [p[0] for p in pts]
                touches_lr = (min(xs) <= 2) or (max(xs) >= w - 3)
                if len(pts) < main_len * min_cc_ratio or (touches_lr and len(pts) < main_len * 0.18):
                    for px_x, px_y in pts:
                        opx[px_x, px_y] = (0, 0, 0, 0)

    return out


def find_bbox(im: Image.Image, thresh: int = 32):
    w, h = im.size
    px = im.load()
    x0, y0, x1, y1 = w, h, -1, -1
    for y in range(h):
        for x in range(w):
            if px[x, y][3] >= thresh:
                if x < x0: x0 = x
                if y < y0: y0 = y
                if x > x1: x1 = x
                if y > y1: y1 = y
    if x1 < 0:
        return (0, 0, w, h)
    return (x0, y0, x1 + 1, y1 + 1)


def process_live2d_parts():
    print("Processing Live2D base body, twintails, arms, and faces...")
    base_raw = Image.open(SOURCES["base"])
    base_rgba = chroma_key_green(base_raw, keep_largest_cc=True)
    bw, bh = base_rgba.size
    print(f"Base size: {bw}x{bh}")

    # Save full reference transparent base (with A-pose arms intact for debugging)
    base_rgba.save(os.path.join(OUT_L2D, "sakura_base_full.png"))

    # 1. Extract Left & Right Twintails cleanly (behind gold ribbons!)
    # In live2d_sakura_base (3:4 portrait):
    # Head center is ~x=0.50, y=0.20; gold ribbons sit around (0.37, 0.11) and (0.63, 0.11)
    # Left twintail sits at x < 0.375, y < 0.39; Right twintail sits at x > 0.625, y < 0.39
    # Wait: let's inspect exact horizontal bands of torso vs arms vs twintails!
    px = base_rgba.load()

    # Build clean masks for:
    # - twintail_left: outer left hair mass (x < 0.382*bw, y < 0.39*bh) separated cleanly along the ribbon tie line
    # - twintail_right: outer right hair mass (x > 0.618*bw, y < 0.39*bh)
    # - torso_body: central head + neck + shoulders + sports bra + abdomen + shorts (trimming bare A-pose arms cleanly outside the shoulder deltoid curve!)
    tw_l = Image.new("RGBA", (bw, bh), (0, 0, 0, 0))
    tw_r = Image.new("RGBA", (bw, bh), (0, 0, 0, 0))
    torso = Image.new("RGBA", (bw, bh), (0, 0, 0, 0))
    tl_px, tr_px, to_px = tw_l.load(), tw_r.load(), torso.load()

    # Smooth elliptical shoulder-cut curves for trimming the bare A-pose arms away from torso cleanly!
    # Look at live2d_sakura_base:
    # Shoulder outer edges start at ~y=0.355 (x=0.315..0.685), armpit crease is at ~(0.352, 0.445) & (0.648, 0.445)
    # Below y=0.45, torso & shorts stay well inside x in [0.255..0.745], while bare hanging arms angle outward!
    # Let's trace exact arm-vs-torso gap below armpit: between torso waist and inner arm there is PURE TRANSPARENT SPACE!
    # So we can cut diagonally across the deltoid at shoulder joint (just outside the sports bra strap!) AND let connected-components remove the detached outer arms!
    cut_y_top = int(bh * 0.345)
    cut_y_bot = int(bh * 0.475)

    for y in range(bh):
        yn = y / bh
        for x in range(bw):
            c = px[x, y]
            if c[3] == 0:
                continue
            xn = x / bw

            # Clean twintail separation strictly behind the gold ribbon knots (ribbons stay crisp on head!)
            is_tw_l = (yn < 0.385) and (xn < 0.356 - max(0.0, (yn - 0.13) * 0.06))
            is_tw_r = (yn < 0.385) and (xn > 0.644 + max(0.0, (yn - 0.13) * 0.06))

            if is_tw_l:
                tl_px[x, y] = c
                if xn > 0.332:
                    to_px[x, y] = c
                continue
            if is_tw_r:
                tr_px[x, y] = c
                if xn < 0.668:
                    to_px[x, y] = c
                continue

            # Smooth continuous anatomical torso envelope (trims bare A-pose arms cleanly right along outer bra-strap / armpit / rib contour!)
            in_arm = False
            if yn >= 0.315:
                if yn < 0.445:
                    # Smooth shoulder slope from collar (0.345 at y=0.315) to armpit (0.356 at y=0.445)
                    t = (yn - 0.315) / (0.445 - 0.315)
                    lx_lim = 0.342 + 0.015 * math.sin(t * math.pi * 0.5)
                elif yn < 0.585:
                    # Smooth ribcage side edge cleanly inside the inner arm gap (0.357 -> 0.335)
                    t = (yn - 0.445) / (0.585 - 0.445)
                    lx_lim = 0.357 - 0.020 * t
                elif yn < 0.680:
                    # Waist into gold waistband flare (0.337 -> 0.285)
                    t = (yn - 0.585) / (0.680 - 0.585)
                    lx_lim = 0.337 - 0.052 * t
                else:
                    # Boxing shorts & upper thighs (cleanly inside hanging forearm gap!)
                    lx_lim = 0.242
                rx_lim = 1.0 - lx_lim
                if xn < lx_lim or xn > rx_lim:
                    in_arm = True

            if not in_arm:
                to_px[x, y] = c

    # Custom alpha-only largest-CC cleanup on torso so we don't re-run green key
    def keep_main_alpha_cc(im_rgba: Image.Image, min_ratio: float = 0.03) -> Image.Image:
        w2, h2 = im_rgba.size
        p2 = im_rgba.load()
        vis = bytearray(w2 * h2)
        comps = []
        for yy in range(h2):
            off = yy * w2
            for xx in range(w2):
                idx = off + xx
                if vis[idx] or p2[xx, yy][3] < 32:
                    continue
                q = deque([(xx, yy)])
                vis[idx] = 1
                pts = []
                while q:
                    cx, cy = q.popleft()
                    pts.append((cx, cy))
                    for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
                        if 0 <= nx < w2 and 0 <= ny < h2:
                            nidx = ny * w2 + nx
                            if not vis[nidx] and p2[nx, ny][3] >= 32:
                                vis[nidx] = 1
                                q.append((nx, ny))
                comps.append(pts)
        if comps:
            comps.sort(key=len, reverse=True)
            best = len(comps[0])
            for pts in comps[1:]:
                if len(pts) < best * min_ratio:
                    for cx, cy in pts:
                        p2[cx, cy] = (0, 0, 0, 0)
        return im_rgba

    torso = keep_main_alpha_cc(torso, 0.02)
    tw_l = keep_main_alpha_cc(tw_l, 0.05)
    tw_r = keep_main_alpha_cc(tw_r, 0.05)

    # Crop twintails tightly and record exact normalized pivot coordinates relative to torso canvas!
    tl_bb = find_bbox(tw_l)
    tr_bb = find_bbox(tw_r)
    tw_l_crop = tw_l.crop(tl_bb)
    tw_r_crop = tw_r.crop(tr_bb)

    torso.save(os.path.join(OUT_L2D, "sakura_torso_body.png"))
    tw_l_crop.save(os.path.join(OUT_L2D, "sakura_twintail_l.png"))
    tw_r_crop.save(os.path.join(OUT_L2D, "sakura_twintail_r.png"))

    # 2. Extract Left & Right Boxing Arms from live2d_sakura_arms
    arms_raw = Image.open(SOURCES["arms"])
    arms_rgba = chroma_key_green(arms_raw, keep_largest_cc=False)
    aw, ah = arms_rgba.size
    arm_vl = keep_main_alpha_cc(arms_rgba.crop((0, 0, aw // 2, ah)), 0.05)
    arm_vr = keep_main_alpha_cc(arms_rgba.crop((aw // 2, 0, aw, ah)), 0.05)
    arm_vl = arm_vl.crop(find_bbox(arm_vl))
    arm_vr = arm_vr.crop(find_bbox(arm_vr))
    arm_vl.save(os.path.join(OUT_L2D, "sakura_arm_rear.png"))  # viewer-left (her right arm)
    arm_vr.save(os.path.join(OUT_L2D, "sakura_arm_lead.png"))  # viewer-right (her left arm)
    print(f"Arms extracted: rear={arm_vl.size}, lead={arm_vr.size}")

    # 3. Extract 4 Facial Expression Overlays from live2d_sakura_faces (2x2)
    faces_raw = Image.open(SOURCES["faces"])
    fw_all, fh_all = faces_raw.size
    qx, qy = fw_all // 2, fh_all // 2
    quad_names = [
        ("face_shock", 0, 0),
        ("face_agony", 1, 0),
        ("face_teary", 0, 1),
        ("face_retch", 1, 1),
    ]
    for name, cx_i, cy_i in quad_names:
        quad = faces_raw.crop((cx_i * qx, cy_i * qy, (cx_i + 1) * qx, (cy_i + 1) * qy))
        q_rgba = chroma_key_green(quad, keep_largest_cc=True)
        qw, qh = q_rgba.size
        mask = Image.new("L", (qw, qh), 0)
        md = ImageDraw.Draw(mask)
        md.ellipse(
            [int(qw * 0.28), int(qh * 0.36), int(qw * 0.72), int(qh * 0.80)],
            fill=255,
        )
        mask = mask.filter(ImageFilter.GaussianBlur(radius=max(6, int(qw * 0.025))))
        r_ch, g_ch, b_ch, a_ch = q_rgba.split()
        a_px, m_px = a_ch.load(), mask.load()
        for yy in range(qh):
            for xx in range(qw):
                a_px[xx, yy] = (a_px[xx, yy] * m_px[xx, yy]) // 255
        q_face = Image.merge("RGBA", (r_ch, g_ch, b_ch, a_ch))
        face_crop = q_face.crop((int(qw * 0.24), int(qh * 0.32), int(qw * 0.76), int(qh * 0.84)))
        face_crop.save(os.path.join(OUT_L2D, f"sakura_{name}.png"))
    print("4 feathered Live2D facial overlays extracted!")

    rig_meta = {
        "base_size": [bw, bh],
        "twintail_l": {
            "bbox": list(tl_bb),
            "norm_box": [tl_bb[0] / bw, tl_bb[1] / bh, (tl_bb[2] - tl_bb[0]) / bw, (tl_bb[3] - tl_bb[1]) / bh],
            "pivot_norm": [0.355, 0.118],
        },
        "twintail_r": {
            "bbox": list(tr_bb),
            "norm_box": [tr_bb[0] / bw, tr_bb[1] / bh, (tr_bb[2] - tr_bb[0]) / bw, (tr_bb[3] - tr_bb[1]) / bh],
            "pivot_norm": [0.645, 0.118],
        },
        "face_overlay_norm": [0.378, 0.155, 0.244, 0.184],
        "eyes_norm": {
            "left": [0.445, 0.228],
            "right": [0.555, 0.228],
            "iris_r_norm": 0.021,
        },
        "shoulders_norm": {
            "rear": [0.365, 0.388],
            "lead": [0.635, 0.388],
        },
        "arm_rear_pivot": [0.22, 0.28],
        "arm_lead_pivot": [0.24, 0.22],
        "arm_rear_scale": 0.335,
        "arm_lead_scale": 0.365,
    }
    return rig_meta, base_rgba


def process_transparent_ab10_sheets():
    """Slice, chroma-key, despill, and auto-align all 7 transparent 10-frame Pixiv sakuga sheets!"""
    zone_keys = ["solar", "liver", "stomach", "navel", "lower", "spleen", "oblique"]
    cell_w, cell_h = 272, 376
    cols, rows = 5, 2
    sheets_meta = {}

    for zk in zone_keys:
        src = SOURCES[f"ab10_{zk}"]
        im = Image.open(src).convert("RGB")
        sw, sh = im.size
        cw = sw / cols
        ch = sh / rows

        sheet_out = Image.new("RGBA", (cell_w * cols, cell_h * rows), (0, 0, 0, 0))
        for idx in range(10):
            r = idx // cols
            c = idx % cols
            # Inset 2px from cell boundary to avoid bleeding neighbor pixels
            x0 = int(round(c * cw)) + 2
            y0 = int(round(r * ch)) + 2
            x1 = int(round((c + 1) * cw)) - 2
            y1 = int(round((r + 1) * ch)) - 2
            raw_cell = im.crop((x0, y0, x1, y1))
            clean_cell = chroma_key_green(raw_cell, keep_largest_cc=True, min_cc_ratio=0.05)

            # Auto-align by bottom anchor & horizontal center-of-mass of lower torso/shorts!
            bb = find_bbox(clean_cell, thresh=40)
            bw_c = bb[2] - bb[0]
            bh_c = bb[3] - bb[1]
            # Scale proportionally so figure height fills ~96% of cell_h (consistent across all 70 frames!)
            # Except crouch frames (F4-F6) where she bends down: preserve natural crouch height by scaling via width/fixed factor!
            # Since the generator already drew consistent camera scale in all 10 cells of the 16:9 sheet,
            # use a FIXED uniform scale from cell height -> cell_h, and only gently re-center X by lower-body centroid & anchor bottom edge!
            scale = min(cell_w / max(1, raw_cell.width), cell_h / max(1, raw_cell.height))
            nw = int(round(raw_cell.width * scale))
            nh = int(round(raw_cell.height * scale))
            resized = clean_cell.resize((nw, nh), Image.LANCZOS)

            # Measure bottom-most opaque row & horizontal centroid in bottom 30% (hips/shorts anchor!)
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

            # Anchor hip_cx to cell_w*0.5 and bot_y to cell_h-1 (seamless floor/bottom-edge lock!)
            ox = int(round(cell_w * 0.5 - hip_cx))
            oy = (cell_h - 1) - bot_y
            # Clamp shift gently so extreme leans stay in-frame
            ox = max(-24, min(24, ox))
            oy = max(-10, min(28, oy))

            cell_canvas = Image.new("RGBA", (cell_w, cell_h), (0, 0, 0, 0))
            cell_canvas.alpha_composite(resized, (ox, oy))
            sheet_out.paste(cell_canvas, (c * cell_w, r * cell_h))

        out_path = os.path.join(OUT_AB10, f"ab10_tr_{zk}_sheet.png")
        sheet_out.save(out_path)
        sheets_meta[zk] = out_path
        print(f"Saved transparent 10-frame sheet: {out_path} ({sheet_out.size})")
    return sheets_meta


def make_qa_preview(rig_meta):
    """Compose a quick QA preview on arena_2d_bg.jpg so we can visually inspect joints, face alignment, and transparent ab10 cutout!"""
    bg = Image.open("assets/sprites/poses_2d/arena_2d_bg.jpg").convert("RGBA").resize((1280, 720), Image.LANCZOS)
    torso = Image.open(os.path.join(OUT_L2D, "sakura_torso_body.png")).convert("RGBA")
    tw_l = Image.open(os.path.join(OUT_L2D, "sakura_twintail_l.png")).convert("RGBA")
    tw_r = Image.open(os.path.join(OUT_L2D, "sakura_twintail_r.png")).convert("RGBA")
    arm_rear = Image.open(os.path.join(OUT_L2D, "sakura_arm_rear.png")).convert("RGBA")
    arm_lead = Image.open(os.path.join(OUT_L2D, "sakura_arm_lead.png")).convert("RGBA")
    face_agony = Image.open(os.path.join(OUT_L2D, "sakura_face_agony.png")).convert("RGBA")
    solar_sheet = Image.open(os.path.join(OUT_AB10, "ab10_tr_solar_sheet.png")).convert("RGBA")

    # Left half: Assembled Live2D Sakura (standing idle with arms attached)
    # Right half: Transparent ab10_tr_solar F03 composited directly on the ring (ZERO window!)
    scale = 720 / torso.height * 1.06
    dw, dh = int(torso.width * scale), int(torso.height * scale)
    cx1 = 380
    top_y = 720 - dh + 30

    # Draw twintails behind torso
    tl_n = rig_meta["twintail_l"]["norm_box"]
    tr_n = rig_meta["twintail_r"]["norm_box"]
    bg.alpha_composite(
        tw_l.resize((int(tl_n[2] * dw), int(tl_n[3] * dh)), Image.LANCZOS),
        (int(cx1 - dw * 0.5 + tl_n[0] * dw), int(top_y + tl_n[1] * dh)),
    )
    bg.alpha_composite(
        tw_r.resize((int(tr_n[2] * dw), int(tr_n[3] * dh)), Image.LANCZOS),
        (int(cx1 - dw * 0.5 + tr_n[0] * dw), int(top_y + tr_n[1] * dh)),
    )
    bg.alpha_composite(torso.resize((dw, dh), Image.LANCZOS), (int(cx1 - dw * 0.5), top_y))

    # Draw rear arm (viewer-left) & lead arm (viewer-right) at tuned shoulder pivots
    ar_w = int(dw * rig_meta.get("arm_rear_scale", 0.335))
    ar_h = int(ar_w * arm_rear.height / arm_rear.width)
    al_w = int(dw * rig_meta.get("arm_lead_scale", 0.365))
    al_h = int(al_w * arm_lead.height / arm_lead.width)
    sh_r = rig_meta["shoulders_norm"]["rear"]
    sh_l = rig_meta["shoulders_norm"]["lead"]
    pr = rig_meta["arm_rear_pivot"]
    pl = rig_meta["arm_lead_pivot"]
    bg.alpha_composite(
        arm_rear.resize((ar_w, ar_h), Image.LANCZOS),
        (int(cx1 - dw * 0.5 + sh_r[0] * dw - ar_w * pr[0]), int(top_y + sh_r[1] * dh - ar_h * pr[1])),
    )
    bg.alpha_composite(
        arm_lead.resize((al_w, al_h), Image.LANCZOS),
        (int(cx1 - dw * 0.5 + sh_l[0] * dw - al_w * pl[0]), int(top_y + sh_l[1] * dh - al_h * pl[1])),
    )

    # Right side: Transparent ab10_tr_solar F03 (col 2, row 0) directly in the ring — NO WINDOW!
    f03 = solar_sheet.crop((2 * 272, 0, 3 * 272, 376))
    f_h = 700
    f_w = int(f_h * 272 / 376)
    bg.alpha_composite(f03.resize((f_w, f_h), Image.LANCZOS), (900 - f_w // 2, 720 - f_h))

    # Overlay face_agony to verify seamless alignment
    f_norm = rig_meta["face_overlay_norm"]
    bg.alpha_composite(
        face_agony.resize((int(f_norm[2] * dw), int(f_norm[3] * dh)), Image.LANCZOS),
        (int(cx1 - dw * 0.5 + f_norm[0] * dw), int(top_y + f_norm[1] * dh)),
    )

    os.makedirs(os.path.join(ART_DIR, "scratch"), exist_ok=True)
    preview_path = os.path.join(ART_DIR, "scratch", "live2d_and_tr10_preview.png")
    bg.convert("RGB").save(preview_path)
    print(f"QA composite preview saved: {preview_path}")
    return preview_path


if __name__ == "__main__":
    import sys
    rig_meta, _ = process_live2d_parts()
    if "--live2d-only" in sys.argv:
        sheets_meta = {zk: os.path.join(OUT_AB10, f"ab10_tr_{zk}_sheet.png") for zk in ["solar", "liver", "stomach", "navel", "lower", "spleen", "oblique"]}
    else:
        sheets_meta = process_transparent_ab10_sheets()
    rig_meta["ab10_transparent_sheets"] = sheets_meta
    with open("data/live2d_rig.json", "w", encoding="utf-8") as f:
        json.dump(rig_meta, f, indent=2, ensure_ascii=False)
    print("Saved data/live2d_rig.json")
    make_qa_preview(rig_meta)
