class_name RaidLoot
extends Node3D
## Something lying around a hideout worth taking: cash, a brick of cash,
## an ammo can, the gang's ledger. E picks it up by hand with the pick-up
## clip that fits its height (floor, table) and the thing goes into the
## left hand, so a drawn gun stays in the right one.
## The hideout remembers what was taken (save) and restocks it when the
## gang retakes the place (evidence such as the ledger only once).

const REACH := 1.5
## Where the left hand gets to in each clip (character space: x left,
## forward, up) and when it closes on the thing (s). From
## tools/hero/build_hero.py _print_reach and the clip keys.
const CLIPS := {
	"pickup_floor": {"reach": Vector3(0.37, 0.17, 0.34), "len": 1.1, "grab": 0.5},
	"pickup_table": {"reach": Vector3(0.35, 0.95, 0.43), "len": 0.75, "grab": 0.34},
	"pickup_long": {"reach": Vector3(0.36, 0.24, 0.14), "len": 1.4, "grab": 0.62},
}

signal taken(loot: RaidLoot)

var hideout: Node
var id := ""
var kind := "cash"          # cash, brick, ammo, ledger
var title := "THE LEDGER"   # what a ledger-kind piece of evidence is called
var amount := 0
var _mesh: MeshInstance3D
var _busy := false


func _ready() -> void:
	add_to_group("interactables")
	var part: String = {"cash": "loot_cash", "brick": "loot_brick", "ammo": "loot_ammo", "ledger": "loot_ledger"}[kind]
	_mesh = EnvProps.add(self, "hideout", part, Vector3.ZERO, randf_range(-0.4, 0.4), EnvProps.material("hideout"))


func label() -> String:
	match kind:
		"cash", "brick":
			return "$%d" % amount
		"ammo":
			return "AMMO"
	return title


func interact_prompt(player: Node3D) -> String:
	if _busy or player.get("vehicle") != null:
		return ""
	var d := global_position - player.global_position
	if Vector2(d.x, d.z).length() > REACH or absf(d.y) > 1.6:
		return ""
	return "E  TAKE " + label()


func interact(player: Node3D) -> void:
	if _busy:
		return
	var clip := ""
	if kind == "brick" and global_position.y - player.global_position.y < 0.45:
		clip = "pickup_long"            # a heavy thing off the floor: both hands, legs bent
	_busy = reach_for(player, global_position, clip, func(): _grab(player))
	if not _busy and not player.has_method("raid_action"):
		_give(player)


## Plays the pick-up that fits the height of `at` (or `clip`), standing so
## the left hand meets it; on_grab runs when the hand closes. False if the
## player is busy.
static func reach_for(player: Node3D, at: Vector3, clip: String, on_grab: Callable) -> bool:
	if not player.has_method("raid_action"):
		return false
	if clip == "":
		clip = "pickup_floor" if at.y - player.global_position.y < 0.45 else "pickup_table"
	var c: Dictionary = CLIPS[clip]
	var to := at - player.global_position
	to.y = 0.0
	var yaw := atan2(-to.x, -to.z)
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var left := Vector3(-cos(yaw), 0, sin(yaw))
	var reach: Vector3 = c.reach
	var stand := at - fwd * reach.z - left * reach.x
	stand.y = player.global_position.y
	return player.raid_action(clip, stand, yaw, c.len, {c.grab: on_grab})


func _grab(player: Node3D) -> void:
	# into the left hand for the rest of the clip
	var hand: Node3D = player.body().get("hand_l")
	if hand:
		_mesh.reparent(hand, false)
		_mesh.position = Vector3(0, -0.05, 0)
		_mesh.scale = Vector3.ONE * 0.9
		get_tree().create_timer(0.6, false).timeout.connect(_mesh.queue_free)
	else:
		_mesh.visible = false
	_give(player)


func _give(player: Node3D) -> void:
	match kind:
		"cash", "brick":
			player.add_cash(amount)
			Sfx.play(player, "cash")
		"ammo":
			player.give_ammo()
			Sfx.play(player, "pickup")
			if player.has_method("_hud_message"):
				player._hud_message("AMMO")
		"ledger":
			Sfx.play(player, "pickup")
			if player.has_method("_hud_message"):
				player._hud_message("EVIDENCE: THE GANG'S LEDGER" if title == "THE LEDGER" else "EVIDENCE: " + title)
	if hideout:
		hideout.noise(global_position, 1.0, player)
	taken.emit(self)
	remove_from_group("interactables")
	get_tree().create_timer(0.7, false).timeout.connect(queue_free)
