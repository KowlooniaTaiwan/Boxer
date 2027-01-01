#!/usr/bin/env python3
"""Build self-contained Pure 2D Dual-Camera Fighting Manga demo (demo/index.html)."""
import base64
import io
import json
import os
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SPRITES_DIR = os.path.join(ROOT, "assets", "sprites")
POSES_DIR = os.path.join(SPRITES_DIR, "poses_2d")
CATALOG_PATH = os.path.join(ROOT, "data", "poses_2d.json")
TEMPLATE_PATH = os.path.join(ROOT, "scripts", "tools", "demo_pure2d_template.html")
OUT_HTML = os.path.join(ROOT, "demo", "index.html")


def encode_webp_uri(path: str, max_w: int = None, quality: int = 84) -> str:
    im = Image.open(path)
    if im.mode not in ("RGB", "RGBA"):
        im = im.convert("RGBA")
    if max_w and im.width > max_w:
        nh = int(round(im.height * (max_w / im.width)))
        im = im.resize((max_w, nh), Image.Resampling.LANCZOS)
    buf = io.BytesIO()
    im.save(buf, format="WEBP", quality=quality, method=4)
    b64 = base64.b64encode(buf.getvalue()).decode("ascii")
    return f"data:image/webp;base64,{b64}"


def main():
    with open(CATALOG_PATH, "r", encoding="utf-8") as f:
        catalog = json.load(f)

    sprites_data = {}

    # 1. Arena backdrop (16:9)
    bg_path = os.path.join(POSES_DIR, "arena_2d_bg.jpg")
    sprites_data["arena_bg"] = encode_webp_uri(bg_path, max_w=1280, quality=82)

    # 2. All 12 cohesive mid-shot 2D poses + Hand-Drawn 2D Anime Foreground Player Gloves!
    for pose_key, cfg in catalog["poses"].items():
        p = os.path.join(ROOT, cfg["sprite"])
        sprites_data[pose_key] = encode_webp_uri(p, max_w=560, quality=84)
    for g_key, g_file in [("player_glove_guard", "player_glove_guard.png"), ("player_glove_punch", "player_glove_punch.png")]:
        gp = os.path.join(POSES_DIR, g_file)
        if os.path.exists(gp):
            sprites_data[g_key] = encode_webp_uri(gp, max_w=260, quality=86)

    # 2b. All 7 Abdominal 10-Frame Pixiv Ugoira Sprite Sheets (5x2 gridless = 70 frames!)
    ab10 = catalog.get("ab10_animations", {}).get("zones", {})
    for z_name, z_cfg in ab10.items():
        p = os.path.join(ROOT, z_cfg["sheet"])
        if os.path.exists(p):
            sprites_data[z_cfg["key"]] = encode_webp_uri(p, max_w=1360, quality=82)
        else:
            print(f"[WARN] Missing 10-frame sheet: {p}")

    # 3. Close-up Manga Cut-In sprites (all existing hand-drawn 2D impact & face art!)
    closeup_map = {
        "closeup_body": "sakura_body.png",
        "torso_solar_f1": "sakura_torso_solar_f1.png",
        "torso_solar_f2": "sakura_torso_solar_f2.png",
        "torso_liver_f1": "sakura_torso_liver_f1.png",
        "torso_liver_f2": "sakura_torso_liver_f2.png",
        "torso_stomach_f1": "sakura_torso_stomach_f1.png",
        "torso_stomach_f2": "sakura_torso_stomach_f2.png",
        "torso_lower_f1": "sakura_torso_lower_f1.png",
        "torso_lower_f2": "sakura_torso_lower_f2.png",
        "torso_navel_f2": "sakura_torso_navel_f2.png",
        "torso_spleen_f2": "sakura_torso_spleen_f2.png",
        "torso_oblique_f2": "sakura_torso_oblique_f2.png",
        "torso_sternum": "sakura_torso_sternum.png",
        "torso_chest_r": "sakura_torso_chest_r.png",
        "torso_chest_l": "sakura_torso_chest_l.png",
        "lean_exhale": "sakura_lean_exhale.png",
        "lean_gag": "sakura_lean_gag.png",
        "lean_wince": "sakura_lean_wince.png",
        "head_up": "sakura_head_up.png",
        "head_turn_left": "sakura_head_turn_left.png",
        "head_turn_right": "sakura_head_turn_right.png",
        "face_winded": "sakura_face_winded.png",
        "face_teary": "sakura_face_teary.png",
        "face_agony": "sakura_face_agony.png",
        "face_dizzy": "sakura_face_dizzy.png",
        "face_ab_grit": "sakura_face_ab_grit.png",
        "face_ab_gasp": "sakura_face_ab_gasp.png",
        "face_ab_nausea": "sakura_face_ab_nausea.png",
        "face_ab_shock": "sakura_face_ab_shock.png",
        "face_ab_exhale_burst": "sakura_face_ab_exhale_burst.png",
        "face_ab_wheeze_lock": "sakura_face_ab_wheeze_lock.png",
        "face_ab_hollow_gasp": "sakura_face_ab_hollow_gasp.png",
        "face_ab_gag_heave": "sakura_face_ab_gag_heave.png",
    }

    for key, fname in closeup_map.items():
        fpath = os.path.join(SPRITES_DIR, fname)
        if os.path.exists(fpath):
            mw = 432 if key == "closeup_body" else (380 if key.startswith(("torso_", "lean_", "head_")) else 240)
            sprites_data[key] = encode_webp_uri(fpath, max_w=mw, quality=82)
        else:
            print(f"[WARN] Missing sprite: {fpath}")

    with open(TEMPLATE_PATH, "r", encoding="utf-8") as f:
        html = f.read()

    html = html.replace("__SPRITES_DATA_JSON__", json.dumps(sprites_data, separators=(",", ":")))
    html = html.replace("__POSE_CATALOG_JSON__", json.dumps(catalog, separators=(",", ":")))

    with open(OUT_HTML, "w", encoding="utf-8") as f:
        f.write(html)

    size_kb = os.path.getsize(OUT_HTML) / 1024.0
    print(f"Built {OUT_HTML} ({len(sprites_data)} sprites embedded, {size_kb:.1f} KB)")


if __name__ == "__main__":
    main()
