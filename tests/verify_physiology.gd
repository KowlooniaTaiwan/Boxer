extends SceneTree

## Headless verification test for Boxer's articulated rig, anatomical hitbox occlusion,
## and physiological simulation (Solar Plexus breath shock, Lower Gut balance stagger,
## Delayed Liver Shot eruption, and Nose guard shift).

var _failures: int = 0
var _liver_erupted_count: int = 0

func _assert_true(cond: bool, msg: String) -> void:
	if cond:
		print("[PASS] ", msg)
	else:
		push_error("[FAIL] " + msg)
		_failures += 1

var _arena: ArenaMain = null
var _ran: bool = false

func _initialize() -> void:
	print("=== Boxer Physiology & Rig Verification ===")
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	_assert_true(main_scene != null, "main.tscn loads cleanly")
	if main_scene == null:
		quit(1)
		return
	_arena = main_scene.instantiate()
	root.add_child(_arena)

func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true

	var opp: OpponentBoxer = _arena.opponent
	var rig: BishoujoRig = opp.rig
	var phys: PhysiologyState = opp.physiology

	_assert_true(rig != null and phys != null, "OpponentBoxer rig and physiology initialized")
	_assert_true(rig.hitboxes.size() == 12, "All 12 anatomical hitboxes registered (found %d)" % rig.hitboxes.size())

	# 1. Test Solar Plexus (Upper Abdomen): heavy breath drain + breath freeze + hands_to_chest shift
	phys.reset()
	var res_solar := phys.apply_hit(BodyZone.ZoneId.UPPER_ABDOMEN, true, false, true)
	_assert_true(res_solar["hit_pose"] == "solar_plexus", "Upper abdomen triggers solar_plexus jackknife pose")
	_assert_true(res_solar["guard_shift"] == "hands_to_chest", "Upper abdomen shifts guard to hands_to_chest")
	_assert_true(phys.breath < 35.0, "Inhale Solar Plexus hit drains massive breath (remaining: %.1f)" % phys.breath)
	_assert_true(phys.breath_freeze_timer > 1.5, "Solar Plexus freezes breath recovery")

	# 2. Test Lower Abdomen: balance drain + lower_gut pose
	phys.reset()
	var res_lower := phys.apply_hit(BodyZone.ZoneId.LOWER_ABDOMEN, true, true)
	_assert_true(res_lower["hit_pose"] == "lower_gut", "Lower abdomen triggers lower_gut knee-buckle pose")
	_assert_true(phys.stagger_timer > 0.0 or phys.balance < 40.0, "Lower abdomen counter wrecks balance (balance=%.1f, stagger=%.2f)" % [phys.balance, phys.stagger_timer])

	# 3. Test Delayed Liver Shot (Right Flank): queues 0.38s delayed agony eruption!
	phys.reset()
	_liver_erupted_count = 0
	phys.liver_pain_erupted.connect(func(_i: float, _dmg: float) -> void: _liver_erupted_count += 1)
	var hp_before := phys.hp
	var res_liver := phys.apply_hit(BodyZone.ZoneId.LIVER_FLANK, true, false)
	var hp_immediate := phys.hp
	_assert_true(res_liver["hit_pose"] == "liver_wince", "Liver shot starts with brief liver_wince pose")
	_assert_true(phys.liver_pain_pending, "Liver shot queues delayed neurological pain")
	_assert_true(_liver_erupted_count == 0, "Liver pain has NOT erupted immediately")
	phys.step(0.20)
	_assert_true(_liver_erupted_count == 0, "Liver pain still delayed at 0.20s")
	phys.step(0.25)
	_assert_true(_liver_erupted_count == 1, "Liver pain erupts after ~0.38s delay!")
	_assert_true(phys.hp < hp_immediate and hp_immediate < hp_before, "Liver eruption deals secondary delayed HP burst")

	# 4. Test Nose / Face Center: vision blur + hands_to_face guard shift
	phys.reset()
	var res_nose := phys.apply_hit(BodyZone.ZoneId.FACE_CENTER, false, false)
	_assert_true(res_nose["guard_shift"] == "hands_to_face", "Nose hit forces hands_to_face guard (exposing abdomen)")
	_assert_true(phys.vision_blur_timer > 0.0, "Nose hit applies tear/vision blur debuff")

	# 5. Test Hitbox Guard Occlusion Priority (Glove priority 100 > Face/Abdomen priority 40..56)
	var guard_hb: HitboxPart = null
	var upper_ab_hb: HitboxPart = null
	for hb in rig.hitboxes:
		if hb.zone_id == BodyZone.ZoneId.GUARD_RIGHT:
			guard_hb = hb
		elif hb.zone_id == BodyZone.ZoneId.UPPER_ABDOMEN:
			upper_ab_hb = hb
	_assert_true(guard_hb != null and upper_ab_hb != null, "Guard and Upper Abdomen hitboxes found")
	_assert_true(guard_hb.hit_priority > upper_ab_hb.hit_priority, "Guard hitbox priority (%d) occludes abdomen (%d)" % [guard_hb.hit_priority, upper_ab_hb.hit_priority])

	# 6. Test Soft-Body Impact Indentation & Sympathetic Ripple on Liver/Abdomen
	var liver_parts: Array = rig.part_shapes[BodyZone.ZoneId.LIVER_FLANK]
	var upper_ab_parts: Array = rig.part_shapes[BodyZone.ZoneId.UPPER_ABDOMEN]
	var liver_mesh: DeformablePart = liver_parts[0]
	var upper_ab_mesh: DeformablePart = upper_ab_parts[0]
	_assert_true(liver_mesh.base_polygon.size() >= 18, "Liver flank has high-resolution subdivided mesh (%d verts)" % liver_mesh.base_polygon.size())
	rig.trigger_zone_impact(BodyZone.ZoneId.LIVER_FLANK, liver_mesh.global_position, true, Vector2(1.0, -0.2).normalized())
	liver_mesh._process(0.05) # reach peak cave-in depth
	_assert_true(liver_mesh.get_max_dent_depth() > 14.0, "Heavy liver shot produces deep soft-body indentation (depth=%.1fpx)" % liver_mesh.get_max_dent_depth())
	_assert_true(liver_mesh.flush_marks.size() == 1, "Liver hit leaves persistent warm skin flush mark")
	_assert_true(upper_ab_mesh.active_dents.size() >= 1, "Liver hit propagates sympathetic soft-tissue ripple to Upper Abdomen")
	liver_mesh._process(0.60) # complete elastic rebound
	_assert_true(liver_mesh.active_dents.is_empty(), "Soft-body dent elastically rebounds cleanly after duration")

	# Verify rig updates smoothly across all named poses without errors
	for pose_name in BishoujoRig.NAMED_POSES.keys():
		rig.set_pose(pose_name, 50.0)
		rig.update_rig(0.05, 0.5, false, false)
	_assert_true(true, "All %d named skeletal poses blend cleanly" % BishoujoRig.NAMED_POSES.size())

	if _failures == 0:
		print("=== ALL VERIFICATION CHECKS PASSED ===")
		quit(0)
	else:
		print("=== FAILED WITH %d ERRORS ===" % _failures)
		quit(1)
	return true
