class_name GasStation
extends Node3D
## A small roadside gas station on one city lot (models from
## tools/env/build_gas_station.py): an island with two pumps under a canopy,
## a cashier booth with a REPAIRS sign, and a price sign by the sidewalk.
##
## Local space: the forecourt opens toward +Z (the street). Cars pull in
## alongside the island on either side; each pump serves the car parked
## nearest to it (scripts/world/gas_pump.gd).

const GROUND_SHADER := preload("res://shaders/psx_ground.gdshader")
const ISLAND := Vector3(0, 0, -1.0)
const ISLAND_H := 0.18
const PUMPS := [-1.3, 1.3]                  # along X on the island
const KIOSK := Vector3(5.2, 0, -7.0)
const SIGN := Vector3(-6.6, 0, 3.8)


func _ready() -> void:
	_add_forecourt()
	var mat := EnvProps.material("gas")
	EnvProps.add(self, "gas", "gas_island", ISLAND, 0.0, mat)
	EnvProps.add(self, "gas", "gas_canopy", ISLAND, 0.0, mat)
	EnvProps.add(self, "gas", "gas_kiosk", KIOSK, 0.0, mat)
	EnvProps.add(self, "gas", "gas_sign", SIGN, 0.0, mat)
	var shapes := [
		[Vector3(6.0, ISLAND_H, 1.4), ISLAND + Vector3(0, ISLAND_H * 0.5, 0)],
		[Vector3(3.2, 3.3, 2.8), KIOSK + Vector3(0, 1.65, 0)],
		[Vector3(0.24, 5.2, 0.24), SIGN + Vector3(0, 2.6, 0)],
	]
	for cx in [-2.6, 2.6]:                      # canopy columns
		shapes.append([Vector3(0.3, 4.3, 0.3), ISLAND + Vector3(cx, 2.3, 0)])
	for sx in [-2.75, 2.75]:                    # bumper posts at the island ends
		for sz in [-0.5, 0.5]:
			shapes.append([Vector3(0.12, 0.82, 0.12), ISLAND + Vector3(sx, ISLAND_H + 0.41, sz)])
	for x in PUMPS:
		var at := ISLAND + Vector3(x, ISLAND_H, 0)
		EnvProps.add(self, "gas", "gas_pump", at, 0.0, mat)
		shapes.append([Vector3(0.62, 1.9, 0.42), at + Vector3(0, 0.95, 0)])
		var pump := GasPump.new()
		pump.position = at
		add_child(pump)
	EnvProps.add_collider(self, Vector3.ZERO, 0.0, shapes)

	# fluorescent tubes under the canopy, and the booth's light
	var tubes := OmniLight3D.new()
	tubes.light_color = Color(0.85, 0.95, 1.0)
	tubes.light_energy = 1.3
	tubes.omni_range = 10.0
	tubes.position = ISLAND + Vector3(0, 4.1, 0)
	add_child(tubes)
	var booth := OmniLight3D.new()
	booth.light_color = Color(1.0, 0.85, 0.6)
	booth.light_energy = 0.8
	booth.omni_range = 4.0
	booth.position = KIOSK + Vector3(0, 2.4, 2.2)
	add_child(booth)


## Cracked concrete apron over the whole lot, in 4 m cells like the roads.
func _add_forecourt() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = GROUND_SHADER
	mat.set_shader_parameter("albedo_texture", load("res://models/env/ground/asphalt.png"))
	mat.set_shader_parameter("tile_size", Vector2(4, 4))
	var box := BoxMesh.new()
	box.size = Vector3(16, 0.05, 14)
	box.subdivide_width = 3
	box.subdivide_depth = 3
	box.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = box
	mi.position = Vector3(0, 0.03, -2.0)
	add_child(mi)
