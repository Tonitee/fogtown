class_name Neighbours
## The Harbor's five neighbours (descriptions approved by Antonio,
## 2026-12-03): who they are, their front doors, hours, routes and spots, and
## the furniture at their spots. All positions are layout metres (see
## HarborDistrict); yaw is the way they face (0 = north, toward the river).
##
##   SEU TANAKA    fisherman, on the quay past crane 3 (clear of the freighter)
##                 from dusk to 2 AM;
##                 sells smoked fish, tells you about the spirits
##   DONA CELESTE  on her bench between the market and the town hall in the
##                 mornings; gossip that marks your map, carry her bag home
##   BIEL          delivery kid: rides the old town by day, sits by the
##                 ferry pier at night; sells tips on armed men
##   RITA          runs the boteco kiosk on the market square, 4 PM to 2 AM;
##                 beer, pastel, and what she overhears
##   VALDIR        retired detective: church-square bench in the afternoon,
##                 Rita's bar at night; old cases
##
## Hours are when they leave home; the walk takes a while on top. Spots,
## routes, hours, prices and every line of dialogue are first guesses.

const KIOSK := Vector3(96.0, 0.0, 74.5)        # Rita's boteco, counter to the north
const CELESTE_BENCH := Vector3(133.0, 0.0, 88.0)
const VALDIR_BENCH := Vector3(125.0, 0.0, 113.5)
const BOLLARD := Vector3(55.6, 0.0, 23.0)     # west of the ferry pier's foot
const BAR_STOOLS := [Vector3(95.4, 0.0, 73.05), Vector3(96.6, 0.0, 73.05)]

const SPECS := {
	"tanaka": {
		"name": "SEU TANAKA", "scale": 0.95, "speed": 1.1, "door": Vector3(67.5, 0, 107),
		"shifts": [{
			"from": 18.0, "to": 2.0, "pose": "fish", "gear": "fishing",
			"spot": Vector3(155.5, 0, 23.0), "yaw": 0.0,
			"route": [Vector3(67.5, 0, 107), Vector3(65, 0, 107), Vector3(65, 0, 69.5), Vector3(108, 0, 69.5),
				Vector3(108, 0, 57), Vector3(108, 0, 34), Vector3(118, 0, 33.5), Vector3(118, 0, 23.6),
				Vector3(155.5, 0, 23.0)],
		}],
		"greet": ["EVENING, DETECTIVE. THE FISH ARE BITING.", "QUIET NIGHT. TOO QUIET FOR THE RIVER.",
			"KONBANWA. COME, LOOK AT THE WATER."],
		"lore": [
			"MY MOTHER SAID THE DROWNED DON'T LEAVE THE RIVER. THEY WAIT UNDER THE PIERS, IN WHITE.",
			"A YUREI IS NOT EVIL. IT HAS A GRUDGE. FIND THE GRUDGE, YOU FIND THE WAY TO SEND IT HOME.",
			"SALT AT THE DOOR, DETECTIVE. OLD FISHERMEN KNOW. THE GANGS KNOW TOO, NOW.",
			"SOME NIGHTS THE FOG HAS FACES. I REEL IN AND KEEP MY EYES ON THE LINE.",
			"THE MEN FROM THE WAREHOUSES PAY SOMEONE TO TALK TO THE DEAD. THAT IS NOT FISHING.",
		],
		"sold": {"fish": "SMOKED IT MYSELF THIS MORNING. $5."},
		"serve_reach": Vector3(0.05, 1.1, 0.5),
	},
	"celeste": {
		"name": "DONA CELESTE", "scale": 0.90, "speed": 1.0, "door": Vector3(67.5, 0, 99),
		"shifts": [{
			"from": 7.0, "to": 12.0, "pose": "sit", "gear": "thermos",
			"spot": CELESTE_BENCH, "yaw": -PI / 2,
			"route": [Vector3(67.5, 0, 99), Vector3(65, 0, 99), Vector3(65, 0, 115), Vector3(133, 0, 115),
				Vector3(133, 0, 88.6), CELESTE_BENCH],
		}],
		"greet": ["BOM DIA, MEU FILHO! SIT, SIT. YOU LOOK TIRED.", "DETECTIVE! HAVE YOU EATEN TODAY?",
			"AH, THE POLICE. GOOD. I HAVE THINGS TO TELL YOU."],
		"rumours": [
			["THE JAPANESE MAN ON THE QUAY SAYS HE SEES THE DEAD. AT HIS AGE, WHO KNOWS. ASK HIM, AT NIGHT.", "tanaka"],
			["LIGHTS IN THE OLD POWER STATION AGAIN. NOBODY WORKS THERE SINCE THE FIRE.", Vector3(33, 0, 58.5)],
			["RITA PAYS THOSE BOYS EVERY WEEK. SHE THINKS I DON'T SEE. I SEE EVERYTHING.", "rita"],
			["THE FERRY MAN WON'T TIE UP AFTER DARK. SOMETHING ON THE PIER, HE SAYS.", Vector3(60.5, 0, 21)],
			["VALDIR WAS A GOOD POLICEMAN, ONCE. BEFORE THE BOTTLE. HE STILL REMEMBERS EVERYTHING.", "valdir"],
		],
	},
	"biel": {
		"name": "BIEL", "scale": 0.92, "rides": true, "door": Vector3(40, 0, 118.5),
		"shifts": [{
			"from": 8.0, "to": 19.0, "talk": false,
			"route": [Vector3(40, 0, 118.5), Vector3(40, 0, 116), Vector3(65, 0, 116)],
			"loop": [Vector3(65, 0, 116), Vector3(65, 0, 64), Vector3(141, 0, 64), Vector3(141, 0, 153),
				Vector3(65, 0, 153)],
		}, {
			"from": 19.0, "to": 1.0, "pose": "sit", "gear": "bike",
			"spot": BOLLARD, "yaw": 0.0,
			"route": [Vector3(40, 0, 118.5), Vector3(40, 0, 116), Vector3(65, 0, 116), Vector3(65, 0, 64),
				Vector3(108, 0, 64), Vector3(108, 0, 57), Vector3(108, 0, 34), Vector3(96, 0, 30),
				Vector3(96, 0, 23.4), Vector3(56.2, 0, 23.4), BOLLARD],
		}],
		"greet": ["OI, DETECTIVE. NEED SOMETHING FOUND?", "E AI. QUIET ON THE PIER TONIGHT.",
			"YOU AGAIN? I'M NOT DOING ANYTHING, I SWEAR."],
		"talk": [
			"DELIVERIES ALL DAY. FISH, PAPERS, PACKAGES I DON'T ASK ABOUT.",
			"SOME GUYS FROM THE WAREHOUSES OFFERED ME A JOB. GOOD MONEY. MY MOTHER WOULD KILL ME.",
			"I SEE EVERYTHING FROM THE BIKE. NOBODY LOOKS AT THE DELIVERY KID.",
		],
	},
	"rita": {
		"name": "RITA", "scale": 0.95, "speed": 1.45, "gait": "walk", "door": Vector3(67.5, 0, 91), "reach": 2.8,
		"front_only": true,
		"shifts": [{
			"from": 16.0, "to": 2.0, "pose": "idle", "gear": "kiosk",
			"spot": Vector3(96.0, 0, 74.75), "yaw": 0.0,
			"route": [Vector3(67.5, 0, 91), Vector3(65, 0, 91), Vector3(65, 0, 72), Vector3(85, 0, 72),
				Vector3(85, 0, 77), Vector3(96, 0, 77)],
		}],
		"greet": ["BOA NOITE! COLD BEER, HOT PASTEL.", "SIT DOWN, DETECTIVE. YOU'RE SCARING MY CUSTOMERS.",
			"THE USUAL? I DON'T KNOW YOUR USUAL YET."],
		"rumours": [
			["THE BOYS FROM WAREHOUSE 3 COME BY ON FRIDAYS FOR THEIR CUT. EVERY STALL PAYS.", Vector3(128.5, 0, 53.5)],
			["DOCKERS SAY SOMETHING WALKS THE FREIGHTER'S DECK AT NIGHT. NOBODY UNLOADS AFTER DARK.", Vector3(94, 0, 26.5)],
			["BIEL RUNS ERRANDS FOR ANYONE WHO PAYS. EVEN FOR THEM. TALK TO HIM BY THE PIER.", "biel"],
			["VALDIR DRINKS HERE EVERY NIGHT. LISTEN TO HIM. HALF OF IT IS TRUE.", "valdir"],
		],
		"sold": {"beer": "ONE COLD ONE. $3.", "pastel": "PASTEL, STRAIGHT FROM THE OIL. CAREFUL, IT'S HOT. $3."},
		"serve_reach": Vector3(0.0, 1.1, 0.62),
	},
	"valdir": {
		"name": "VALDIR", "scale": 0.98, "speed": 1.05, "door": Vector3(80, 0, 118.5),
		"shifts": [{
			"from": 13.0, "to": 18.0, "pose": "sit",
			"spot": VALDIR_BENCH, "yaw": PI,
			"route": [Vector3(80, 0, 118.5), Vector3(80, 0, 116), Vector3(125, 0, 116), VALDIR_BENCH],
		}, {
			"from": 20.0, "to": 1.0, "pose": "sit_bar", "gear": "bottle",
			"spot": BAR_STOOLS[1], "yaw": PI,
			"route": [Vector3(80, 0, 118.5), Vector3(80, 0, 116), Vector3(65, 0, 116), Vector3(65, 0, 72),
				Vector3(96.6, 0, 72), BAR_STOOLS[1]],
		}],
		"greet": ["ANOTHER COP. SIT DOWN, KID.", "YOU LOOK LIKE I DID. THAT'S NOT A COMPLIMENT.",
			"STILL ALIVE, DETECTIVE? GOOD. KEEP IT THAT WAY."],
		"lore": [
			"THIRTY YEARS ON THE HARBOR BEAT. BACK THEN THE GANGS ONLY HAD GUNS.",
			"THE WAREHOUSES WERE HONEST ONCE. FISH AND ICE. NOW EVERY CRATE HAS A PRICE ON IT.",
			"I ARRESTED A MAN WHO SWORE HIS DEAD WIFE TOLD HIM WHERE THE MONEY WAS. SHE WAS RIGHT.",
			"THE CHURCH BELL RINGS AT THREE SOME NIGHTS. NOBODY'S IN THE TOWER. NOBODY.",
		],
		"cases": [
			"THE POWER STATION FIRE. SEVEN WORKERS ON SHIFT, SIX BODIES. NOBODY LOOKED FOR THE SEVENTH.",
			"CLEAR THE HARBOR FIRST, KID. THEN BUY ME A DRINK AND I'LL TELL YOU WHO SIGNED THE FILE.",
		],
	},
}
const ORDER := ["tanaka", "celeste", "biel", "rita", "valdir"]


## Builds the neighbours' furniture and the five of them under the harbor
## node (layout space).
static func spawn_all(harbor: Node3D) -> void:
	var kit := "neighbors"
	var mat := EnvProps.material(kit)
	# Dona Celeste's and Valdir's benches: the sitter's root goes on the seat,
	# a little left of centre so there's room beside them
	for b in [[CELESTE_BENCH, -PI / 2], [VALDIR_BENCH, PI]]:
		var basis := Basis(Vector3.UP, b[1])
		var at: Vector3 = b[0] + basis * Vector3(0.25, 0, 0)
		EnvProps.add(harbor, kit, "bench", at, b[1] + PI, mat)
		EnvProps.add_collider(harbor, at, b[1] + PI, [[Vector3(1.8, 0.45, 0.5), Vector3(0, 0.22, 0)]])
	# Rita's boteco: kiosk, awning, roll-down shutter, stools, tables, crates
	EnvProps.add(harbor, kit, "kiosk", KIOSK, PI, mat)
	EnvProps.add(harbor, kit, "kiosk_awning", KIOSK, PI, EnvProps.material(kit, true))
	EnvProps.add_collider(harbor, KIOSK, PI, [[Vector3(2.7, 2.6, 1.9), Vector3(0, 1.3, 0)]])
	var shutter := EnvProps.add(harbor, kit, "kiosk_shutter",
			KIOSK + Basis(Vector3.UP, PI) * EnvProps.part_origin(kit, "kiosk_shutter"), PI, mat)
	for s in BAR_STOOLS:
		EnvProps.add(harbor, kit, "bar_stool", s, 0.0, mat)
	for t in [[Vector3(91.6, 0, 73.6), 0.1], [Vector3(89.4, 0, 75.9), -0.2]]:
		EnvProps.add(harbor, kit, "bar_table", t[0], t[1], mat)
		EnvProps.add_collider(harbor, t[0], t[1], [[Vector3(0.75, 0.75, 0.75), Vector3(0, 0.37, 0)]])
		for k in 2:
			var side := Basis(Vector3.UP, t[1]) * Vector3(0, 0, -0.6 if k == 0 else 0.6)
			EnvProps.add(harbor, kit, "bar_chair", t[0] + side, t[1] + (0.0 if k == 0 else PI) + randf_range(-0.2, 0.2), mat)
	EnvProps.add(harbor, kit, "crates", KIOSK + Vector3(1.75, 0, 0.6), 0.2, mat)
	EnvProps.add(harbor, kit, "crates", KIOSK + Vector3(1.8, 0, 1.1), -0.1, mat)
	# Biel's bollard by the ferry pier
	EnvProps.add(harbor, kit, "bollard", BOLLARD, 0.0, mat)
	EnvProps.add_collider(harbor, BOLLARD, 0.0, [[Vector3(0.34, 0.42, 0.34), Vector3(0, 0.21, 0)]])
	CityMap.add_spot("bar", HarborDistrict.to_world(KIOSK))

	for id in ORDER:
		var n := Neighbour.new()
		n.id = id
		n.spec = SPECS[id]
		n.name = id.capitalize()
		harbor.add_child(n)
		if id == "rita":
			n.set_shutter(shutter)
