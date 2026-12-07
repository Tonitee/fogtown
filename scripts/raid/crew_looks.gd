class_name CrewLooks
extends RefCounted
## How each kind of gang member looks (design doc "Enemy roster"): the
## hero's body and rig with a crew face (models/hero/crew_*_atlas.png) and
## wardrobe pieces, so every garment they wear is also sold in the clothes
## store. The lieutenant keeps the gangster's own suit-and-fedora model.
## A look: face (Wardrobe.ATLASES key), outfit ({slot: id}, all five slots),
## scale (body size), title (what the sheet calls it).

const LOOKS := {
	"lookout": {"title": "LOOKOUT", "face": "crew_d", "scale": 0.97,
		"outfit": {"top": "track_navy", "legs": "trackpants_navy", "feet": "runners_grey", "head": "cap_navy", "eyes": "no_glasses"}},
	"soldier": {"title": "SOLDIER", "face": "crew_a", "scale": 1.0,
		"outfit": {"top": "leather_black", "legs": "blue_jeans", "feet": "boots_brown", "head": "no_hat", "eyes": "no_glasses"}},
	"soldier_b": {"title": "SOLDIER (SHIRT SLEEVES)", "face": "crew_c", "scale": 1.0,
		"outfit": {"top": "shirt_white", "legs": "black_trousers", "feet": "oxfords_black", "head": "no_hat", "eyes": "no_glasses"}},
	"gunner": {"title": "GUNNER", "face": "crew_b", "scale": 1.02,
		"outfit": {"top": "waistcoat_black", "legs": "charcoal_trousers", "feet": "oxfords_black", "head": "no_hat", "eyes": "sunglasses_black"}},
	"enforcer": {"title": "ENFORCER", "face": "crew_e", "scale": 1.09,
		"outfit": {"top": "plate_black", "legs": "canvas_trousers", "feet": "boots_brown", "head": "flatcap_tweed", "eyes": "no_glasses"}},
	"brute": {"title": "BRUTE", "face": "crew_a", "scale": 1.08,
		"outfit": {"top": "tee_black", "legs": "black_trousers", "feet": "tan_boots", "head": "beanie_charcoal", "eyes": "no_glasses"}},
	"marksman": {"title": "MARKSMAN", "face": "crew_c", "scale": 1.0,
		"outfit": {"top": "coat_charcoal", "legs": "black_trousers", "feet": "boots_brown", "head": "beanie_charcoal", "eyes": "no_glasses"}},
	"handler": {"title": "DOG HANDLER", "face": "crew_d", "scale": 1.0,
		"outfit": {"top": "work_coat", "legs": "canvas_trousers", "feet": "tan_boots", "head": "flatcap_tweed", "eyes": "no_glasses"}},
	"cook": {"title": "COOK", "face": "crew_e", "scale": 1.0,
		"outfit": {"top": "apron_white", "legs": "charcoal_trousers", "feet": "black_sneakers", "head": "no_hat", "eyes": "no_glasses"}},
	"accountant": {"title": "ACCOUNTANT", "face": "crew_f", "scale": 0.97,
		"outfit": {"top": "cardigan_brown", "legs": "grey_slacks", "feet": "brown_shoes", "head": "no_hat", "eyes": "glasses_tortoise"}},
	"dealer": {"title": "CARD DEALER", "face": "crew_b", "scale": 1.0,
		"outfit": {"top": "waistcoat_wine", "legs": "black_trousers", "feet": "oxfords_black", "head": "no_hat", "eyes": "no_glasses"}},
	"barman": {"title": "BARMAN", "face": "crew_f", "scale": 1.0,
		"outfit": {"top": "shirt_white", "legs": "black_trousers", "feet": "brown_shoes", "head": "no_hat", "eyes": "no_glasses"}},
	# civilians in the gang's places (Edifício Aurora): don't shoot them
	"gambler": {"title": "GAMBLER (CIVILIAN)", "face": "crew_f", "scale": 1.02,
		"outfit": {"top": "suit_navy", "legs": "trousers_navy", "feet": "brown_shoes", "head": "no_hat", "eyes": "no_glasses"}},
	"gambler_b": {"title": "GAMBLER (CIVILIAN)", "face": "crew_c", "scale": 0.98,
		"outfit": {"top": "shirt_blue", "legs": "grey_slacks", "feet": "oxfords_black", "head": "no_hat", "eyes": "glasses_tortoise"}},
	"punter": {"title": "PUNTER (CIVILIAN)", "face": "crew_e", "scale": 0.98,
		"outfit": {"top": "team_shirt", "legs": "shorts_denim", "feet": "court_white", "head": "cap_team", "eyes": "no_glasses"}},
	"punter_b": {"title": "PUNTER (CIVILIAN)", "face": "crew_b", "scale": 1.0,
		"outfit": {"top": "work_shirt", "legs": "blue_jeans", "feet": "black_sneakers", "head": "bucket_khaki", "eyes": "no_glasses"}},
	"packer": {"title": "PACKER", "face": "crew_d", "scale": 0.97,
		"outfit": {"top": "tank_grey", "legs": "trackpants_navy", "feet": "runners_grey", "head": "no_hat", "eyes": "no_glasses"}},
}
const ORDER := ["lookout", "soldier", "soldier_b", "gunner", "enforcer", "brute", "marksman", "handler",
	"cook", "accountant", "dealer", "barman", "gambler", "gambler_b", "punter", "punter_b", "packer"]


## Builds the dressed body for `look` under `parent` (see Humanoid.build).
static func build(parent: Node3D, look: String) -> Dictionary:
	var info: Dictionary = LOOKS[look]
	var body := Humanoid.build(parent, Wardrobe.ATLASES[info.face])
	Wardrobe.dress(body, info.outfit, false, info.face)
	(body.root as Node3D).scale = Vector3.ONE * float(info.scale)
	return body
