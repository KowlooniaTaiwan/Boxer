extends SceneTree

## Headless verification test for the True 3D Biomechanical Active-Ragdoll Human Model:
## Verifies zero-canned-pose 3D physics, multi-segment spine/ribcage/head torque response,
## 360-degree 3D volumetric soft-tissue abdomen indentation, physiological muscle-stiffness
## coupling (solar plexus flexor torque, liver delayed vagal collapse), and 3 visual modes.

var _failures: int = 0
var _arena: Arena3D = null
var _ran: bool = false

func _assert_true(cond: bool, msg: String) -> void:
	if cond:
		print("[PASS] ", msg)
	else:
		push_error("[FAIL] " + msg)
		_failures += 1

func _initialize() -> void:
	print("=== Boxer 3D Biomechanical Active-Ragdoll Verification ===")
	var scene: PackedScene = load("res://scenes/main_3d.tscn")
	_assert_true(scene != null, "main_3d.tscn loads cleanly")
	if scene == null:
		quit(1)
		return
	_arena = scene.instantiate()
	root.add_child(_arena)

func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true

	var h: BiomechHuman3D = _arena.human
	_assert_true(h != null and h.joints.size() == 14, "All 14 3D articulated skeleton joints initialized (found %d)" % (h.joints.size() if h != null else 0))

	# 1. Active Ragdoll Balance Stability (holds upright orthodox boxing stance under PD control for 1.0s)
	h.reset_body()
	for _i in range(60):
		h.step_physics(0.016)
	var rib_pos := h.get_joint_world_pos("ribcage")
	var head_pos := h.get_joint_world_pos("head")
	_assert_true(rib_pos.y > 1.15 and head_pos.y > 1.48, "Active Ragdoll maintains upright 3D boxing stance (rib.y=%.2fm, head.y=%.2fm)" % [rib_pos.y, head_pos.y])

	# 2. Pure-Physics Chin Hook (zero canned pose -> real 3D angular velocity whip, athlete stays upright!)
	h.reset_body()
	var head_hit := h.get_joint_world_pos("head") + Vector3(0.07, 0.04, 0.08)
	var rep_chin := h.apply_3d_punch(head_hit, Vector3(-11.0, 2.5, -6.5), 0.34, 0.075)
	_assert_true(float(rep_chin["head_ang_vel"]) > 8.0, "3D Chin Hook imparts real rotational whip velocity (omega=%.1f rad/s)" % rep_chin["head_ang_vel"])
	var j_head: BiomechHuman3D.BodyJoint3D = h.joints["head"]
	var peak_yaw := 0.0
	for _c in range(10):
		h.step_physics(0.016)
		peak_yaw = maxf(peak_yaw, absf(j_head.rot.y - j_head.rest_rot.y))
	_assert_true(peak_yaw > 0.25, "3D Skull rotates physically on yaw axis after hook (peak_delta_yaw=%.2f rad)" % peak_yaw)
	_assert_true(h.poise < 95.0 and h.posture_stiffness > 0.60, "Athlete absorbs single Chin Hook without instant collapse (poise=%.1f, stiff=%.2f)" % [h.poise, h.posture_stiffness])

	# 3. 3D Volumetric Soft Abdomen Solar Plexus Impact (indents soft 3D belly + flexor torque folds lumbar spine!)
	h.reset_body()
	var pel: BiomechHuman3D.BodyJoint3D = h.joints["pelvis"]
	var solar_world := pel.world_pos + pel.world_basis * Vector3(0.0, 0.23, 0.10)
	var solar_dir := -(pel.world_basis * Vector3(0.0, -0.25, 1.0)).normalized()
	var rep_solar := h.apply_3d_punch(solar_world, solar_dir * 12.5, 0.34, 0.080)
	_assert_true(bool(rep_solar["hit_abdomen"]) and rep_solar["zone"] == "solar_plexus", "3D punch hits volumetric Solar Plexus cavity")
	for _s in range(6):
		h.step_physics(0.016)
	var sink_m := h.get_max_abdomen_depth_m()
	_assert_true(sink_m > 0.025, "3D Volumetric soft abdomen indents physically inward (depth=%.3fm)" % sink_m)
	for _s2 in range(18):
		h.step_physics(0.016)
	var j_lum: BiomechHuman3D.BodyJoint3D = h.joints["lumbar_upper"]
	var j_neck: BiomechHuman3D.BodyJoint3D = h.joints["neck"]
	_assert_true(j_lum.rot.x > 0.12, "Diaphragm flexor torque physically folds 3D lumbar spine forward (pitch=%.2f rad)" % j_lum.rot.x)
	var head_counter_pitch := (j_neck.rot.x - j_neck.rest_rot.x) + (j_head.rot.x - j_head.rest_rot.x)
	_assert_true(h.gaze_lock > 0.65 and head_counter_pitch < -0.04, "Willpower cervical righting reflex lifts head against torso fold to keep eyes on opponent (gaze=%.2f, counter=%.2f rad)" % [h.gaze_lock, head_counter_pitch])

	# 4. 3D Liver Hook -> Athlete stays standing on 1st hit; Fragile / broken poise collapses under gravity!
	h.reset_body()
	h.toughness_mode = "athlete"
	var liver_world := pel.world_pos + pel.world_basis * Vector3(-0.085, 0.19, 0.075)
	var liver_dir := (pel.world_basis * Vector3(0.75, 0.20, -0.65)).normalized()
	var rep_liv := h.apply_3d_punch(liver_world, liver_dir * 13.0, 0.34, 0.080)
	_assert_true(rep_liv["zone"] == "liver" and h.liver_shock_pending, "3D Liver Hook compresses right-flank liver chamber and queues 0.38s vagal shock")
	for _l1 in range(40):
		h.step_physics(0.016)
	_assert_true((h.root_rest.y - h.root_pos.y) < 0.09, "Athlete mode resists 1-shot liver knockdown for smooth testing (drop=%.3fm)" % (h.root_rest.y - h.root_pos.y))

	h.reset_body()
	h.toughness_mode = "fragile"
	h.apply_3d_punch(liver_world, liver_dir * 13.0, 0.34, 0.080)
	for _l2 in range(52):
		h.step_physics(0.016)
	_assert_true(not h.liver_shock_pending and h.posture_stiffness < 0.55 and (h.root_rest.y - h.root_pos.y) > 0.10, "Fragile / broken-poise Liver Vagal Shock collapses Active Ragdoll under gravity (stiff=%.2f, drop=%.3fm)" % [h.posture_stiffness, h.root_rest.y - h.root_pos.y])
	_assert_true(h.willpower < 35.0 and h.gaze_lock < 0.25, "Broken willpower releases gaze-lock only when fighting spirit truly fails (will=%.1f, gaze=%.2f)" % [h.willpower, h.gaze_lock])
	h.toughness_mode = "athlete"

	# 5. View Modes: Bishoujo 3D / X-Ray Anatomy / Crash-Test Dummy
	h.set_view_mode("xray")
	_assert_true(h.view_mode == "xray", "Switched to X-Ray Anatomy 3D view mode")
	h.set_view_mode("dummy")
	_assert_true(h.view_mode == "dummy", "Switched to Crash-Test Dummy 3D view mode")
	h.set_view_mode("bishoujo")
	_assert_true(h.view_mode == "bishoujo", "Switched back to Bishoujo 3D view mode")

	if _failures == 0:
		print("=== ALL 3D BIOMECH VERIFICATION CHECKS PASSED ===")
		quit(0)
	else:
		print("=== FAILED WITH %d ERRORS ===" % _failures)
		quit(1)
	return true
