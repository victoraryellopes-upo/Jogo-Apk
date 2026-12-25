extends CharacterBody3D
## Movimentação, câmera em terceira pessoa, mira travada e combate com fogo.

const Rig = preload("res://scripts/rig.gd")
const Fire = preload("res://scripts/fire.gd")

var world: Node3D
var hud: CanvasLayer
var rig: Node3D
var yaw := 0.0
var pitch := -0.18
var cam_pivot: Node3D
var arm: SpringArm3D
var cam: Camera3D
var hp := 100.0
var chi := 100.0
var state := "move"
var t := 0.0
var combo := 0
var queued := false
var fired := false
var charge := 0.0
var lock: Node3D
var sensitivity := 1.0
var shake := 0.0
var facing := PI
var character := "naia"
var stick := Vector2.ZERO        # joystick virtual
var held := {}                   # botões virtuais mantidos

# golpe leve: [animação, velocidade, instante do impacto, duração, dano]
const COMBO = [["Jab", 1.15, 0.20, 0.50, 9.0], ["Cross", 1.15, 0.24, 0.56, 12.0], ["Kick", 1.35, 0.30, 0.82, 22.0]]

func _ready() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.7
	col.shape = cap
	col.position.y = 0.85
	add_child(col)
	collision_layer = 2
	collision_mask = 1 | 4 | 8   # cenário, postes e pessoas
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	rig = Rig.new()
	add_child(rig)
	set_character(character)
	cam_pivot = Node3D.new()
	cam_pivot.top_level = true
	cam_pivot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(cam_pivot)
	arm = SpringArm3D.new()
	arm.spring_length = 3.9
	arm.margin = 0.2
	var s := SphereShape3D.new()
	s.radius = 0.2
	arm.shape = s
	arm.collision_mask = 1
	cam_pivot.add_child(arm)
	cam = Camera3D.new()
	cam.fov = 62
	cam.h_offset = 0.35
	arm.add_child(cam)
	cam.current = true
	cam_pivot.position = Vector3(0, 1.6, 13)

func set_character(n: String) -> void:
	character = n
	rig.setup(n)

func display_name() -> String:
	return "Naia" if character == "naia" else "Kael"

func look(rel: Vector2) -> void:
	yaw -= rel.x * 0.0035 * sensitivity
	pitch = clamp(pitch - rel.y * 0.003 * sensitivity, -1.0, 0.45)

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look(e.relative)
	elif e is InputEventMouseButton and e.device != InputEvent.DEVICE_ID_EMULATION:
		if e.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
			action("light")
		elif e.button_index == MOUSE_BUTTON_RIGHT:
			action("heavy") if e.pressed else release("heavy")
	elif e is InputEventKey and not e.echo:
		var m := {KEY_J: "light", KEY_K: "heavy", KEY_Q: "special", KEY_SPACE: "jump", KEY_C: "dodge", KEY_CTRL: "dodge",
			KEY_F: "guard", KEY_TAB: "lock", KEY_R: "switch", KEY_E: "interact"}
		if m.has(e.physical_keycode):
			action(m[e.physical_keycode]) if e.pressed else release(m[e.physical_keycode])

func action(a: String) -> void:
	match a:
		"light":
			if state == "move":
				_attack(0)
			elif state == "light" and t > 0.1:
				queued = true
		"heavy":
			held["heavy"] = true
			if state == "move" and is_on_floor() and chi >= 20:
				_enter("charge")
				charge = 0.0
				rig.restart("Charge")
		"special":
			if state in ["move", "light"] and is_on_floor():
				if chi >= 45:
					chi -= 45
					_enter("arc")
					rig.restart("Arc", 1.1)
					_face_target()
				elif hud:
					hud.toast("Energia insuficiente")
		"jump":
			if state == "move" and is_on_floor():
				velocity.y = 5.6
				rig.restart("JumpStart", 1.6)
		"dodge":
			if state != "dodge" and state != "hit" and chi >= 10:
				chi -= 10
				var d := _input_dir()
				if d == Vector3.ZERO:
					d = Vector3(sin(facing), 0, cos(facing))
				facing = atan2(d.x, d.z)
				_enter("dodge")
				rig.restart("Roll", rig.length("Roll") / 0.7)
				Fire.burst(get_parent(), global_position + Vector3(0, .25, 0), 0.5)
		"guard":
			held["guard"] = true
		"lock":
			lock = null if lock else _nearest(null)
		"switch":
			if lock:
				lock = _nearest(lock)
		"interact":
			for n in get_tree().get_nodes_in_group("npc"):
				if n.global_position.distance_to(global_position) < 2.6:
					n.talk()
					break

func release(a: String) -> void:
	held.erase(a)
	if a == "heavy" and state == "charge":
		_blast()

func _enter(s: String) -> void:
	state = s
	t = 0.0
	fired = false
	queued = false

func _attack(i: int) -> void:
	combo = i
	_enter("light")
	_face_target()
	rig.restart(COMBO[i][0], COMBO[i][1])

func _blast() -> void:
	chi -= 20
	_enter("blast")
	_face_target()
	rig.restart("Blast")

func _face_target() -> void:
	var tgt: Node3D = lock if lock else _nearest(null, 7.0)
	if tgt:
		var d := tgt.global_position - global_position
		facing = atan2(d.x, d.z)
	else:
		facing = atan2(-sin(yaw), -cos(yaw))

func _nearest(skip: Node3D, reach := 18.0) -> Node3D:
	var list: Array = get_tree().get_nodes_in_group("target").filter(func(n): return n.alive() and n.global_position.distance_to(global_position) < reach)
	if list.is_empty():
		return null
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var score := func(n): return n.global_position.distance_to(global_position) - 4.0 * fwd.dot((n.global_position - global_position).normalized())
	list.sort_custom(func(a, b): return score.call(a) < score.call(b))
	if skip:
		return list[(list.find(skip) + 1) % list.size()]
	return list[0]

func _input_dir() -> Vector3:
	var v := stick
	if v == Vector2.ZERO:
		v.x = float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
		v.y = float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
		v = v.normalized() * (1.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 0.75)
	return Basis(Vector3.UP, yaw) * Vector3(v.x, 0, v.y)

func _physics_process(dt: float) -> void:
	t += dt
	if not is_on_floor():
		velocity.y -= 15.0 * dt
	chi = min(100.0, chi + (7.0 if state == "guard" else 14.0) * dt)
	var want := Vector3.ZERO
	var fwd := Vector3(sin(facing), 0, cos(facing))
	match state:
		"move":
			var d := _input_dir()
			var m: float = min(d.length(), 1.0)
			var speed := 0.0
			if m > 0.05:
				speed = 6.8 if m > 0.93 else (4.2 if m > 0.45 else 1.6)
				want = d.normalized() * speed
				facing = lerp_angle(facing, atan2(d.x, d.z), 1.0 - exp(-12 * dt))
			if lock and speed < 5:
				var to := lock.global_position - global_position
				facing = lerp_angle(facing, atan2(to.x, to.z), 1.0 - exp(-10 * dt))
			if not is_on_floor():
				rig.play("JumpAir", 0.25)
			elif velocity.y <= 0.01:
				if speed > 5: rig.play("Sprint")
				elif speed > 3: rig.play("Run")
				elif speed > 0: rig.play("Walk")
				else: rig.play("Idle", 0.25)
				if held.has("guard"):
					_enter("guard")
		"guard":
			rig.play("Guard", 0.12)
			if lock:
				var to := lock.global_position - global_position
				facing = atan2(to.x, to.z)
			want = _input_dir() * 1.2
			if not held.has("guard"):
				_enter("move")
		"light":
			var c: Array = COMBO[combo]
			want = fwd * (2.2 if t < c[2] else 0.0)
			if t >= c[2] and not fired:
				fired = true
				if combo == 2:
					Fire.arc(get_parent(), global_position + Vector3(0, 1.15, 0), facing, 2.1, 1.7)
					_hit_cone(2.8, 0.35, c[4])
				else:
					var hand: Vector3 = rig.bone_pos("hand_l" if combo == 0 else "hand_r")
					Fire.bolt(get_parent(), hand, _aim(hand), c[4], 0.7)
				shake = 0.04
			if queued and t > c[2] + 0.08 and combo < 2:
				_attack(combo + 1)
			elif t >= c[3]:
				_enter("move")
		"charge":
			charge = min(1.0, charge + dt / 1.1)
			var mid: Vector3 = (rig.bone_pos("hand_l") + rig.bone_pos("hand_r")) * 0.5
			if Engine.get_physics_frames() % 5 == 0:
				Fire.glow(get_parent(), rig.bone_pos("hand_l"), 0.12 + charge * 0.2)
				Fire.glow(get_parent(), rig.bone_pos("hand_r"), 0.12 + charge * 0.2)
			if charge >= 1.0 and Engine.get_physics_frames() % 12 == 0:
				Fire.burst(get_parent(), mid, 0.3)
		"blast":
			if t >= 0.14 and not fired:
				fired = true
				var from: Vector3 = (rig.bone_pos("hand_l") + rig.bone_pos("hand_r")) * 0.5
				Fire.bolt(get_parent(), from, _aim(from), 20.0 + 30.0 * charge, 1.0 + charge * 0.9)
				shake = 0.08 + charge * 0.1
				velocity -= fwd * 2.0
			if t >= rig.length("Blast"):
				_enter("move")
		"arc":
			if t >= 0.42 and not fired:
				fired = true
				Fire.arc(get_parent(), global_position + Vector3(0, 1.1, 0), facing, 3.6, 3.6)
				Fire.wave(get_parent(), global_position)
				_hit_cone(4.5, -0.3, 35.0)
				shake = 0.2
			if t >= 1.05:
				_enter("move")
		"dodge":
			want = fwd * 7.0 * (1.0 - t / 0.9)
			if t >= 0.66:
				_enter("move")
		"hit":
			if t >= 0.4:
				_enter("move")
	var k := 1.0 - exp(-(14.0 if is_on_floor() else 3.0) * dt)
	velocity.x = lerp(velocity.x, want.x, k)
	velocity.z = lerp(velocity.z, want.z, k)
	move_and_slide()
	rig.rotation.y = facing
	_keep_inside()

# rede de segurança: quem cair ou sair do mapa volta para a entrada da vila
func _keep_inside() -> void:
	if global_position.y < -8.0 or absf(global_position.x) > 72.0 or absf(global_position.z) > 72.0:
		teleport(Vector3(0, world.height(0, 13) + 0.1, 13))

func teleport(to: Vector3) -> void:
	global_position = to
	velocity = Vector3.ZERO
	reset_physics_interpolation()
	cam_pivot.global_position = to + Vector3(0, 1.55, 0)

func _aim(from: Vector3) -> Vector3:
	var tgt: Node3D = lock if lock else _nearest(null, 12.0)
	var fwd := Vector3(sin(facing), 0, cos(facing))
	if tgt:
		var d := tgt.global_position + Vector3(0, 1.1, 0) - from
		if d.normalized().dot(fwd) > 0.7:
			return d.normalized()
	return fwd

func _hit_cone(reach: float, min_dot: float, dmg: float) -> void:
	var fwd := Vector3(sin(facing), 0, cos(facing))
	for n in get_tree().get_nodes_in_group("target"):
		var d: Vector3 = n.global_position - global_position
		if d.length() < reach and d.normalized().dot(fwd) > min_dot:
			n.damage(dmg, d.normalized())

func _process(dt: float) -> void:
	if lock and (not is_instance_valid(lock) or not lock.alive() or lock.global_position.distance_to(global_position) > 22):
		lock = null
	if lock:
		var d := lock.global_position - global_position
		yaw = lerp_angle(yaw, atan2(-d.x, -d.z), 1.0 - exp(-6 * dt))
	cam_pivot.global_position = cam_pivot.global_position.lerp(get_global_transform_interpolated().origin + Vector3(0, 1.55, 0), 1.0 - exp(-14 * dt))
	cam_pivot.rotation = Vector3(pitch, yaw, 0)
	shake = max(0.0, shake - dt * 0.6)
	cam.v_offset = randf_range(-shake, shake)
