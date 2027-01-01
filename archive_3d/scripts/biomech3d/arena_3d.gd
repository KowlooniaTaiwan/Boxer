class_name Arena3D
extends Node3D

## 3D Biomechanical Boxing Impact Arena:
## - True 360-degree orbiting perspective camera (Right-drag / Q / E / Scroll)
## - Tap / Drag 3D directional punching (Jab / Uppercut / Left Hook / Right Hook)
## - One-click view switching: Bishoujo 3D / X-Ray Anatomy / Crash-Test Dummy
## - Live Slow-Motion (1.0x / 0.25x / 0.10x) and Glove Mass (8oz / 12oz / 16oz)

var human: BiomechHuman3D
var camera: Camera3D
var cam_yaw: float = 0.0
var cam_pitch: float = -0.02
var cam_dist: float = 1.24
var cam_target: Vector3 = Vector3(0.0, 1.23, 0.0)

var time_scale_3d: float = 1.0
var glove_key: String = "12oz"
var _orbiting: bool = false
var _dragging_punch: bool = false
var _drag_start: Vector2 = Vector2.ZERO
var _drag_time: float = 0.0

func _ready() -> void:
	# Lighting & studio environment
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.06, 0.06, 0.11)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.80, 0.92)
	e.ambient_light_energy = 0.65
	env.environment = e
	add_child(env)

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-38.0, 32.0, 0.0)
	key_light.light_energy = 1.35
	add_child(key_light)

	var rim_light := DirectionalLight3D.new()
	rim_light.rotation_degrees = Vector3(-20.0, -145.0, 0.0)
	rim_light.light_color = Color(0.65, 0.82, 1.0)
	rim_light.light_energy = 0.75
	add_child(rim_light)

	camera = Camera3D.new()
	camera.fov = 34.0
	add_child(camera)
	_update_camera()

	human = BiomechHuman3D.new()
	human.name = "BiomechHuman3D"
	add_child(human)

func _update_camera() -> void:
	if camera == null:
		return
	var cp := cos(cam_pitch)
	var pos := cam_target + Vector3(sin(cam_yaw) * cp, -sin(cam_pitch), cos(cam_yaw) * cp) * cam_dist
	camera.position = pos
	camera.look_at(cam_target, Vector3.UP)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_1: human.set_view_mode("bishoujo")
			KEY_2: human.set_view_mode("xray")
			KEY_3: human.set_view_mode("dummy")
			KEY_T: time_scale_3d = 0.25 if time_scale_3d > 0.5 else (0.10 if time_scale_3d > 0.15 else 1.0)
			KEY_R: human.reset_body()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_orbiting = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			cam_dist = maxf(0.72, cam_dist - 0.10); _update_camera()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cam_dist = minf(2.40, cam_dist + 0.10); _update_camera()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging_punch = true; _drag_start = mb.position; _drag_time = 0.0
			elif _dragging_punch:
				_dragging_punch = false
				_fire_screen_punch(_drag_start, mb.position, _drag_time)
	elif event is InputEventMouseMotion and _orbiting:
		var mm := event as InputEventMouseMotion
		cam_yaw -= mm.relative.x * 0.008
		cam_pitch = clampf(cam_pitch - mm.relative.y * 0.006, -0.55, 0.45)
		_update_camera()

func _fire_screen_punch(start_px: Vector2, end_px: Vector2, dur_s: float) -> void:
	if camera == null or human == null:
		return
	var g := CombatSpecs.classify_gesture(start_px, end_px, dur_s)
	var ray_o := camera.project_ray_origin(end_px)
	var ray_d := camera.project_ray_normal(end_px)
	# Intersect camera ray with the vertical plane passing through the human's torso center
	var denom := ray_d.dot(camera.global_transform.basis.z)
	if absf(denom) < 0.001:
		return
	var t := (cam_target - ray_o).dot(camera.global_transform.basis.z) / denom
	var hit_pt := ray_o + ray_d * maxf(0.4, t)
	var cam_r := camera.global_transform.basis.x
	var cam_u := camera.global_transform.basis.y
	var cam_f := -camera.global_transform.basis.z
	var gdir: Vector2 = g["dir"]
	var pdir: Vector3 = (cam_f * 0.85 + cam_r * (gdir.x * 0.65) + cam_u * (-gdir.y * 0.65)).normalized()
	var spec := CombatSpecs.get_glove(glove_key)
	var speed_ms := (11.5 if bool(g["is_heavy"]) else 7.2) * float(spec["speed_mult"]) * float(g["power"])
	var mass_kg := 0.34 * float(spec["mass"])
	var rad_m := 0.072 * float(spec["foot_mult"])
	human.apply_3d_punch(hit_pt, pdir * speed_ms, mass_kg, rad_m)

func _process(delta: float) -> void:
	if _dragging_punch:
		_drag_time += delta
	if Input.is_key_pressed(KEY_Q):
		cam_yaw -= delta * 1.4; _update_camera()
	elif Input.is_key_pressed(KEY_E):
		cam_yaw += delta * 1.4; _update_camera()
	if human != null:
		human.step_physics(delta * time_scale_3d)
