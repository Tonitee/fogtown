class_name Leads
extends Node
## Finding hideouts (design "Hideout raids: design v1", Finding hideouts).
## Hideouts are hidden until found: not on the map, their crews not shown.
## Leads narrow a hideout down to a search circle on the map (yellow); each
## new lead on the same hideout shrinks it. You find the door yourself on
## foot: close to it (or seeing the gang's tag by it from inside its circle)
## marks it FOUND (red on the map).
##
## Lead sources:
##   police post   one starter tip per district: the easiest hideout there
##   questioning   E on a cuffed gang member: he names another hideout
##   clues         street gangsters sometimes drop a matchbook, a key tag,
##                 a pager slip (walk over it)
##   informant     the deli clerk sells a rumour, once a day
##   ledger        the ledger of a cleared hideout gives the next, bigger
##                 one's exact address
## State is saved in the "leads" section.

const RADII := [0.0, 120.0, 70.0, 40.0, 22.0]   # search circle (m) per lead level (guess)
const FOUND_NEAR := 9.0             # m from the front door: found, no matter what
const FOUND_SEEN := 22.0            # m: seeing the tag from inside a circle finds it
const RUMOUR_PRICE := 40            # deli informant (guess)
enum { UNKNOWN, CIRCLE, FOUND }

static var me: Leads

## hideout id -> {state, level, center: Vector2 (world x/z), notes: [String]}
var cases := {}
var tipped := {}                    # district -> true (police post tips used)
var rumour_day := 0
var _check := 0.0
var _player: Node3D


func _ready() -> void:
	me = self
	add_to_group("save_state")
	add_to_group("leads")


func _exit_tree() -> void:
	if me == self:
		me = null


static func hideouts(tree: SceneTree) -> Array:
	var out := []
	for h in tree.get_nodes_in_group("hideouts"):
		out.append(h)
	out.sort_custom(func(a, b): return a.tier < b.tier)
	return out


func case_of(id: String) -> Dictionary:
	if not cases.has(id):
		cases[id] = {"state": UNKNOWN, "level": 0, "center": Vector2.ZERO, "notes": []}
	return cases[id]


## Is this hideout still hidden from the map?
static func is_hidden(h: Node) -> bool:
	if me == null or h == null:
		return false
	return me.case_of(h.hideout_id).state != FOUND


## True for an enemy that belongs to a hideout not found yet (kept off the maps).
static func hides(e: Node) -> bool:
	var h = e.get("hideout")
	return h != null and is_instance_valid(h) and is_hidden(h)


# --------------------------------------------------------------- the sources
## The police post: the easiest hideout in a district you haven't had a tip for.
func police_tip() -> String:
	for h in hideouts(get_tree()):
		if tipped.has(h.district) or case_of(h.hideout_id).state == FOUND:
			continue
		tipped[h.district] = true
		_raise(h, 1, "Precinct board: gang activity reported %s." % h.area_hint)
		return "TIP: GANG ACTIVITY %s - CHECK YOUR MAP" % h.area_hint.to_upper()
	return "NO NEW TIPS ON THE BOARD"


## A cuffed gang member from `from_id` names another place.
func question(from_id: String, who: String) -> String:
	var h = _next_unknown(from_id)
	if h == null:
		return "HE HAS NOTHING NEW TO TELL YOU"
	_raise(h, 2, "%s talked: the crew has another place %s." % [who.capitalize(), h.area_hint])
	return "HE TALKED: ANOTHER PLACE %s - CHECK YOUR MAP" % h.area_hint.to_upper()


## Something a street gangster dropped.
func clue(item: String) -> String:
	var h = _next_unknown("")
	if h == null:
		return "%s - NOTHING NEW" % item.to_upper()
	_raise(h, 1, "%s found on a gangster: it points to a place %s." % [item.capitalize(), h.area_hint])
	return "%s: IT POINTS %s - CHECK YOUR MAP" % [item.to_upper(), h.area_hint.to_upper()]


func can_buy_rumour() -> bool:
	return rumour_day != WorldClock.day and _next_unknown("") != null


## The deli clerk's rumour (the caller takes the money).
func rumour() -> String:
	var h = _next_unknown("")
	if h == null:
		return "NOTHING NEW ON THE STREET"
	rumour_day = WorldClock.day
	_raise(h, 1, "Deli rumour: men coming and going at all hours %s." % h.area_hint)
	return "RUMOUR: SOMETHING GOING ON %s - CHECK YOUR MAP" % h.area_hint.to_upper()


## The ledger of `from_id`: the next, bigger hideout's exact address.
func ledger(from_id: String) -> String:
	var from_tier := 0
	for h in hideouts(get_tree()):
		if h.hideout_id == from_id:
			from_tier = h.tier
	for h in hideouts(get_tree()):
		if h.tier > from_tier and case_of(h.hideout_id).state != FOUND:
			case_of(h.hideout_id).notes.append("The ledger has the address: %s." % h.display_name.capitalize())
			_found(h, false)
			return "THE LEDGER NAMES %s - ON YOUR MAP" % h.display_name
	return "THE LEDGER: NO NEW ADDRESS"


# --------------------------------------------------------------- circles
## Biggest unfound hideout that isn't `except`: lowest tier first, preferring
## one you already have a circle for.
func _next_unknown(except: String) -> Node:
	var best: Node = null
	for h in hideouts(get_tree()):
		if h.hideout_id == except or case_of(h.hideout_id).state == FOUND:
			continue
		var c := case_of(h.hideout_id)
		if c.level >= RADII.size() - 1:
			continue
		if best == null or (c.state == CIRCLE and case_of(best.hideout_id).state != CIRCLE):
			best = h
	return best


func _raise(h: Node, steps: int, note: String) -> void:
	var c := case_of(h.hideout_id)
	c.level = mini(c.level + steps, RADII.size() - 1)
	c.state = CIRCLE
	c.notes.append(note)
	var r: float = RADII[c.level]
	# the hideout is always inside, never in the middle
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(h.hideout_id) + c.level * 7919
	var door: Vector3 = h.door_world()
	var off := Vector2.from_angle(rng.randf() * TAU) * r * rng.randf_range(0.3, 0.65)
	c.center = Vector2(door.x, door.z) + off
	Sfx.play(self, "swap", null, -8.0)


func circle(id: String) -> Dictionary:
	var c := case_of(id)
	if c.state != CIRCLE:
		return {}
	return {"center": c.center, "radius": RADII[c.level]}


func _found(h: Node, say := true) -> void:
	var c := case_of(h.hideout_id)
	if c.state == FOUND:
		return
	c.state = FOUND
	if say:
		c.notes.append("Found it: %s." % h.display_name.capitalize())
		_say("HIDEOUT FOUND: %s" % h.display_name)


func _say(text: String) -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if hud and hud.has_method("message"):
		hud.message(text)


# --------------------------------------------------------------- finding the door
func _process(delta: float) -> void:
	_check -= delta
	if _check > 0.0:
		return
	_check = 0.4
	if _player == null:
		_player = get_tree().get_first_node_in_group("player")
		if _player == null:
			return
	var cam := get_viewport().get_camera_3d()
	for h in get_tree().get_nodes_in_group("hideouts"):
		var c := case_of(h.hideout_id)
		if c.state == FOUND:
			continue
		var door: Vector3 = h.door_world()
		var d := _player.global_position.distance_to(door)
		if d < FOUND_NEAR or h.player_inside():
			_found(h)
		elif c.state == CIRCLE and d < FOUND_SEEN and cam and h.has_method("tag_world"):
			var tag: Vector3 = h.tag_world()
			var look := -cam.global_basis.z
			if look.dot((tag - cam.global_position).normalized()) > 0.9 and _clear_view(cam.global_position, tag):
				_found(h)


## Nothing solid between the camera and the tag (the player's own body aside).
func _clear_view(from: Vector3, to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to + (from - to).normalized() * 0.3)
	if _player is CollisionObject3D:
		q.exclude = [(_player as CollisionObject3D).get_rid()]
	return _player.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


# --------------------------------------------------------------- save
func save_state(cfg: ConfigFile) -> void:
	var out := {}
	for id in cases:
		var c: Dictionary = cases[id]
		out[id] = {"state": c.state, "level": c.level, "cx": c.center.x, "cy": c.center.y, "notes": c.notes}
	cfg.set_value("leads", "cases", out)
	cfg.set_value("leads", "tipped", tipped.keys())
	cfg.set_value("leads", "rumour_day", rumour_day)


func load_state(cfg: ConfigFile) -> void:
	cases.clear()
	var saved: Dictionary = cfg.get_value("leads", "cases", {})
	for id in saved:
		var s: Dictionary = saved[id]
		cases[id] = {"state": int(s.state), "level": int(s.level), "center": Vector2(s.cx, s.cy), "notes": Array(s.notes)}
	tipped.clear()
	for d in cfg.get_value("leads", "tipped", []):
		tipped[d] = true
	rumour_day = int(cfg.get_value("leads", "rumour_day", 0))
	_found_raided.call_deferred()


## Saves from before leads: a hideout you already raided is found (deferred:
## the hideouts may load their own state after this).
func _found_raided() -> void:
	for h in get_tree().get_nodes_in_group("hideouts"):
		if h.cleared or not h.taken.is_empty() or not h.evidence.is_empty():
			case_of(h.hideout_id).state = FOUND
