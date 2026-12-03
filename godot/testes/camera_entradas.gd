extends SceneTree
# Simula entradas (WASD, Q/E, arrastar, roda, touchpad) e registra dist/altura/inclinação. Sem entrada, nada se mexe.
var cena
func tecla(k: int, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)
func quadros(n: int) -> void:
	for i in n: await process_frame
func estado() -> Array:
	var c = cena.camera
	return [snappedf(c._alvo_dist, 0.01), snappedf(c.dist, 0.01), snappedf(c.cam.global_position.y, 0.01), snappedf(c.pitch(), 0.01), snappedf(c.yaw, 0.01), snappedf(c.foco.x, 0.1), snappedf(c.foco.z, 0.1)]
func _init() -> void:
	cena = load("res://tela/principal.tscn").instantiate()
	root.add_child(cena)
	await process_frame
	await process_frame
	cena.pausado = true
	var res := []
	var ok := true
	for lugar in [["campo aberto", Vector3(200, 0, 40), 40.0], ["entre prédios", Vector3(104, 0, 100), 40.0], ["entre prédios, zoom curto", Vector3(104, 0, 100), 10.0]]:
		cena.camera.vai_para(lugar[1], lugar[2])
		await quadros(120)
		var base := estado()
		var passos := [
			["segurar W", func(): tecla(KEY_W, true), func(): tecla(KEY_W, false)],
			["segurar D", func(): tecla(KEY_D, true), func(): tecla(KEY_D, false)],
			["segurar S", func(): tecla(KEY_S, true), func(): tecla(KEY_S, false)],
			["segurar A", func(): tecla(KEY_A, true), func(): tecla(KEY_A, false)],
			["setas cima", func(): tecla(KEY_UP, true), func(): tecla(KEY_UP, false)],
			["setas baixo", func(): tecla(KEY_DOWN, true), func(): tecla(KEY_DOWN, false)],
			["setas esquerda+direita+cima, Shift", func(): tecla(KEY_SHIFT, true); tecla(KEY_LEFT, true); tecla(KEY_UP, true), func(): tecla(KEY_SHIFT, false); tecla(KEY_LEFT, false); tecla(KEY_UP, false)],
			["W+D combinados", func(): tecla(KEY_W, true); tecla(KEY_D, true), func(): tecla(KEY_W, false); tecla(KEY_D, false)],
			["segurar Q", func(): tecla(KEY_Q, true), func(): tecla(KEY_Q, false)],
			["segurar E", func(): tecla(KEY_E, true), func(): tecla(KEY_E, false)],
			["arrastar botão direito", func(): _arrasta(MOUSE_BUTTON_RIGHT, true), func(): _arrasta(MOUSE_BUTTON_RIGHT, false)],
			["arrastar botão do meio", func(): _arrasta(MOUSE_BUTTON_MIDDLE, true), func(): _arrasta(MOUSE_BUTTON_MIDDLE, false)],
			["touchpad: 30 eventos de roda pequenos", func(): _roda(30), func(): pass],
			["pan gesture", func(): _pan(), func(): pass],
		]
		for p in passos:
			var antes := estado()
			p[1].call()
			await quadros(40)
			p[2].call()
			await quadros(120)
			var depois := estado()
			await quadros(200)
			var parado := estado()
			var instavel: bool = parado != depois
			var anda: bool = p[0] in ["segurar W", "segurar D", "segurar S", "segurar A", "setas cima", "setas baixo", "W+D combinados"] or p[0].begins_with("setas esq") or p[0].begins_with("arrastar")
			if anda and (depois[0] != antes[0] or depois[1] != antes[1] or depois[3] != antes[3] or depois[4] != antes[4]):
				instavel = true
			if instavel: ok = false
			res.append({"lugar": lugar[0], "entrada": p[0], "antes[alvo_zoom,zoom,altura,incl,yaw,x,z]": antes, "depois": depois, "200_quadros_depois": parado, "instavel": instavel})
			print(lugar[0], " | ", p[0], " | antes ", antes, " | depois ", depois, " | instável: ", instavel)
	var f := FileAccess.open("res://testes/camera_resultado.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"ok": ok, "casos": res}, "  "))
	print("TUDO ESTAVEL ", ok)
	quit()
func _arrasta(botao: int, down: bool) -> void:
	var b := InputEventMouseButton.new()
	b.button_index = botao
	b.pressed = down
	cena.camera._unhandled_input(b)
	if down:
		for i in 20:
			var m := InputEventMouseMotion.new()
			m.relative = Vector2(5, 3)
			cena.camera._unhandled_input(m)
func _roda(n: int) -> void:
	for i in n:
		var b := InputEventMouseButton.new()
		b.button_index = MOUSE_BUTTON_WHEEL_UP
		b.pressed = true
		b.factor = 0.1
		cena.camera._unhandled_input(b)
func _pan() -> void:
	var g := InputEventPanGesture.new()
	g.delta = Vector2(0, 5)
	cena.camera._unhandled_input(g)
