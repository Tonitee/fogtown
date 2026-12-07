class_name BarGaivotaSpots
## Written by tools/env/build_hideout.py: do not edit by hand.
## Godot local space of the hideout node (front door to +Z, plan px 0 at x -8).

const FLOOR := 0.08
const CEIL := 3.3
const CELLAR := -2.6
const CELLAR_CEIL := -0.3

const SPOTS := {
	"chute": Vector3(8.35, 0.0, -2.9),
	"chute_in": Vector3(6.6, -2.6, -2.2),
	"barman": Vector3(-0.4, 0.08, 1.9),
	"lookout": Vector3(-2.15, 0.08, 2.75),
	"lamp_door": Vector3(-3.4, 2.6, 6.05),
	"loot_store_ammo": Vector3(-3.1, 1.03, -3.3),
	"loot_office_cash": Vector3(6.0, 0.84, -4.15),
	"safe_office": Vector3(7.65, 0.08, -4.55),
	"bell_ground": Vector3(7.2, 2.53, -1.425),
	"cook": Vector3(6.9, 0.08, 2.05),
	"phone_box": Vector3(8.25, 1.6, 4.3),
	"cards": [Vector3(-4.4, -2.6, -2.7), Vector3(-2.6, -2.6, -2.7), Vector3(-3.5, -2.6, -3.6)],
	"loot_card_cash": Vector3(-3.5, -1.84, -2.68),
	"loot_card_ammo": Vector3(1.4, -2.1, -0.6),
	"tio": Vector3(-4.7, -2.6, 3.8),
	"enforcer": Vector3(-5.05, -2.6, -0.3),
	"loot_count_cash": [Vector3(-4.7, -1.84, 3.0), Vector3(-4.3, -1.84, 3.2)],
	"loot_ledger": Vector3(-5.7, -1.84, 3.25),
	"loot_count_brick": Vector3(-7.6, -2.6, 4.35),
	"loot_armory_guns": [Vector3(0.1, -1.75, 3.1), Vector3(1.1, -1.75, 3.1)],
	"loot_armory_ammo": [Vector3(-0.6, -2.3, 2.0), Vector3(2.4, -2.6, 1.5)],
	"sleeper": Vector3(4.05, -2.42, 2.7),
	"loot_wine_cash": Vector3(5.6, -2.15, 4.9),
	"fuse_box": Vector3(4.075, -1.25, -2.9),
	"bell_cellar": Vector3(3.2, -0.85, 0.425),
	"stair_top": Vector3(3.0, 0.08, -0.9),
	"stair_bottom": Vector3(3.0, -2.6, -5.0),
}

const DOORS := [
	{"name": "front", "kind": "wood", "hinge": Vector3(-4.0, 0.08, 5.5), "yaw": 0.0, "width": 1.2, "height": 2.25, "open": -1.75, "locked": false},
	{"name": "back", "kind": "metal", "hinge": Vector3(8.0, 0.08, -1.2), "yaw": -1.5708, "width": 1.1, "height": 2.1, "open": 1.6, "locked": true},
	{"name": "wc", "kind": "wood", "hinge": Vector3(-7.0, 0.08, -1.5), "yaw": 0.0, "width": 0.85, "height": 2.1, "open": 1.6, "locked": false},
	{"name": "store", "kind": "wood", "hinge": Vector3(-1.0, 0.08, -1.5), "yaw": 0.0, "width": 0.9, "height": 2.1, "open": 1.6, "locked": false},
	{"name": "office", "kind": "wood", "hinge": Vector3(5.0, 0.08, -1.5), "yaw": 0.0, "width": 0.9, "height": 2.1, "open": 1.6, "locked": true},
	{"name": "staff", "kind": "wood", "hinge": Vector3(2.0, 0.08, -1.1), "yaw": -1.5708, "width": 0.95, "height": 2.1, "open": -1.6, "locked": false},
	{"name": "swing", "kind": "wood", "hinge": Vector3(2.0, 0.08, 2.9), "yaw": -1.5708, "width": 0.9, "height": 2.1, "open": 1.6, "locked": false},
	{"name": "kitchen", "kind": "wood", "hinge": Vector3(6.0, 0.08, 0.5), "yaw": 0.0, "width": 0.9, "height": 2.1, "open": -1.6, "locked": false},
	{"name": "counting", "kind": "wood", "hinge": Vector3(-5.5, -2.6, 0.5), "yaw": 0.0, "width": 0.9, "height": 1.95, "open": -1.6, "locked": true},
	{"name": "armory", "kind": "gate", "hinge": Vector3(2.04, -2.6, 0.5), "yaw": 0.0, "width": 0.92, "height": 1.95, "open": -1.6, "locked": true},
	{"name": "wine", "kind": "wood", "hinge": Vector3(5.0, -2.6, 0.5), "yaw": 0.0, "width": 0.9, "height": 1.95, "open": -1.6, "locked": false},
	{"name": "card", "kind": "wood", "hinge": Vector3(2.0, -2.6, -1.0), "yaw": -1.5708, "width": 0.9, "height": 1.95, "open": -1.6, "locked": false},
	{"name": "boiler", "kind": "metal", "hinge": Vector3(5.0, -2.6, -1.5), "yaw": 0.0, "width": 0.9, "height": 1.95, "open": 1.6, "locked": false},
]
