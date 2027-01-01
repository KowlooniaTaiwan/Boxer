#!/usr/bin/env python3
"""
Builds the self-contained Windowless 60fps Live2D + Dual-Mode (Mode 1 Transparent 10-Frame vs Mode 2 Full Live2D Mesh) HTML5 Demo.
Embeds all RGBA sprites cleanly as high-quality WebP data URIs into demo/index.html.
"""
import base64
import io
import json
import os
from PIL import Image

TEMPLATE_PATH = "scripts/tools/demo_live2d_template.html"
RIG_JSON_PATH = "data/live2d_rig.json"
OUT_HTML = "demo/index.html"


def img_to_webp_uri(path: str, max_dim: int = 0, quality: int = 86, force_rgb: bool = False) -> str:
    im = Image.open(path)
    im = im.convert("RGB") if force_rgb else im.convert("RGBA")
    if max_dim > 0 and max(im.size) > max_dim:
        scale = max_dim / max(im.size)
        im = im.resize((int(round(im.width * scale)), int(round(im.height * scale))), Image.LANCZOS)
    buf = io.BytesIO()
    im.save(buf, format="WEBP", quality=quality, method=6)
    b64 = base64.b64encode(buf.getvalue()).decode("ascii")
    return f"data:image/webp;base64,{b64}"


def build():
    with open(RIG_JSON_PATH, "r", encoding="utf-8") as f:
        rig_meta = json.load(f)

    sprites = {}
    # 1. Boxing Ring Backdrop & Foreground Player Gloves
    sprites["arena_bg"] = img_to_webp_uri("assets/sprites/poses_2d/arena_2d_bg.jpg", max_dim=1280, quality=84, force_rgb=True)
    sprites["player_glove_guard"] = img_to_webp_uri("assets/sprites/poses_2d/player_glove_guard.png", max_dim=320, quality=88)
    sprites["player_glove_punch"] = img_to_webp_uri("assets/sprites/poses_2d/player_glove_punch.png", max_dim=320, quality=88)
    sprites["player_glove_uppercut"] = img_to_webp_uri("assets/sprites/poses_2d/player_glove_uppercut.png", max_dim=320, quality=88)

    # 2. Pure Hand-Drawn Cel-Animation Sheets (100% Mode 1 — ZERO 2D Mesh Warping!)
    cel_sheets = {
        "idle8_loop":      ("assets/sprites/ab16_transparent/idle8_loop_sheet.png", 1024, 88),
        "idle_layers":     ("assets/sprites/ab32_transparent/idle_layers_sheet.png", 768, 92),
        "idle_breath":     ("assets/sprites/ab32_transparent/idle_breath_sheet.png", 1024, 92),
        "guard4_block":    ("assets/sprites/ab16_transparent/guard4_block_sheet.png", 1024, 86),
        "head16_hit":      ("assets/sprites/ab32_transparent/head16_hit_sheet.png", 1024, 86),
        "head_light_hit":    ("assets/sprites/ab32_transparent/head_light_hit_sheet.png", 1024, 86),
        "head_heavy_turn":   ("assets/sprites/ab32_transparent/head_heavy_turn_sheet.png", 1024, 86),
        "head_jaw_uppercut": ("assets/sprites/ab32_transparent/head_jaw_uppercut_sheet.png", 1024, 86),
        "kd16_clutch":     ("assets/sprites/ab32_transparent/kd16_clutch_sheet.png", 1408, 84),
        "kd_ab_flank":     ("assets/sprites/ab32_transparent/kd_ab_flank_sheet.png", 1024, 86),
        "kd_ab_solar":     ("assets/sprites/ab32_transparent/kd_ab_solar_sheet.png", 1024, 86),
        "kd_head_dazed":   ("assets/sprites/ab32_transparent/kd_head_dazed_sheet.png", 1024, 86),
        "kd_head_side":    ("assets/sprites/ab32_transparent/kd_head_side_sheet.png", 1024, 86),
        "kd_head_back":    ("assets/sprites/ab32_transparent/kd_head_back_sheet.png", 1024, 86),
        "getup_ground":    ("assets/sprites/ab32_transparent/getup_ground_sheet.png", 1024, 86),
        "atk_side_head":   ("assets/sprites/ab16_transparent/atk_side_head_sheet.png", 1024, 86),
        "atk_center_head": ("assets/sprites/ab16_transparent/atk_center_head_sheet.png", 1024, 86),
        "atk_side_body":   ("assets/sprites/ab16_transparent/atk_side_body_sheet.png", 1024, 86),
        "atk_center_body": ("assets/sprites/ab16_transparent/atk_center_body_sheet.png", 1024, 86),
        "counter4_strike": ("assets/sprites/ab16_transparent/counter4_strike_sheet.png", 1024, 84),
        "pose_knockdown":  ("assets/sprites/poses_2d/pose_knockdown.png", 860, 86),
    }
    for k, (p, mdim, q) in cel_sheets.items():
        if os.path.exists(p):
            sprites[k] = img_to_webp_uri(p, max_dim=mdim, quality=q)
        else:
            print(f"WARNING: missing {p}")

    # 3. All 7 Transparent Abdominal Fatigue Sheets + 3 Unguarded Abdominal Shock Sheets
    for zk in ["solar", "liver", "stomach", "navel", "lower", "spleen", "oblique"]:
        p = f"assets/sprites/ab32_transparent/ab32_{zk}_sheet.png"
        if os.path.exists(p):
            sprites[f"ab32_{zk}"] = img_to_webp_uri(p, max_dim=2048, quality=82)
        else:
            print(f"WARNING: missing {p}")
    for uk in ["center", "liver", "stomach"]:
        p = f"assets/sprites/ab32_transparent/ab_unguarded_{uk}_sheet.png"
        if os.path.exists(p):
            sprites[f"ab_unguarded_{uk}"] = img_to_webp_uri(p, max_dim=1024, quality=86)
        else:
            print(f"WARNING: missing {p}")
    for hk in ["center", "stomach"]:
        p = f"assets/sprites/ab32_transparent/ab_heavy_gag_{hk}_sheet.png"
        if os.path.exists(p):
            sprites[f"ab_heavy_gag_{hk}"] = img_to_webp_uri(p, max_dim=1024, quality=86)
        else:
            print(f"WARNING: missing {p}")
    for fk in ["liver", "spleen"]:
        p = f"assets/sprites/ab32_transparent/ab_flank_{fk}_sheet.png"
        if os.path.exists(p):
            sprites[f"ab_flank_{fk}"] = img_to_webp_uri(p, max_dim=1024, quality=86)
        else:
            print(f"WARNING: missing {p}")

    with open(TEMPLATE_PATH, "r", encoding="utf-8") as f:
        tpl = f.read()

    with open("scripts/tools/size_inspector.js", encoding="utf-8") as f:
        tpl = tpl.replace("__SIZE_INSPECTOR_JS__", f.read())

    out_html = (
        tpl.replace("__SPRITES_DATA_JSON__", json.dumps(sprites, separators=(",", ":")))
           .replace("__RIG_META_JSON__", json.dumps(rig_meta, separators=(",", ":")))
    )
    os.makedirs(os.path.dirname(OUT_HTML), exist_ok=True)
    with open(OUT_HTML, "w", encoding="utf-8") as f:
        f.write(out_html)

    size_kb = os.path.getsize(OUT_HTML) / 1024.0
    print(f"Built {OUT_HTML} (Pure 2D: {len(sprites)} sprites embedded, {size_kb:.1f} KB)")


if __name__ == "__main__":
    build()
