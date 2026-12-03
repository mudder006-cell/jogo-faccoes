extends Node3D
# Câmera RTS: WASD move, botão direito/meio arrasta, roda dá zoom, Q/E gira; desce até o nível do soldado.
var cam: Camera3D
var foco := Vector3(120, 0, 300)
var yaw := 0.0
var dist := 150.0
var mapa = null
var telhados_visiveis := false
var seguindo = null           # nó do soldado visual
const DIST_MIN := 4.5
const DIST_MAX := 330.0
var arrastando := false
var _alvo_dist := 150.0

func _ready() -> void:
	cam = Camera3D.new()
	cam.far = 2000.0
	cam.near = 0.15
	cam.fov = 60.0
	add_child(cam)
	cam.current = true
	_aplica()

func pitch() -> float:
	# de cima (-65 graus) a quase horizontal (-6 graus) conforme desce
	var t := clampf((log(dist) - log(DIST_MIN)) / (log(DIST_MAX) - log(DIST_MIN)), 0.0, 1.0)
	return lerpf(-30.0, -68.0, pow(t, 0.7))

func _aplica() -> void:
	var p := deg_to_rad(pitch())
	var f := foco
	if dist < 30.0: f.y = 1.3
	var d := dist
	var pos := Vector3.ZERO
	# afasta até a câmera ficar acima do chão (>= 2,5 m) e fora de paredes
	for i in 16:
		var pi_ := deg_to_rad(pitch() - 4.0 * i)
		var off := Vector3(0, -sin(pi_) * d, cos(pi_) * d).rotated(Vector3.UP, yaw)
		pos = f + off
		pos.y = maxf(pos.y, 3.5)
		if _livre(pos) and _sem_obstaculo(f, pos): break
		d *= 1.12
	cam.global_position = pos
	cam.look_at(f, Vector3.UP)

func _livre(pos: Vector3) -> bool:
	if mapa == null: return true
	var c: Vector2i = mapa.cel(Vector2(pos.x, pos.z))
	var h: float = mapa.altura_cel[c.y * mapa.n + c.x]
	var teto := h
	if telhados_visiveis and mapa.predio[c.y * mapa.n + c.x] >= 0: teto = h + 3.0
	if pos.y > teto + 0.6: return true
	# dentro de um prédio ou de obstáculo: não vale; fora deles, vale
	return mapa.predio[c.y * mapa.n + c.x] < 0 and mapa.tipo[c.y * mapa.n + c.x] in [0, 1]

func _process(delta: float) -> void:
	dist = lerpf(dist, _alvo_dist, clampf(delta * 10.0, 0.0, 1.0))
	var v := Vector3.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): v.z -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): v.z += 1
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): v.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): v.x += 1
	if v != Vector3.ZERO:
		seguindo = null
		var vel := (12.0 + dist * 0.9) * (2.0 if Input.is_key_pressed(KEY_SHIFT) else 1.0)
		foco += v.normalized().rotated(Vector3.UP, yaw) * vel * delta
	if Input.is_key_pressed(KEY_Q): yaw += delta * 1.6
	if Input.is_key_pressed(KEY_E): yaw -= delta * 1.6
	if seguindo != null and is_instance_valid(seguindo):
		foco = foco.lerp(seguindo.position, clampf(delta * 8.0, 0.0, 1.0))
	foco.x = clampf(foco.x, 0, 400)
	foco.z = clampf(foco.z, 0, 400)
	_aplica()

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP and ev.pressed:
			_alvo_dist = clampf(_alvo_dist * 0.88, DIST_MIN, DIST_MAX)
		elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN and ev.pressed:
			_alvo_dist = clampf(_alvo_dist * 1.14, DIST_MIN, DIST_MAX)
		elif ev.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			arrastando = ev.pressed
	elif ev is InputEventMouseMotion and arrastando:
		seguindo = null
		var k := dist * 0.0022
		foco += Vector3(-ev.relative.x * k, 0, -ev.relative.y * k).rotated(Vector3.UP, yaw)

func vai_para(p: Vector3, d: float = -1.0) -> void:
	foco = p
	if d > 0.0:
		_alvo_dist = d
		dist = d
	_aplica()

func seta_dist(d: float) -> void:
	_alvo_dist = d
	dist = d

# nenhuma parede/obstáculo alto entre o foco e a câmera
func _sem_obstaculo(f: Vector3, pos: Vector3) -> bool:
	if mapa == null: return true
	var passos := int(f.distance_to(pos) / 0.8) + 1
	for k in range(1, passos):
		var q := f.lerp(pos, float(k) / passos)
		var c: Vector2i = mapa.cel(Vector2(q.x, q.z))
		var h: float = mapa.altura_cel[c.y * mapa.n + c.x]
		if telhados_visiveis and mapa.predio[c.y * mapa.n + c.x] >= 0: h += 3.0
		if q.y < h - 0.1: return false
	return true
