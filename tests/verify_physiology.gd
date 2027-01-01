extends SceneTree

## Headless verification test for Boxer's Pure 2D Dual-Camera Rig (Plan B),
## Pose-Mapped 18-zone anatomical hitboxes, Manga Close-Up Cut-In system,
## and full physiological simulation.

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
	print("=== Boxer Pure 2D (Plan B) Physiology & Rig Verification ===")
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
	_assert_true(rig.pose_catalog.size() == 12, "All 12 cohesive Pure 2D mid-shot poses loaded from data/poses_2d.json (found %d)" % rig.pose_catalog.size())
	_assert_true(rig.hitboxes.size() == 18, "All 18 anatomical hitboxes registered (found %d)" % rig.hitboxes.size())

	# 1. Solar Plexus (Upper Abdomen): heavy breath drain + breath freeze + hands_to_chest shift
	phys.reset()
	var res_solar := phys.apply_hit(BodyZone.ZoneId.UPPER_ABDOMEN, true, false, true)
	_assert_true(res_solar["hit_pose"] == "solar_plexus", "Upper abdomen triggers solar_plexus pose")
	_assert_true(res_solar["guard_shift"] == "hands_to_chest", "Upper abdomen shifts guard to hands_to_chest")
	_assert_true(phys.breath < 35.0, "Inhale Solar Plexus hit drains massive breath (remaining: %.1f)" % phys.breath)
	_assert_true(phys.breath_freeze_timer > 1.5, "Solar Plexus freezes breath recovery")

	# 2. Lower Abdomen: balance drain + lower_gut pose
	phys.reset()
	var res_lower := phys.apply_hit(BodyZone.ZoneId.LOWER_ABDOMEN, true, true)
	_assert_true(res_lower["hit_pose"] == "lower_gut", "Lower abdomen triggers lower_gut knee-buckle pose")
	_assert_true(phys.stagger_timer > 0.0 or phys.balance < 40.0, "Lower abdomen counter wrecks balance")

	# 3. Delayed Liver Shot (Right Flank): queues 0.38s delayed agony eruption!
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

	# 4. Nose / Face Center: vision blur + hands_to_face guard shift
	phys.reset()
	var res_nose := phys.apply_hit(BodyZone.ZoneId.FACE_CENTER, false, false)
	_assert_true(res_nose["guard_shift"] == "hands_to_face", "Nose hit forces hands_to_face guard (exposing abdomen)")
	_assert_true(phys.vision_blur_timer > 0.0, "Nose hit applies tear/vision blur debuff")

	# 5. Pure 2D Pose-Mapped Hitbox Occlusion across ALL poses (Guard priority > Body priority)
	rig.set_pose("guard_high")
	rig.update_rig(0.016, 0.5, false, false)
	var hb_gr: HitboxPart = rig._zone_hb_map[BodyZone.ZoneId.GUARD_RIGHT]
	var hb_ab: HitboxPart = rig._zone_hb_map[BodyZone.ZoneId.UPPER_ABDOMEN]
	_assert_true(hb_gr.hit_priority > hb_ab.hit_priority, "Guard hitbox priority (%d) occludes body (%d)" % [hb_gr.hit_priority, hb_ab.hit_priority])

	# Verify every logical pose maps cleanly to a valid keyframe in poses_2d.json
	var all_poses_valid := true
	for lp in BishoujoRig.POSE_TO_KEYFRAME.keys():
		rig.set_pose(lp)
		rig.update_rig(0.016, 0.5, false, false)
		if not rig.pose_catalog.has(rig.active_keyframe):
			all_poses_valid = false
	_assert_true(all_poses_valid, "All %d logical poses resolve cleanly to Pure 2D keyframes" % BishoujoRig.POSE_TO_KEYFRAME.size())

	# 6. Camera 2: All 7 Abdominal Zones 10-Frame Pixiv Ugoira Cut-In Verification!
	rig.clear_all_dents()
	var ab7_zones := [
		BodyZone.ZoneId.UPPER_ABDOMEN, BodyZone.ZoneId.NAVEL_CENTER, BodyZone.ZoneId.STOMACH,
		BodyZone.ZoneId.LOWER_ABDOMEN, BodyZone.ZoneId.LIVER_FLANK, BodyZone.ZoneId.SPLEEN_FLANK, BodyZone.ZoneId.OBLIQUE_LOW,
	]
	var ab7_ok := true
	for zid in ab7_zones:
		rig.trigger_zone_impact(zid, Vector2.ZERO, true, Vector2(0.0, -0.5))
		if not rig.cutin_active or not rig.cutin_sheet_key.begins_with("ab10_"):
			ab7_ok = false
	_assert_true(ab7_ok and rig.ab10_catalog.get("zones", {}).size() == 7, "All 7 abdominal zones route cleanly to 10-frame Pixiv Ugoira sheets")
	rig.trigger_zone_impact(BodyZone.ZoneId.LIVER_FLANK, Vector2.ZERO, true, Vector2(1.0, -0.2))
	_assert_true(rig.cutin_sheet_key == "ab10_liver" and rig.get_cutin_frame() == 0, "Liver hit starts 10-frame sequence at F01 (idx=0)")
	rig.update_rig(0.04, 0.5, false, false)
	rig.cutin_timer = 0.35
	_assert_true(rig.get_cutin_frame() >= 3 and rig.get_cutin_frame() <= 5, "10-frame sequence advances smoothly into climax frames (idx=%d)" % rig.get_cutin_frame())
	rig.cutin_timer = 1.25
	rig.update_rig(0.04, 0.5, false, false)
	_assert_true(not rig.cutin_active, "10-frame Pixiv Cut-In finishes cleanly after all 10 frames")

	# 7. Smooth Penetration Slow-Mo / Hitstop Controller
	var hs: HitstopController = _arena.hitstop
	hs.reset()
	hs.trigger("heavy_body")
	_assert_true(hs.is_frozen(), "Heavy body punch activates smooth penetration slow-mo window")
	hs.buffer_punch(Vector2(640, 400), true)
	hs.step(0.32)
	var buf_p := hs.consume_buffered_punch()
	_assert_true(not buf_p.is_empty() and bool(buf_p["is_heavy"]), "Hitstop input buffer preserves queued combo punch")

	# 8. Neuro-Visceral Chain (Stomach 0.25s Cramp, Lucidity, Autonomic Pallor)
	phys.reset()
	var res_stomach := phys.apply_hit(BodyZone.ZoneId.STOMACH, true, false)
	_assert_true(res_stomach["hit_pose"] == "stomach_wince" and phys.stomach_pain_pending, "Stomach hit queues 0.25s C-fiber delayed cramp")
	phys.step(0.30)
	_assert_true(phys.nausea_timer > 1.5 and phys.visceral_pain > 0.4, "Stomach cramp erupts with visceral nausea")

	# 9. Tap/Drag Directional Punches & Glove/Synergy Specs
	var g_tap := CombatSpecs.classify_gesture(Vector2(640, 420), Vector2(652, 412), 0.08)
	_assert_true(g_tap["punch_type"] == "jab" and not bool(g_tap["is_heavy"]), "Short tap classifies as fast Jab")
	var g_hold := CombatSpecs.classify_gesture(Vector2(640, 480), Vector2(646, 484), 0.35)
	_assert_true(g_hold["punch_type"] == "uppercut" and bool(g_hold["is_heavy"]), "Hold >=0.20s classifies as Charged Uppercut")

	# 10. Multi-Knockdown 10-Count & 3-KD TKO
	phys.reset()
	phys.hp = 5.0
	phys.apply_hit(BodyZone.ZoneId.CHIN, true, false)
	_assert_true(phys.knockdown_count == 1 and phys.is_down_counting and not phys.is_ko, "1st knockdown enters 10-count recovery")
	for _kd in range(60):
		phys.step(0.10)
	_assert_true(not phys.is_down_counting and phys.cumulative_wear >= 0.30, "Opponent rises before 10-count with wear")

	# 11. SNES Cross-Counter & Empty-Space One-Handed Dodge
	opp.reset_opponent()
	rig.update_rig(0.016, 0.5, false, false, 100.0)
	var hb_u: HitboxPart = rig._zone_hb_map[BodyZone.ZoneId.LOWER_ABDOMEN]
	opp.receive_click_hit(hb_u.global_position, true)
	opp.receive_click_hit(hb_u.global_position, true)
	_assert_true(opp.state == OpponentBoxer.AIState.TELEGRAPH and opp.is_snes_retaliation, "SNES Punch-Out body combo snaps into Retaliation telegraph")
	var cc := opp.receive_click_hit(hb_u.global_position, false)
	_assert_true(bool(cc.get("is_counter", false)) and not opp.is_snes_retaliation, "Interrupting SNES Retaliation triggers CROSS-COUNTER!!")

	var pl20: PlayerForeground = _arena.player
	pl20.reset_player()
	_arena._attempt_player_punch(Vector2(40.0, 360.0), true)
	_assert_true(not pl20._punch_active and pl20.defense_state == PlayerForeground.DefenseState.DODGE_LEFT, "Clicking left empty background triggers one-handed DODGE_LEFT without punching")

	# 12. 4-Organ Trauma, 3-Variant Face Randomizer, 7 Knockdown Styles & Retching
	phys.reset()
	phys.apply_organ_trauma(BodyZone.ZoneId.STOMACH, 1.2, false)
	phys.apply_organ_trauma(BodyZone.ZoneId.STOMACH, 1.2, false)
	_assert_true(phys.get_idle_organ_mood() == BishoujoFace.Mood.AB_NAUSEA, "Stomach organ trauma reflects AB_NAUSEA in idle face")
	rig.set_expression(BishoujoFace.Mood.AB_EXHALE_BURST, true)
	var fv0 := rig.face_variant
	rig.set_expression(BishoujoFace.Mood.AB_EXHALE_BURST, true)
	var fv1 := rig.face_variant
	_assert_true(fv1 != fv0, "3-Variant Expression Randomizer never repeats on consecutive combo hits")
	var r_trig := phys.add_retch_pressure(105.0)
	_assert_true(r_trig and phys.retch_timer > 1.2, "Crossing 100 retch pressure triggers retching episode")

	# 25) 8-Subsystem Anatomical Damage System & Gameplay Penalties
	phys.reset()
	phys.apply_hit(BodyZone.ZoneId.LIVER_FLANK, true, false)
	phys.apply_hit(BodyZone.ZoneId.LIVER_FLANK, true, false)
	var sm := phys.get_subsystem_modifiers()
	_assert_true(float(phys.subsystem_damage["liver"]) >= 40.0 and int(phys.subsystem_tier["liver"]) >= 1, "Repeated liver shots accumulate liver subsystem damage (%.1f%%, tier=%d)" % [float(phys.subsystem_damage["liver"]), int(phys.subsystem_tier["liver"])])
	_assert_true(float(sm["liver_shock_mult"]) > 1.12 and int(sm["overall_integrity"]) < 100, "Liver subsystem impairment amplifies liver shock (%.2fx) and reduces integrity (%d%%)" % [float(sm["liver_shock_mult"]), int(sm["overall_integrity"])])
	_assert_true(_arena.hud.opp_body_diagram != null and _arena.hud.player_body_diagram != null, "Bottom-left and bottom-right female body damage diagrams mounted in ArcadeHUD")

	if _failures == 0:
		print("=== ALL PURE 2D VERIFICATION CHECKS PASSED ===")
		quit(0)
	else:
		print("=== FAILED WITH %d ERRORS ===" % _failures)
		quit(1)
	return true
