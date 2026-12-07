extends Node3D
## Shared showroom catalog. Positions are model center at floor height.
const SPECS := [
	["res://assets/car_sport.glb", "Spor Coupé"],
	["res://assets/car_sedan.glb", "Sedan"],
	["res://assets/car_suv.glb", "SUV"],
]
static var _scenes: Dictionary = {}

func spawn(index: int, floor_position: Vector3, yaw_degrees: float = 0.0) -> Node3D:
	if index < 0 or index >= SPECS.size():
		push_warning("Unknown showroom car index: %d" % index)
		return null
	var path: String = SPECS[index][0]
	if not _scenes.has(path):
		_scenes[path] = load(path)
	var packed := _scenes[path] as PackedScene
	if packed == null:
		push_warning("Missing showroom model: %s" % path)
		return null
	var car := packed.instantiate() as Node3D
	if car == null:
		return null
	car.name = "DisplayCar%d" % index
	add_child(car, true)
	car.position = floor_position
	car.rotation_degrees.y = yaw_degrees
	return car
