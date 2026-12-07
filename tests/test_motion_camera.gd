extends SceneTree

const Motion := preload("res://motion_camera.gd")
var _failures: Array[String] = []

func _initialize() -> void:
	var baseline := _sample(60)
	for fps in [30, 60, 120, 144]:
		var data := _sample(fps)
		_check(absf(data.walk_y - baseline.walk_y) < 0.0002, "%d FPS stride height diverged" % fps)
		_check(absf(data.walk_x - baseline.walk_x) < 0.0002, "%d FPS lateral stride diverged" % fps)
		_check(absi(data.footsteps - baseline.footsteps) <= 1, "%d FPS missed footfall" % fps)
		_check(absf(data.pitch - baseline.pitch) < 0.0002, "%d FPS look convergence diverged" % fps)
		_check(absf(data.landing - 0.0312) < 0.0002, "%d FPS landing impulse invalid" % fps)
		_check(absf(data.recovered - 1.58) < 0.001, "%d FPS landing did not recover" % fps)
		_check(absf(data.crouch_y - 1.10) < 0.001, "%d FPS crouch height diverged" % fps)
		_check(absf(data.disabled_offset) < 0.001, "%d FPS disabled effects still move camera" % fps)
	if _failures.is_empty():
		print("PASS: motion camera (30/60/120/144 FPS)")
	else:
		for failure in _failures:
			printerr(failure)
	quit(0 if _failures.is_empty() else 1)

func _sample(fps: int) -> Dictionary:
	var dt := 1.0 / float(fps)
	var m := Motion.new()
	m.apply_settings({"cameraSmoothing": 70})
	m.reset_view(0.0, 0.0)
	m.add_look(Vector2(50, -80), 0.002)
	var footsteps := 0
	for i in range(fps):
		m.step(dt, Vector3(0.2, 0, -3.0), true, false, 0.0)
		if m.step_crossed:
			footsteps += 1
	var result := {"walk_y": m.offset.y, "walk_x": m.offset.x, "footsteps": footsteps, "pitch": m.pitch}
	m.reset_view(0, 0)
	for i in range(fps):
		m.step(dt, Vector3(0, -6, 0), false, false, 0.0)
	m.step(dt, Vector3.ZERO, true, false, 0.0)
	result.landing = 1.58 - m.offset.y
	for i in range(fps):
		m.step(dt, Vector3.ZERO, true, false, 0.0)
	result.recovered = m.offset.y
	for i in range(fps):
		m.step(dt, Vector3.ZERO, true, false, 1.0)
	result.crouch_y = m.offset.y
	m.reset_view(0, 0)
	m.apply_settings({"headBob": false, "cameraSway": false})
	m.add_look(Vector2(200, 0), 0.002)
	m.step(dt, Vector3(2, 0, -3), true, true, 0.0)
	result.disabled_offset = absf(m.offset.y - 1.58) + absf(m.offset.x) + absf(m.camera_rotation.z)
	return result

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
