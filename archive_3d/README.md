# 3D & 2.5D Legacy Archive (`archive_3d/`)

本資料夾封存了 Boxer 專案早期實驗的 3D / 2.5D 網格變形相關檔案（包含 `.gdignore`，Godot 4 編輯器會自動忽略此目錄）：

- `demo/index_3d.html` — WebGL VRM/GLB 3D 主動布娃娃實驗版
- `scenes/main_3d.tscn`, `scripts/biomech3d/`, `tests/verify_biomech_3d.gd` — Godot 3D 骨架原型
- `assets/models/sakura_boxer_vrm.glb`, `assets/textures3d/` — 3D VRM 模型與貼圖
- `scripts/rig/shadow_ragdoll_bridge.gd`, `soft_body_physics.gd`, `deformable_arm.gd`, `deformable_part.gd`, `skinned_torso.gd`, `shaders/live2d_body_dent.gdshader` — 舊版 2.5D WebGL/Live2D 網格變形與隱藏 3D 骨架驅動層

專案主線已全面升級為 **純 2D 雙鏡位格鬥漫畫架構（方案 B）**，請參考 `data/poses_2d.json`、`demo/index.html` 與 `scripts/rig/bishoujo_rig.gd`。
