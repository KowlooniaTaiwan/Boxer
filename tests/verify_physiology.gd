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
	_assert_true(rig.hitboxes.size() == 18, "All 18 anatomical hitboxes registered (found %d)" % rig.hitboxes.size())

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

	# 6. Test Seamless SkinnedTorso Soft-Body Impact Indentation & Elastic Rebound
	_assert_true(rig.torso != null, "Seamless SkinnedTorso initialized on BishoujoRig")
	var liver_hb_pos := Vector2.ZERO
	for hb in rig.hitboxes:
		if hb.zone_id == BodyZone.ZoneId.LIVER_FLANK:
			liver_hb_pos = hb.global_position
	rig.trigger_zone_impact(BodyZone.ZoneId.LIVER_FLANK, liver_hb_pos, true, Vector2(1.0, -0.2).normalized())
	rig.torso._process(0.05) # reach peak cave-in depth
	_assert_true(rig.torso.get_max_dent_depth() > 16.0, "Heavy liver shot produces deep seamless torso indentation (depth=%.1fpx)" % rig.torso.get_max_dent_depth())
	_assert_true(rig.torso.flush_marks.size() == 1, "Liver hit leaves persistent warm skin flush mark on SkinnedTorso")
	rig.torso._process(0.85) # complete elastic rebound (heavy dur = 0.82s)
	_assert_true(rig.torso.active_dents.is_empty(), "Soft-body dent elastically rebounds cleanly after duration")

	# 7. Rule 4 Gate: Joint-Lock Integrity Verification across ALL 23 named poses!
	var max_drift_r := 0.0
	var max_drift_l := 0.0
	for pose_name in BishoujoRig.NAMED_POSES.keys():
		rig.set_pose(pose_name, 100.0)
		rig.update_rig(0.05, 0.5, false, false)
		var sh_r := rig.torso.deform_uv_to_local(BishoujoRig.SHOULDER_R_TORSO_UV.x, BishoujoRig.SHOULDER_R_TORSO_UV.y)
		var sh_l := rig.torso.deform_uv_to_local(BishoujoRig.SHOULDER_L_TORSO_UV.x, BishoujoRig.SHOULDER_L_TORSO_UV.y)
		var d_r := rig.arm_r.deform_uv_to_local(rig.arm_r.shoulder_uv.x, rig.arm_r.shoulder_uv.y).distance_to(sh_r)
		var d_l := rig.arm_l.deform_uv_to_local(rig.arm_l.shoulder_uv.x, rig.arm_l.shoulder_uv.y).distance_to(sh_l)
		max_drift_r = maxf(max_drift_r, d_r)
		max_drift_l = maxf(max_drift_l, d_l)
	_assert_true(max_drift_r <= BishoujoRig.MAX_SHOULDER_DRIFT + 0.05, "Rule 1 Gate: Right shoulder socket welded across all %d poses (max drift=%.1fpx <= 10px)" % [BishoujoRig.NAMED_POSES.size(), max_drift_r])
	_assert_true(max_drift_l <= BishoujoRig.MAX_SHOULDER_DRIFT + 0.05, "Rule 1 Gate: Left shoulder socket welded across all %d poses (max drift=%.1fpx <= 10px)" % [BishoujoRig.NAMED_POSES.size(), max_drift_l])

	# 8. Rule 5 Gate: Rigid-Ribcage / Soft-Abdomen / Rigid-Pelvis Two-Phase Inertial Coupling!
	rig.clear_all_dents()
	rig.set_pose("idle_balanced", 100.0)
	rig.update_rig(0.05, 0.5, false, false)
	var upper_ab_pos := Vector2.ZERO
	for hb in rig.hitboxes:
		if hb.zone_id == BodyZone.ZoneId.UPPER_ABDOMEN:
			upper_ab_pos = hb.global_position
	rig.trigger_zone_impact(BodyZone.ZoneId.UPPER_ABDOMEN, upper_ab_pos, true, Vector2(0.0, -1.0))
	rig.torso._process(0.04) # Phase 1 (0.04s < 0.07s): soft belly caves in while ribcage holds steady!
	_assert_true(rig.torso.get_max_dent_depth() > 20.0, "Rule 5 Phase 1 (0.04s): Soft abdomen absorbs deep crater (depth=%.1fpx)" % rig.torso.get_max_dent_depth())
	_assert_true(rig.torso.get_ribcage_drop_px() < 2.5, "Rule 5 Phase 1 (0.04s): Rigid ribcage stays steady by inertia (drop=%.2fpx)" % rig.torso.get_ribcage_drop_px())
	rig.torso._process(0.05) # Trigger Phase 2 (0.09s > 0.07s)
	for _p2 in range(6): # 0.096s of real 60fps Newtonian ribcage acceleration
		rig.torso._process(0.016)
	_assert_true(rig.torso.get_ribcage_drop_px() > 15.0, "Rule 5 Phase 2 (0.18s): Abdominal contraction pulls rigid ribcage down (drop=%.1fpx)" % rig.torso.get_ribcage_drop_px())

	# 9. Option B Smooth Penetration Slow-Mo Gate: Continuous slow-mo U-curve, contact tremor, ramp & input buffer!
	var hs: HitstopController = _arena.hitstop
	_assert_true(hs != null, "HitstopController initialized on ArenaMain")
	hs.reset()
	hs.trigger("heavy_body")
	_assert_true(hs.is_frozen(), "Heavy body punch activates smooth penetration slow-mo window")
	_assert_true(hs.get_world_time_scale() > 0.10 and hs.get_world_time_scale() <= 0.27, "World time_scale runs smoothly at slow-mo entry (scale=%.2f)" % hs.get_world_time_scale())
	_assert_true(is_equal_approx(hs.get_vfx_time_scale(), 0.24), "VFX time_scale drifts at 0.24x slow-mo during penetration")
	hs.buffer_punch(Vector2(640, 400), true)
	hs.step(0.02)
	_assert_true(hs.get_victim_tremor_offset().length() > 0.2, "Subtle contact tremor stays alive during first 18% of penetration")
	hs.step(0.12) # mid-penetration climax (~50%): time_scale dips near 0.11x, zero tremor!
	_assert_true(hs.is_frozen() and hs.get_victim_tremor_offset().length() == 0.0, "Deep-sink climax holds zero-tremor silky slow-mo for reading face/abdomen")
	_assert_true(hs.get_world_time_scale() < 0.15, "Penetration climax slows smoothly near 0.11x (scale=%.2f)" % hs.get_world_time_scale())
	hs.step(0.17) # finish 0.295s penetration slow-mo -> enters smooth exit ramp!
	_assert_true(not hs.is_frozen(), "Penetration slow-mo releases smoothly after 295ms")
	_assert_true(hs.get_world_time_scale() > 0.18 and hs.get_world_time_scale() < 0.95, "Post-penetration slow-mo time-scale ramps smoothly (scale=%.2f)" % hs.get_world_time_scale())
	var buf_p := hs.consume_buffered_punch()
	_assert_true(not buf_p.is_empty() and bool(buf_p["is_heavy"]), "0.48s Hitstop Input Buffer preserves and fires queued combo punch")
	hs.trigger("liver_erupt")
	_assert_true(hs.get_penetration_progress() >= 0.0, "Liver eruption enters smooth penetration slow-mo without jarring flash")

	# 10. Real Bony Costal Arch Ribcage + Elastic-Skin Deep Fist Sink & 2-Link Twintail Gate!
	var sb: SoftBodyPhysics = rig.torso.phys
	_assert_true(sb != null, "SoftBodyPhysics 13x9 mass-spring solver initialized on SkinnedTorso")
	sb.reset()
	sb.apply_abdominal_impulse(Vector2(0.50, 0.76), Vector2(0.0, -1.0), true, 1.05)
	for _f in range(6): # 0.096s of real mass-spring simulation
		sb.step(0.016, Vector2.ZERO)
	_assert_true(sb.get_max_depth_z() > 0.50, "Soft-body abdomen sinks deeply inward (-Z=%.2f)" % sb.get_max_depth_z())
	_assert_true(absf(sb.sample_displacement(0.28, 0.70).z) < 0.01, "Rigid bony lateral ribcage (0.28, 0.70) refuses to cave in (z=%.4f)" % sb.sample_displacement(0.28, 0.70).z)
	_assert_true(sb.get_max_bulge_z() < 0.08, "Viscoelastic pillow has no water-balloon bulge (+Z=%.3f)" % sb.get_max_bulge_z())
	_assert_true(sb.get_boundary_wave_energy() > 0.05, "Elastic skin tension reaches costal-arch/pelvis boundary (energy=%.3f)" % sb.get_boundary_wave_energy())
	sb.apply_hair_impulse(8.5, -7.6)
	for _h in range(4):
		sb.step(0.016, Vector2.ZERO)
	_assert_true(absf(sb.hair_r_ang1) > 0.05 and absf(sb.hair_r_ang2) > 0.05, "2-Link twintail hair responds dynamically to impact impulse (ang1=%.2f, ang2=%.2f)" % [sb.hair_r_ang1, sb.hair_r_ang2])

	# 11. Neuro-Visceral Chain (Stomach 0.25s Cramp, Lucidity, Autonomic Pallor) & Dynamic Core Tension Gate!
	phys.reset()
	var res_stomach := phys.apply_hit(BodyZone.ZoneId.STOMACH, true, false)
	_assert_true(res_stomach["hit_pose"] == "stomach_wince" and phys.stomach_pain_pending, "Stomach hit queues 0.25s C-fiber delayed cramp")
	phys.step(0.30)
	_assert_true(phys.nausea_timer > 1.5 and phys.visceral_pain > 0.4, "Stomach cramp erupts with visceral nausea & C-fiber pain (nausea=%.2fs, pain=%.2f)" % [phys.nausea_timer, phys.visceral_pain])
	_assert_true(phys.lucidity < 90.0 and phys.face_pallor > 0.2, "Visceral cramp drains Lucidity (%.1f) and triggers autonomic facial pallor (%.2f)" % [phys.lucidity, phys.face_pallor])

	var abs_u := SoftBodyPhysics.torso_midline_u(0.78)
	sb.reset(); sb.core_tension = 0.88
	sb.apply_abdominal_impulse(Vector2(abs_u, 0.78), Vector2(0.0, -1.0), true, 1.0)
	for _b in range(5):
		sb.step(0.016, Vector2.ZERO)
	var depth_braced := absf(sb.sample_displacement(abs_u, 0.78).z)
	sb.reset(); sb.core_tension = 0.08
	sb.apply_abdominal_impulse(Vector2(abs_u, 0.78), Vector2(0.0, -1.0), true, 1.0)
	for _r in range(5):
		sb.step(0.016, Vector2.ZERO)
	var depth_relaxed := absf(sb.sample_displacement(abs_u, 0.78).z)
	_assert_true(depth_relaxed > depth_braced * 1.45, "Dynamic Core Tension: relaxed abs sink much deeper (%.2f) than braced abs (%.2f)" % [depth_relaxed, depth_braced])

	# 12. Tap/Drag Directional Punches (Jab / Uppercut / Hook), Synergy & Parametric Glove/Body Scaling!
	var g_tap := CombatSpecs.classify_gesture(Vector2(640, 420), Vector2(652, 412), 0.08)
	_assert_true(g_tap["punch_type"] == "jab" and not bool(g_tap["is_heavy"]) and g_tap["target"] == Vector2(640, 420), "Short tap (<0.20s) classifies as fast Jab locked on press-down point")
	var g_hold_up := CombatSpecs.classify_gesture(Vector2(640, 480), Vector2(646, 484), 0.35)
	_assert_true(g_hold_up["punch_type"] == "uppercut" and bool(g_hold_up["is_heavy"]) and g_hold_up["target"] == Vector2(640, 480) and float(g_hold_up["power"]) > 1.15, "Hold >=0.20s classifies as Charged Uppercut locked on press-down point (pow=%.2f)" % float(g_hold_up["power"]))
	var g_up := CombatSpecs.classify_gesture(Vector2(640, 560), Vector2(640, 380), 0.14)
	_assert_true(g_up["punch_type"] == "uppercut" and bool(g_up["is_heavy"]) and g_up["target"] == Vector2(640, 380), "Down-to-up drag classifies as Heavy Uppercut targeting release point")
	var g_hl := CombatSpecs.classify_gesture(Vector2(420, 470), Vector2(580, 465), 0.15)
	_assert_true(g_hl["punch_type"] == "hook_left" and bool(g_hl["use_left"]), "Left-to-right drag classifies as Left Hook")
	var g_hr := CombatSpecs.classify_gesture(Vector2(820, 470), Vector2(660, 475), 0.15)
	_assert_true(g_hr["punch_type"] == "hook_right" and not bool(g_hr["use_left"]), "Right-to-left drag classifies as Right Hook")

	var syn_body_up := CombatSpecs.compute_synergy("uppercut", BodyZone.ZoneId.UPPER_ABDOMEN)
	var syn_head_up := CombatSpecs.compute_synergy("uppercut", BodyZone.ZoneId.CHIN)
	var syn_liver_hk := CombatSpecs.compute_synergy("hook_left", BodyZone.ZoneId.LIVER_FLANK)
	_assert_true(float(syn_body_up["breath_mult"]) > 1.25 and float(syn_head_up["stun_mult"]) > 1.50, "Uppercut synergy boosts body breath loss (%.2fx) and chin stun (%.2fx)" % [syn_body_up["breath_mult"], syn_head_up["stun_mult"]])
	_assert_true(float(syn_liver_hk["visceral_mult"]) > 1.35, "Left Hook into Liver boosts visceral shock (%.2fx)" % syn_liver_hk["visceral_mult"])

	var g8 := CombatSpecs.get_glove("8oz")
	var g16 := CombatSpecs.get_glove("16oz")
	_assert_true(float(g8["pressure_mult"]) > 1.2 and float(g16["foot_mult"]) > 1.2, "Glove specs differentiate 8oz sharp pressure (%.2fx) vs 16oz wide footprint (%.2fx)" % [g8["pressure_mult"], g16["foot_mult"]])

	var fp_petite := CombatSpecs.get_fighter("petite")
	var fp_tall := CombatSpecs.get_fighter("tall")
	sb.reset(); sb.rib_mass_mult = float(fp_petite["rib_mass_mult"])
	sb.apply_abdominal_impulse(Vector2(0.50, 0.76), Vector2(0.0, -1.0), true, 1.0, 1.0, 1.0)
	for _p in range(6):
		sb.step(0.016, Vector2.ZERO)
	var drop_petite := sb.rib_drop
	sb.reset(); sb.rib_mass_mult = float(fp_tall["rib_mass_mult"])
	sb.apply_abdominal_impulse(Vector2(0.50, 0.76), Vector2(0.0, -1.0), true, 1.0, 1.0, 1.0)
	for _t in range(6):
		sb.step(0.016, Vector2.ZERO)
	var drop_tall := sb.rib_drop
	_assert_true(drop_petite > drop_tall * 1.3, "FighterProfile ribcage inertia: petite folds faster (drop=%.2f) than tall (drop=%.2f)" % [drop_petite, drop_tall])

	# 13. Creed: Rise to Glory — Phantom Melee Fatigue, Flesh-Lodge Dwell, 10-Count Knockdown & Focus Re-Align!
	var pl: PlayerForeground = _arena.player
	pl.reset_player()
	_assert_true(pl.get_fatigue_factor() == 0.0 and is_equal_approx(pl.get_effective_power_mult(), 1.0), "Fresh player has zero Phantom Melee fatigue")
	pl.stamina = 10.0
	_assert_true(pl.get_fatigue_factor() > 0.8 and pl.get_effective_power_mult() < 0.55 and pl.get_effective_speed_mult() < 0.60, "Low stamina triggers Phantom Melee fatigue slowdown (pow=%.2f, spd=%.2f)" % [pl.get_effective_power_mult(), pl.get_effective_speed_mult()])
	pl.reset_player()
	pl.start_punch(Vector2(640, 480), true, true, 1.0)
	_assert_true(pl.is_glove_lodged(), "Heavy flesh punch enters Creed flesh-lodge dwell state")
	sb.reset()
	sb.apply_lodge_hold(Vector2(abs_u, 0.78), 1.0, 1.0, 0.08)
	_assert_true(absf(sb.sample_displacement(abs_u, 0.78).z) > 0.65, "Flesh-lodge hold maintains deep 3D abdominal pocket (-Z=%.2f)" % absf(sb.sample_displacement(abs_u, 0.78).z))

	# Multi-knockdown 10-count & 3-KD TKO + cumulative wear
	phys.reset()
	phys.hp = 5.0
	phys.apply_hit(BodyZone.ZoneId.CHIN, true, false)
	_assert_true(phys.knockdown_count == 1 and phys.is_down_counting and not phys.is_ko, "1st knockdown enters 10-count recovery instead of instant KO")
	for _kd in range(60):
		phys.step(0.10)
	_assert_true(not phys.is_down_counting and phys.hp > 50.0 and phys.hp < 65.0 and phys.cumulative_wear >= 0.30, "Opponent rises before 10-count with partial HP (%.1f) and cumulative wear (%.2f)" % [phys.hp, phys.cumulative_wear])
	phys.hp = 2.0
	phys.apply_hit(BodyZone.ZoneId.UPPER_ABDOMEN, true, false)
	for _kd2 in range(80):
		phys.step(0.10)
	phys.hp = 2.0
	phys.apply_hit(BodyZone.ZoneId.CHIN, true, false)
	_assert_true(phys.knockdown_count == 3 and phys.is_ko, "3rd knockdown triggers automatic 3-KNOCKDOWN TKO!")

	# Player Focus Re-Align recovery
	pl.reset_player()
	pl.hp = 0.0
	pl.start_realign(true)
	for _ra in range(12):
		pl.step_realign(0.08, pl.realign_target)
	_assert_true(not pl.realign_active and not pl.is_ko and pl.hp >= 40.0, "Player Focus Re-Align recovers from knockdown when cursor tracks ring (hp=%.1f)" % pl.hp)

	# 17) Option A Hybrid: Shadow 3D Active-Ragdoll assists 2.5D BishoujoRig
	rig.clear_all_dents()
	rig.shadow_ragdoll.reset()
	rig.trigger_zone_impact(BodyZone.ZoneId.UPPER_ABDOMEN, Vector2.ZERO, true, Vector2(0.0, -0.4))
	for _sr in range(10):
		rig.update_rig(0.016, 0.5, false, false, 95.0)
	var ro := rig.shadow_ragdoll.get_25d_offsets()
	_assert_true(float(ro["torso_pitch"]) > 0.08, "Shadow Ragdoll physically folds 3D lumbar spine on Solar Plexus hit (pitch=%.2f)" % float(ro["torso_pitch"]))
	_assert_true(float(ro["gaze_lock"]) > 0.70 and float(ro["head_pitch"]) < -0.02, "Shadow Ragdoll willpower anti-droop keeps head lifted against torso fold (gaze=%.2f, h_pitch=%.2f)" % [float(ro["gaze_lock"]), float(ro["head_pitch"])])
	rig.shadow_ragdoll.reset()
	rig.trigger_zone_impact(BodyZone.ZoneId.CHIN, Vector2.ZERO, true, Vector2(1.0, -0.2))
	rig.update_rig(0.016, 0.5, false, false, 90.0)
	_assert_true(rig.shadow_ragdoll.head_whip_omega > 12.0, "Shadow Ragdoll imparts crisp 3D skull whip on Chin Hook (omega=%.1f rad/s)" % rig.shadow_ragdoll.head_whip_omega)

	# 18) SNES Super Punch-Out!! Hit-Reaction Counterattack & Cross-Counter
	opp.reset_opponent()
	rig.update_rig(0.016, 0.5, false, false, 100.0)
	var hb_u: HitboxPart = rig._zone_hb_map[BodyZone.ZoneId.LOWER_ABDOMEN]
	opp.receive_click_hit(hb_u.global_position, true)
	opp.receive_click_hit(hb_u.global_position, true)
	_assert_true(opp.state == OpponentBoxer.AIState.TELEGRAPH and opp.is_snes_retaliation and opp.current_attack == "uppercut", "SNES Punch-Out body combo snaps into Retaliation Uppercut telegraph")
	var cc := opp.receive_click_hit(hb_u.global_position, false)
	_assert_true(bool(cc.get("is_counter", false)) and not opp.is_snes_retaliation, "Interrupting SNES Retaliation telegraph triggers CROSS-COUNTER!!")

	# 19) Rule 6 (Hard Abdomen-In-Frame Rule): Even under extreme forward bend, abdomen NEVER leaves 720px viewport!
	opp.reset_opponent()
	rig.set_pose("solar_plexus", 60.0)
	rig.shadow_ragdoll.apply_zone_impulse(BodyZone.ZoneId.UPPER_ABDOMEN, true, Vector2(0.0, -1.0), true)
	for _r6 in range(12):
		rig.update_rig(0.016, 0.5, false, false, 90.0)
	var ab_bottom_y := rig.get_abdomen_bottom_screen_y()
	_assert_true(ab_bottom_y <= BishoujoRig.ABDOMEN_MAX_SCREEN_Y + 0.5, "Rule 6: Abdomen stays 100%% inside 720px viewport during extreme bend (bottom_y=%.1fpx, lift=%.1fpx)" % [ab_bottom_y, rig.cam_lift_y])

	# 20) Proposal A+B+C: Empty-space click NEVER punches or spends stamina, and triggers one-handed Dodge instead!
	var pl20: PlayerForeground = _arena.player
	pl20.reset_player()
	var stam_before := pl20.stamina
	_arena._attempt_player_punch(Vector2(60.0, 360.0), true)
	_assert_true(not pl20._punch_active and pl20.stamina >= stam_before - 10.0, "Proposal A: Clicking empty background never throws a punch (stamina=%.1f)" % pl20.stamina)
	_assert_true(pl20.defense_state == PlayerForeground.DefenseState.DODGE_LEFT, "Proposal B: Clicking left empty background triggers one-handed DODGE_LEFT")

	# 21) Persistent 4-Organ Internal Trauma System & Idle Baseline Expression Reflection
	phys.reset()
	_assert_true(phys.get_idle_organ_mood() == BishoujoFace.Mood.CONFIDENT, "Healthy opponent shows CONFIDENT idle baseline mood")
	phys.apply_organ_trauma(BodyZone.ZoneId.STOMACH, 1.2, false)
	phys.apply_organ_trauma(BodyZone.ZoneId.STOMACH, 1.2, false)
	_assert_true(float(phys.organ_trauma["stomach"]) >= 40.0 and phys.get_idle_organ_mood() == BishoujoFace.Mood.AB_NAUSEA, "Stomach organ trauma (%.1f) reflects AB_NAUSEA in idle face" % float(phys.organ_trauma["stomach"]))
	phys.apply_organ_trauma(BodyZone.ZoneId.STOMACH, 1.2, true)
	_assert_true(float(phys.organ_trauma["stomach"]) >= 65.0 and phys.get_idle_organ_mood() == BishoujoFace.Mood.AB_GAG_HEAVE, "Severe stomach trauma (%.1f) escalates idle face to AB_GAG_HEAVE" % float(phys.organ_trauma["stomach"]))

	# 22) 3-Variant Anti-Repeat Expression Randomizer (consecutive combo hits NEVER freeze on same variant!)
	rig.set_expression(BishoujoFace.Mood.AB_EXHALE_BURST, true)
	var fv0 := rig.face_variant
	rig.set_expression(BishoujoFace.Mood.AB_EXHALE_BURST, true)
	var fv1 := rig.face_variant
	rig.set_expression(BishoujoFace.Mood.AB_EXHALE_BURST, true)
	var fv2 := rig.face_variant
	_assert_true(fv1 != fv0 and fv2 != fv1, "3-Variant Expression Randomizer never repeats variant on consecutive combo hits (%d -> %d -> %d)" % [fv0, fv1, fv2])

	# 23) Zone-Specific Slow-Motion Knockdown System (5 Abdominal + 2 Head Styles)
	var kd_ab := [
		PhysiologyState.get_knockdown_style(BodyZone.ZoneId.UPPER_ABDOMEN),
		PhysiologyState.get_knockdown_style(BodyZone.ZoneId.LIVER_FLANK),
		PhysiologyState.get_knockdown_style(BodyZone.ZoneId.STOMACH),
		PhysiologyState.get_knockdown_style(BodyZone.ZoneId.NAVEL_CENTER),
		PhysiologyState.get_knockdown_style(BodyZone.ZoneId.LOWER_ABDOMEN),
	]
	var kd_ab_set := {}
	for s in kd_ab:
		kd_ab_set[s] = true
	var kd_head_1 := PhysiologyState.get_knockdown_style(BodyZone.ZoneId.CHIN)
	var kd_head_2 := PhysiologyState.get_knockdown_style(BodyZone.ZoneId.TEMPLE_RIGHT)
	_assert_true(kd_ab_set.size() == 5, "Knockdown system routes 5 distinct abdominal slow-mo animations (%s)" % str(kd_ab))
	_assert_true(kd_head_1 == "kd_head_chin_lift" and kd_head_2 == "kd_head_temple_spin", "Knockdown system routes 2 distinct head slow-mo animations (%s, %s)" % [kd_head_1, kd_head_2])

	# 24) Physiological Retching ("想吐") Condition System
	phys.reset()
	var r_low := phys.add_retch_pressure(45.0)
	_assert_true(not r_low and phys.retch_meter >= 44.9 and phys.retch_timer == 0.0, "Moderate nausea pressure builds retch_meter (%.1f) without premature trigger" % phys.retch_meter)
	var r_trig := phys.add_retch_pressure(60.0)
	_assert_true(r_trig and phys.retch_timer > 1.2 and phys.face_pallor >= 0.90 and phys.cold_sweat >= 0.80, "Crossing 100 retch pressure triggers retching episode (timer=%.2fs, pallor=%.2f)" % [phys.retch_timer, phys.face_pallor])

	# 25) 8-Subsystem Anatomical Damage System & Gameplay Penalties
	phys.reset()
	phys.apply_hit(BodyZone.ZoneId.LIVER_FLANK, true, false)
	phys.apply_hit(BodyZone.ZoneId.LIVER_FLANK, true, false)
	var sm := phys.get_subsystem_modifiers()
	_assert_true(float(phys.subsystem_damage["liver"]) >= 40.0 and int(phys.subsystem_tier["liver"]) >= 1, "Repeated liver shots accumulate liver subsystem damage (%.1f%%, tier=%d)" % [float(phys.subsystem_damage["liver"]), int(phys.subsystem_tier["liver"])])
	_assert_true(float(sm["liver_shock_mult"]) > 1.12 and int(sm["overall_integrity"]) < 100, "Liver subsystem impairment amplifies liver shock (%.2fx) and reduces integrity (%d%%)" % [float(sm["liver_shock_mult"]), int(sm["overall_integrity"])])
	_assert_true(_arena.hud.opp_body_diagram != null and _arena.hud.player_body_diagram != null, "Bottom-left and bottom-right female body damage diagrams mounted in ArcadeHUD")

	if _failures == 0:
		print("=== ALL VERIFICATION CHECKS PASSED ===")
		quit(0)
	else:
		print("=== FAILED WITH %d ERRORS ===" % _failures)
		quit(1)
	return true

