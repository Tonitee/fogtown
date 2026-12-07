class_name Weapons
## Weapon stats. Spread is the half-angle of the shot cone in degrees.
## All numbers are first guesses for the prototype and meant to be tuned.
##
## The player carries five things, picked on the weapon wheel
## (scripts/ui/weapon_wheel.gd): three guns (one handgun in the hip
## holster, two long guns slung on the back, Antonio 2026-12-07), bare
## fists and a healing item. "class" says which gun slots a gun fits.
## "reload" picks the reload animation: "mag" swaps a magazine in the grip,
## "shell" loads rounds one at a time and can be cut short by firing.

const PISTOL := {
	"id": "pistol",
	"name": "PISTOL",
	"class": "handgun",
	"damage": 24.0,
	"pellets": 1,
	"cooldown": 0.16,      # seconds between shots
	"automatic": false,
	"mag_size": 12,
	"start_reserve": 48,
	"max_reserve": 96,
	"reload": "mag",
	"spread_hip": 2.8,
	"spread_aim": 0.45,
	"bloom": 0.9,          # extra spread added per shot, recovers over time
	"range": 60.0,
	"recoil": 0.035,       # camera kick in radians
	"sound": "pistol",
}

const SHOTGUN := {
	"id": "shotgun",
	"class": "long",
	"name": "SHOTGUN",
	"damage": 11.0,        # per pellet
	"pellets": 8,
	"cooldown": 0.8,
	"automatic": false,
	"mag_size": 6,
	"start_reserve": 18,
	"max_reserve": 36,
	"reload": "shell",
	"spread_hip": 6.5,
	"spread_aim": 4.0,
	"bloom": 0.0,
	"range": 28.0,
	"recoil": 0.09,
	"sound": "shotgun",
}

## Compact machine pistol with the magazine in the grip: fast, light hits,
## sprays from the hip.
const SMG := {
	"id": "smg",
	"class": "long",
	"name": "SMG",
	"damage": 13.0,
	"pellets": 1,
	"cooldown": 0.075,
	"automatic": true,
	"mag_size": 30,
	"start_reserve": 60,
	"max_reserve": 180,
	"reload": "mag",
	"spread_hip": 4.0,
	"spread_aim": 1.3,
	"bloom": 0.45,
	"range": 45.0,
	"recoil": 0.014,
	"sound": "smg",
}

## Bolt-action rifle with a scope: one heavy round, then work the bolt.
## Aiming zooms right in (aim_fov) and is dead accurate; from the hip it
## is not.
const SNIPER := {
	"id": "sniper",
	"class": "long",
	"name": "SNIPER",
	"damage": 95.0,
	"pellets": 1,
	"cooldown": 1.15,
	"automatic": false,
	"mag_size": 5,
	"start_reserve": 10,
	"max_reserve": 30,
	"reload": "shell",
	"spread_hip": 7.0,
	"spread_aim": 0.05,
	"bloom": 0.0,
	"range": 140.0,
	"recoil": 0.12,
	"sound": "sniper",
	"aim_fov": 16.0,
	"aim_distance": 0.25,  # camera right at the eye while scoped
	"aim_shoulder": 0.2,
	"scope": true,
}

## Empty hands: aim does nothing special, fire throws a punch.
const FISTS := {
	"id": "fists",
	"name": "FISTS",
	"damage": 22.0,
	"reach": 1.9,          # metres in front of you
	"cooldown": 0.42,
	"automatic": true,     # hold to keep punching
	"spread_hip": 0.0,
	"spread_aim": 0.0,
	"bloom": 0.0,
}

## First-aid kit: fire to patch yourself up. Takes a moment, can't shoot
## meanwhile, and swapping away cancels it.
const MEDKIT := {
	"id": "medkit",
	"name": "MEDKIT",
	"heal": 45.0,
	"use_time": 1.4,
	"start_count": 3,
	"max_count": 5,
	"cooldown": 0.3,
	"automatic": false,
	"spread_hip": 0.0,
	"spread_aim": 0.0,
	"bloom": 0.0,
}

const GUNS := [PISTOL, SHOTGUN, SMG, SNIPER]
const BY_ID := {"pistol": PISTOL, "shotgun": SHOTGUN, "smg": SMG, "sniper": SNIPER}

## Loadout order (keys 1-5, clockwise round the wheel from the top):
## the handgun on the hip, the two long guns on the back, medkit, fists.
const SLOT_HANDGUN := 0
const SLOT_LONG1 := 1
const SLOT_LONG2 := 2
const SLOT_HEAL := 3
const SLOT_FISTS := 4
const SLOT_COUNT := 5
const GUN_SLOTS := [SLOT_HANDGUN, SLOT_LONG1, SLOT_LONG2]
const SLOT_TITLE := {SLOT_HANDGUN: "HIP", SLOT_LONG1: "BACK", SLOT_LONG2: "BACK"}


## The gun slots this gun can go in (a pistol in the holster, anything
## bigger on a sling).
static func slots_for(id: String) -> Array:
	if not BY_ID.has(id):
		return []
	return [SLOT_HANDGUN] if BY_ID[id].get("class", "long") == "handgun" else [SLOT_LONG1, SLOT_LONG2]


static func is_gun(data: Dictionary) -> bool:
	return BY_ID.has(data.get("id", ""))


## What a gangster does with each gun: damage per hit, rounds per burst,
## magazine, gap inside a burst, pause between bursts, distance it likes to
## keep, how far it spots you, aim error, pellets.
const ENEMY := {
	"pistol": {"damage": 6.0, "burst": 3, "mag": 10, "gap": 0.2, "pause": Vector2(1.3, 2.2), "keep": Vector2(7, 14), "sight": 30.0, "miss": 1.0, "pellets": 1, "sound": "enemy_gun"},
	"smg": {"damage": 4.0, "burst": 6, "mag": 30, "gap": 0.09, "pause": Vector2(1.2, 2.0), "keep": Vector2(5, 11), "sight": 28.0, "miss": 1.25, "pellets": 1, "sound": "smg"},
	"shotgun": {"damage": 3.5, "burst": 1, "mag": 6, "gap": 0.2, "pause": Vector2(1.1, 1.7), "keep": Vector2(3, 7), "sight": 24.0, "miss": 1.4, "pellets": 6, "sound": "shotgun"},
	"sniper": {"damage": 28.0, "burst": 1, "mag": 5, "gap": 0.2, "pause": Vector2(2.6, 3.6), "keep": Vector2(16, 28), "sight": 48.0, "miss": 0.45, "pellets": 1, "sound": "sniper"},
}
