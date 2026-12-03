class_name Contractor
extends Node3D
## The contractor: a fixer who hangs about on the corner by spawn and hands
## out the day's odd jobs (see scripts/life/daily_jobs.gd). Walk up, press E,
## pick a job with 1 or 2. He pays the moment it's done.
##
## His look is a first guess awaiting Antonio's OK: tweed flat cap, waxed
## olive work coat, grey stubble, brown work trousers and boots, a clipboard
## with the day's jobs. Recolour lives in tools/hero/palette.py ("contractor").

const ATLAS := preload("res://models/hero/contractor_atlas.png")
const CAP := Color(0.33, 0.29, 0.24)
const CAP_DARK := Color(0.24, 0.21, 0.18)
const BOARD := Color(0.46, 0.33, 0.2)
const PAPER := Color(0.86, 0.84, 0.76)
const CLIP := Color(0.55, 0.56, 0.58)

const REACH := 2.4
const GREET_RANGE := 7.0
const GREET_COOLDOWN := 45.0

var player: Node3D
var jobs: DailyJobs
var menu_open := false

var _body: Dictionary
var _hud: Node
var _greet_cd := 0.0
var _yaw := 0.0
var _body_yaw := 0.0


func _ready() -> void:
	add_to_group("interactables")
	add_to_group("contractor")
	_build()


func _build() -> void:
	var man := Node3D.new()
	man.name = "Contractor"
	add_child(man)
	_body = Humanoid.build(man, ATLAS)
	_body.anim.speed_scale = 0.8           # an unhurried idle
	# Flat cap: a soft crown pulled forward and a short stiff peak.
	var head: Node3D = _body.head
	var cap := Node3D.new()
	cap.position = Vector3(0, 0.19, 0.0)
	cap.rotation.x = 0.08                  # crown pulled forward over the brow
	head.add_child(cap)
	Humanoid._box(cap, Vector3(0.232, 0.06, 0.262), Vector3(0, 0.0, 0.0), CAP)            # band, snug on the hair
	Humanoid._box(cap, Vector3(0.22, 0.05, 0.24), Vector3(0, 0.045, 0.015), CAP.lightened(0.07))  # soft crown
	Humanoid._box(cap, Vector3(0.2, 0.016, 0.07), Vector3(0, -0.02, 0.158), CAP_DARK)    # short peak
	Humanoid._box(cap, Vector3(0.026, 0.01, 0.026), Vector3(0, 0.074, 0.03), CAP_DARK)    # button
	# Clipboard in his left hand (hand bone: +Y down the fingers, +Z out of the palm side).
	var board := Node3D.new()
	board.position = Vector3(0.0, 0.1, 0.03)
	board.rotation = Vector3(0.0, 0.0, 0.1)
	(_body.hand_l as Node3D).add_child(board)
	Humanoid._box(board, Vector3(0.012, 0.3, 0.22), Vector3.ZERO, BOARD)
	Humanoid._box(board, Vector3(0.006, 0.26, 0.19), Vector3(0.008, -0.01, 0), PAPER)
	Humanoid._box(board, Vector3(0.02, 0.03, 0.08), Vector3(0.006, 0.14, 0), CLIP)
	for k in 4:   # pencilled job lines
		Humanoid._box(board, Vector3(0.002, 0.008, 0.14), Vector3(0.012, 0.08 - k * 0.045, -0.01), Color(0.35, 0.34, 0.32))
	# Bullets stop on him like on a wall (no harming the contractor for now).
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	body.add_child(shape)
	add_child(body)


func _process(delta: float) -> void:
	if _hud == null:
		_hud = get_tree().get_first_node_in_group("hud")
	_greet_cd = maxf(_greet_cd - delta, 0.0)
	if player == null:
		return
	var to := player.global_position - global_position
	var fwd := -global_basis.z
	var dist := Vector2(to.x, to.z).length()
	# Turns to face you when you're close, within reason.
	var want := 0.0
	if dist < 9.0 and to.dot(fwd) > -1.0:
		var local := global_basis.inverse() * to
		want = clampf(atan2(-local.x, -local.z), -1.4, 1.4)
	_yaw = lerp_angle(_yaw, want, minf(1.0, delta * 3.0))
	# Eyes, head and chest turn first; only a big turn moves the feet.
	var twist := clampf(_yaw, -0.7, 0.7)
	_body_yaw = lerp_angle(_body_yaw, _yaw - twist, minf(1.0, delta * 1.5))
	(_body.root as Node3D).rotation.y = _body_yaw
	(_body.flinch as HitFlinch).drive.y = (_yaw - _body_yaw) / 1.1
	if dist < GREET_RANGE and _greet_cd <= 0.0 and not player.dead and player.vehicle == null:
		_greet_cd = GREET_COOLDOWN
		if jobs and jobs.open_count() > 0:
			_say("HEY, DETECTIVE. GOT WORK IF YOU WANT IT.")
		else:
			_say("NOTHING MORE TODAY. COME BACK TOMORROW.")
	if menu_open and dist > REACH + 1.0:
		close_menu()


# --- interactable --------------------------------------------------------------
func interact_prompt(p: Node3D) -> String:
	player = p
	if menu_open or p.vehicle != null or p.global_position.distance_to(global_position) > REACH:
		return ""
	return "E  TALK"


func interact(p: Node3D) -> void:
	player = p
	menu_open = true
	p.menu = self
	Sfx.play(self, "swap", null, -10.0)
	if jobs.open_count() == 0 and jobs.active_jobs().is_empty():
		_say("THAT'S ALL I GOT TODAY. COME BACK TOMORROW.")


func close_menu() -> void:
	menu_open = false
	if player and player.menu == self:
		player.menu = null


func menu_title() -> String:
	return "JOBS"


## The day's jobs, for the HUD: [{key, name, detail, price, affordable, status}]
func menu_entries() -> Array:
	var out := []
	for i in jobs.jobs.size():
		var j: Dictionary = jobs.jobs[i]
		var status := ""
		if j.status == DailyJobs.Status.ACTIVE:
			status = "ON IT"
		elif j.status == DailyJobs.Status.DONE:
			status = "DONE"
		out.append({"key": str(i + 1), "name": j.title, "detail": j.detail, "price": j.reward,
				"affordable": j.status == DailyJobs.Status.OPEN, "status": status})
	return out


func menu_footer() -> String:
	var left := ceili(jobs.day_left)
	return "NEW JOBS IN %d:%02d" % [left / 60, left % 60]


## Called by the player while the menu is open. Returns true if used.
func menu_input(event: InputEvent) -> bool:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return false
	match event.physical_keycode:
		KEY_1:
			_take(0)
		KEY_2:
			_take(1)
		KEY_E, KEY_BACKSPACE:
			close_menu()
		_:
			return false
	return true


func _take(i: int) -> void:
	var j: Dictionary = jobs.jobs[i]
	if j.status == DailyJobs.Status.DONE:
		_say("YOU ALREADY DID THAT ONE. TOMORROW.")
		return
	if j.status == DailyJobs.Status.ACTIVE:
		_say("WHAT ARE YOU STILL DOING HERE?")
		return
	jobs.take(i)
	Sfx.play(self, "register", null, -10.0)
	if j.kind == "crew":
		_say("%d OF THEM, %s. MAKE THEM GO AWAY. $%d." % [j.size, j.where, j.reward])
	else:
		_say("TAKE THIS TO THE DOOR AT %s. DON'T OPEN IT. $%d." % [j.where, j.reward])
	close_menu()


func _say(text: String) -> void:
	if _hud and _hud.has_method("subtitle"):
		_hud.subtitle("CONTRACTOR", text)
