class_name Weapons
## Weapon stats. Spread is the half-angle of the shot cone in degrees.
## All numbers are first guesses for the prototype and meant to be tuned.

const PISTOL := {
	"id": "pistol",
	"name": "PISTOL",
	"damage": 24.0,
	"pellets": 1,
	"cooldown": 0.16,      # seconds between shots
	"automatic": false,
	"mag_size": 12,
	"start_reserve": 48,
	"max_reserve": 96,
	"reload_time": 1.25,   # set by the animation (scripts/actors/reload_anim.gd)
	"spread_hip": 2.8,
	"spread_aim": 0.45,
	"bloom": 0.9,          # extra spread added per shot, recovers over time
	"range": 60.0,
	"recoil": 0.035,       # camera kick in radians
	"sound": "pistol",
}

const SHOTGUN := {
	"id": "shotgun",
	"name": "SHOTGUN",
	"damage": 11.0,        # per pellet
	"pellets": 8,
	"cooldown": 0.8,
	"automatic": false,
	"mag_size": 6,
	"start_reserve": 18,
	"max_reserve": 36,
	"reload_time": 0.5,    # per shell, plus a short intro and the pump
	"spread_hip": 6.5,
	"spread_aim": 4.0,
	"bloom": 0.0,
	"range": 28.0,
	"recoil": 0.09,
	"sound": "shotgun",
}

const ALL := [PISTOL, SHOTGUN]
