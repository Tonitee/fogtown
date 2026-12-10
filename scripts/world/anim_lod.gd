class_name AnimLod
extends Node
## Stops animating people nobody can see (Antonio 2026-12-10, "sleep things
## that are far away").
##
## Every animated body (a Skeleton3D and its AnimationPlayer: neighbours,
## guards, the dog, shop clerks, mannequins...) used to be posed every frame
## wherever it was in the city: ~90 of them, ~60% of the game's script time.
## Now a body only animates while it could be on screen: shown, and within
## its draw distance of the camera (Graphics / EnvProps.VIEW_DISTANCE, where
## the fog has swallowed it). Past that its skeleton and animation player
## pause where they are and pick up again as you come back. The person's own
## script keeps running (neighbours keep hours, guards keep patrolling): only
## the pose stops.
##
## Bodies that never move (mannequins, clothes on hangers) are posed once and
## then frozen for good: freeze().
##
## The player's own body is never touched, nor bodies in their own little
## previews (wardrobe, character screen), which have their own viewports.

## Extra metres past the draw distance before a body goes to sleep, and
## where it wakes (a little closer, so one standing on the line doesn't flip).
const SLEEP_MARGIN := 10.0
const WAKE_MARGIN := 5.0
## How often the bodies are checked, s.
const CHECK_EVERY := 0.25

static var me: AnimLod
## Bodies that are sleeping right now / were checked last time (for tests).
static var asleep := 0
static var bodies := 0

## skeleton -> {anim: AnimationPlayer or null, awake: bool}
var _bodies := {}
var _t := 0.0


func _ready() -> void:
	me = self
	get_tree().node_added.connect(_on_added)
	_scan(get_tree().root)


func _exit_tree() -> void:
	if me == self:
		me = null


## Poses a body once and stops it for good (mannequins, hanging clothes):
## `node` is anything inside the body (its holder, skeleton or model). The
## next check (a quarter second on, once the paused clip and the arm
## modifiers have settled) keeps the pose as it is.
static func freeze(node: Node) -> void:
	var sks := node.find_children("*", "Skeleton3D", true, false)
	if node is Skeleton3D:
		sks.append(node)
	for sk in sks:
		sk.set_meta("anim_lod_frozen", true)


func _on_added(n: Node) -> void:
	if n is Skeleton3D:
		_add.call_deferred(n)


func _scan(n: Node) -> void:
	if n is Skeleton3D:
		_add(n)
	for c in n.get_children():
		_scan(c)


func _add(sk: Skeleton3D) -> void:
	if not is_instance_valid(sk) or not sk.is_inside_tree() or _bodies.has(sk):
		return
	if sk.get_viewport() != GameView.vp and sk.get_viewport() != get_tree().root:
		return                       # a preview in its own viewport
	var n: Node = sk
	while n:
		if n.is_in_group("player"):
			return
		n = n.get_parent()
	_bodies[sk] = {"anim": _anim_of(sk), "awake": true}
	sk.tree_exiting.connect(func() -> void: _bodies.erase(sk), CONNECT_ONE_SHOT)


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = CHECK_EVERY
	var cam := GameView.vp.get_camera_3d() if GameView.vp else get_viewport().get_camera_3d()
	if cam == null:
		return
	var at := cam.global_position
	var reach := EnvProps.VIEW_DISTANCE * (Graphics.LOW_RANGE if Graphics.low() else 1.0)
	var sleep2 := (reach + SLEEP_MARGIN) * (reach + SLEEP_MARGIN)
	var wake2 := (reach + WAKE_MARGIN) * (reach + WAKE_MARGIN)
	var n_asleep := 0
	for sk in _bodies.keys():
		if not is_instance_valid(sk):
			_bodies.erase(sk)
			continue
		var b: Dictionary = _bodies[sk]
		if sk.has_meta("anim_lod_frozen"):
			if b.awake:
				b.awake = false
				_set_awake(sk, b.anim, false)
			n_asleep += 1
			continue
		var d2: float = at.distance_squared_to(sk.global_position)
		var want: bool = sk.is_visible_in_tree() and d2 < (wake2 if not b.awake else sleep2)
		if want != b.awake:
			b.awake = want
			if b.anim == null or not is_instance_valid(b.anim):
				b.anim = _anim_of(sk)
			_set_awake(sk, b.anim, want)
		if not b.awake:
			n_asleep += 1
	asleep = n_asleep
	bodies = _bodies.size()


static func _set_awake(sk: Skeleton3D, anim: AnimationPlayer, on: bool) -> void:
	var mode := Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	sk.process_mode = mode
	if anim and is_instance_valid(anim):
		anim.process_mode = mode


## The AnimationPlayer that poses this skeleton: in the imported model it is
## a sibling of the armature, a level or two up.
static func _anim_of(sk: Skeleton3D) -> AnimationPlayer:
	var n := sk.get_parent()
	for i in 3:
		if n == null:
			return null
		for c in n.get_children():
			if c is AnimationPlayer:
				return c
		n = n.get_parent()
	return null
