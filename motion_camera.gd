extends RefCounted
## Local-only camera; never apply these offsets to the collider or replicated body.

const TAU_STEP := TAU
const MIN_SPEED := 0.13
var yaw := 0.0
var pitch := 0.0
var offset := Vector3(0, 1.58, 0)
var camera_rotation := Vector3.ZERO
var step_crossed := false
var landed := false

var _target := Vector2.ZERO
var _look_delta := Vector2.ZERO
var _phase := 0.0
var _weight := 0.0
var _crouch := 0.0
var _fall_speed := 0.0
var _was_grounded := true
var _landing := 0.0
var _lean := 0.0
var _sway := Vector2.ZERO
var _bob_strength := 0.65
var _sway_strength := 0.35
var _smoothing := 0.0
var _run_camera := true

func apply_settings(settings: Dictionary) -> void:
	_bob_strength = clampf(float(settings.get("headBobStrength", 65)) / 100.0, 0.0, 1.0) if bool(settings.get("headBob", true)) else 0.0
	_sway_strength = clampf(float(settings.get("cameraSwayStrength", 35)) / 100.0, 0.0, 1.0) if bool(settings.get("cameraSway", true)) else 0.0
	_smoothing = clampf(float(settings.get("cameraSmoothing", 0)) / 100.0, 0.0, 1.0)
	_run_camera = bool(settings.get("runCamera", true))

func add_look(delta_px: Vector2, sensitivity: float) -> void:
	_target.x = clampf(_target.x - delta_px.y * sensitivity, deg_to_rad(-85.0), deg_to_rad(85.0))
	_target.y = wrapf(_target.y - delta_px.x * sensitivity, -PI, PI)
	_look_delta += delta_px * sensitivity
	if _smoothing == 0.0:
		pitch = _target.x
		yaw = _target.y

func clear_pending_look() -> void:
	_target = Vector2(pitch, yaw)
	_look_delta = Vector2.ZERO
	_sway = Vector2.ZERO

func reset_view(pitch_rad: float, yaw_rad: float, crouch_ratio: float = 0.0) -> void:
	pitch = clampf(pitch_rad, deg_to_rad(-85.0), deg_to_rad(85.0))
	yaw = wrapf(yaw_rad, -PI, PI)
	_target = Vector2(pitch, yaw)
	_look_delta = Vector2.ZERO
	_phase = 0.0
	_weight = 0.0
	_crouch = clampf(crouch_ratio, 0.0, 1.0)
	_fall_speed = 0.0
	_was_grounded = true
	_landing = 0.0
	_lean = 0.0
	_sway = Vector2.ZERO
	offset = Vector3(0, 1.58 - _crouch * 0.48, 0)
	camera_rotation = Vector3(pitch, yaw, 0)
	step_crossed = false
	landed = false

func step(delta: float, local_velocity: Vector3, grounded: bool, sprinting: bool, crouch_ratio: float, base_height: float = 1.58) -> void:
	if delta <= 0.0:
		return
	var dt := minf(delta, 0.1)
	var look_blend := 1.0 if _smoothing == 0.0 else _blend(lerpf(42.0, 12.0, _smoothing), dt)
	pitch = lerpf(pitch, _target.x, look_blend)
	yaw = wrapf(lerp_angle(yaw, _target.y, look_blend), -PI, PI)
	# Sway is a local angular offset, not part of the aim, network pose or collider.
	var look_speed := (_look_delta / dt).limit_length(14.0)
	var sway_target := Vector2(look_speed.y * 0.0016, -look_speed.x * 0.0022) * _sway_strength
	_sway = _sway.lerp(sway_target, _blend(13.0, dt))
	_look_delta = Vector2.ZERO

	var crouch := clampf(crouch_ratio, 0.0, 1.0)
	_crouch = lerpf(_crouch, crouch, _blend(15.0, dt))
	var ground_speed := Vector2(local_velocity.x, local_velocity.z).length()
	var walking := grounded and ground_speed >= MIN_SPEED
	var run_boost := sprinting and _run_camera and crouch < 0.15
	var stride := lerpf(1.42, 1.04, crouch) if not sprinting else 1.95
	step_crossed = false
	if walking:
		var next_phase := _phase + ground_speed * dt * TAU_STEP / stride
		step_crossed = int(_phase / PI) != int(next_phase / PI)
		_phase = fposmod(next_phase, TAU_STEP)
	var stride_weight := minf(ground_speed / (5.0 if sprinting else 2.6), 1.0) if walking else 0.0
	_weight = lerpf(_weight, stride_weight, _blend(11.0, dt))
	_lean = lerpf(_lean, clampf(-local_velocity.x * 0.0032, -0.018, 0.018) if walking else 0.0, _blend(8.0, dt))

	landed = grounded and not _was_grounded and _fall_speed > 2.0
	_landing *= exp(-13.0 * dt)
	if landed:
		_landing = minf((_fall_speed - 2.0) * 0.012, 0.085)
	_fall_speed = 0.0 if grounded else maxf(_fall_speed, -local_velocity.y)
	_was_grounded = grounded

	var weight := _weight * _bob_strength * lerpf(1.0, 0.58, _crouch)
	var lateral := sin(_phase) * weight
	var vertical := (cos(_phase * 2.0) - 0.25) * weight
	offset = Vector3(lateral * (0.023 if run_boost else 0.015), base_height - 0.48 * _crouch + vertical * (0.033 if run_boost else 0.020) - _landing * _bob_strength, 0.0)
	camera_rotation = Vector3(clampf(pitch + _sway.x, deg_to_rad(-86.0), deg_to_rad(86.0)), yaw, lateral * 0.016 + _lean * _sway_strength + _sway.y)

func _blend(rate: float, dt: float) -> float:
	return 1.0 - exp(-rate * dt)
