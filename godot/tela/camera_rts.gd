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
var _pos_vis := Vector3.ZERO
var _pos_ok := false
var _ult_zoom := -1.0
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

func _aplica(delta: float = 1.0) -> void:
	# O jogador controla foco, yaw e dist (zoom). Aqui só se calcula a posição mostrada,
	# a partir deles e sem alterá-los: sobe/afasta se houver chão, parede ou prédio no caminho.
	var f := foco
	if dist < 30.0: f.y = 1.3
	# posição desejada: só depende de foco, yaw e zoom do jogador (nunca é gravada neles)
	var p := deg_to_rad(pitch())
	var pos := f + Vector3(0, -sin(p) * dist, cos(p) * dist).rotated(Vector3.UP, yaw)
	pos.y = maxf(pos.y, 3.5)
	# só a altura mostrada sobe, se a câmera estiver sobre um prédio/obstáculo
	if mapa != null:
		var c: Vector2i = mapa.cel(Vector2(pos.x, pos.z))
		var h: float = mapa.altura_cel[c.y * mapa.n + c.x]
		if telhados_visiveis and mapa.predio[c.y * mapa.n + c.x] >= 0: h += 3.0
		pos.y = maxf(pos.y, h + 0.8)
	if not _pos_ok or delta >= 1.0:
		_pos_vis = pos
		_pos_ok = true
	else:
		_pos_vis = _pos_vis.lerp(pos, clampf(delta * 14.0, 0.0, 1.0))
	cam.global_position = _pos_vis
	cam.look_at(f, Vector3.UP)

	if not _pos_ok or delta >= 1.0:
		_pos_vis = pos
		_pos_ok = true
	else:
		_pos_vis = _pos_vis.lerp(pos, clampf(delta * 14.0, 0.0, 1.0))
	cam.global_position = _pos_vis
	cam.look_at(f, Vector3.UP)

func _process(delta: float) -> void:
	dist = lerpf(dist, _alvo_dist, clampf(delta * 10.0, 0.0, 1.0))
	if absf(dist - _alvo_dist) < 0.005: dist = _alvo_dist
	# andar: só muda foco.x/foco.z (posição no chão). Setas e WASD fazem o mesmo; nunca mexem em zoom, altura ou inclinação.
	var v := Vector3.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): v.z -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): v.z += 1
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): v.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): v.x += 1
	if v != Vector3.ZERO:
		seguindo = null
		var vel := (12.0 + _alvo_dist * 0.9) * (2.0 if Input.is_key_pressed(KEY_SHIFT) else 1.0)
		foco += v.normalized().rotated(Vector3.UP, yaw) * vel * delta
	if Input.is_key_pressed(KEY_Q): yaw += delta * 1.6
	if Input.is_key_pressed(KEY_E): yaw -= delta * 1.6
	if seguindo != null and is_instance_valid(seguindo):
		foco = foco.lerp(seguindo.position, clampf(delta * 8.0, 0.0, 1.0))
	foco.x = clampf(foco.x, 0, 400)
	foco.z = clampf(foco.z, 0, 400)
	_aplica(delta)

func _zoom(fator: float) -> void:
	_alvo_dist = clampf(_alvo_dist * fator, DIST_MIN, DIST_MAX)

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		if ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			# um passo por evento (só ao apertar), no máximo ~20 por segundo
			var agora := Time.get_ticks_msec() / 1000.0
			if ev.pressed and agora - _ult_zoom >= 0.05:
				_ult_zoom = agora
				_zoom(0.88 if ev.button_index == MOUSE_BUTTON_WHEEL_UP else 1.14)
		elif ev.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			arrastando = ev.pressed
	elif ev is InputEventMagnifyGesture:
		_zoom(1.0 / clampf(ev.factor, 0.8, 1.25))
	elif ev is InputEventMouseMotion and arrastando:
		seguindo = null
		var k := _alvo_dist * 0.0022
		foco += Vector3(-ev.relative.x * k, 0, -ev.relative.y * k).rotated(Vector3.UP, yaw)

func vai_para(p: Vector3, d: float = -1.0) -> void:
	foco = p
	if d > 0.0:
		_alvo_dist = clampf(d, DIST_MIN, DIST_MAX)
		dist = _alvo_dist
	_pos_ok = false
	_aplica()

func seta_dist(d: float) -> void:
	_alvo_dist = clampf(d, DIST_MIN, DIST_MAX)
	dist = _alvo_dist
	_pos_ok = false
