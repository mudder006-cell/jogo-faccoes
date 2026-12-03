extends SceneTree
# Capturas de cenas montadas: bala em muro, soldado em janela alta, RPG abrindo buraco. Precisa de tela (xvfb).
const K = preload("res://sim/constantes.gd")
var cena
var pasta := "/tmp"

func quadros(n: int) -> void:
	for i in n: await process_frame

func espera(seg: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0: await process_frame

func salva(nome: String) -> void:
	await quadros(3)
	root.get_viewport().get_texture().get_image().save_png(pasta + "/" + nome)
	print("salvou ", nome)

func poe(s, p: Vector2, andar: int = 0) -> void:
	s.pos = p; s.andar = andar; s.caminho = []; s.ordem = {"tipo": "manter"}
	var v = cena.visuais[s.id]
	v.pos_ant = p; v.pos_atu = p; v.position.y = andar * 3.2

func manda_eventos() -> void:
	for e in cena.m.eventos:
		if e.t != "texto" and e.t != "fim": cena.efeitos.evento(e)
	cena.m.eventos.clear()

func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("pasta="): pasta = a.substr(6)
	cena = load("res://tela/principal.tscn").instantiate()
	root.add_child(cena)
	await quadros(2)
	cena.pausado = true
	cena.semente_mapa = 100
	cena.nova_partida(true)
	cena.efeitos.iniciar(cena.camera)
	cena.modo_ordem = false
	var m = cena.m
	var mp = m.mapa
	# casa de 2+ andares com janela de cima, de frente para uma rua livre em x
	var ed_ok = null
	var cp_ok := -1
	for i in mp.covers.size():
		var cp = mp.covers[i]
		if cp.tipo == "janela" and cp.get("andar", 0) >= 1 and cp.dir.x != 0.0:
			var alvo_c := Vector2i(cp.c.x + int(cp.dir.x) * 12, cp.c.y)
			var mid := Vector2i(cp.c.x + int(cp.dir.x) * 6, cp.c.y)
			if mp.anda(alvo_c) and mp.anda(mid) and mp.anda(Vector2i(cp.c.x + int(cp.dir.x) * 3, cp.c.y)):
				cp_ok = i; break
	var cp = mp.covers[cp_ok]
	var janela_pos: Vector2 = cp.pos
	var lado: float = cp.dir.x
	# --- 1) soldado vermelho em janela alta atira num azul na rua ---
	var verm = m.soldados[20]
	var azul = m.soldados[3]
	poe(verm, janela_pos, cp.get("andar", 1))
	verm.postura = 0
	poe(azul, janela_pos + Vector2(lado * 24.0, 0))
	azul.postura = 1
	# esconde os demais longe
	for s in m.soldados:
		if s != verm and s != azul:
			s.vivo = false
	cena.visuais[verm.id].visible = true
	var meio: Vector2 = (janela_pos + azul.pos) * 0.5
	cena.camera.vai_para(Vector3(janela_pos.x + lado * 6.0, 0, janela_pos.y), 20.0)
	cena.camera.yaw = lado * PI / 2.0 - lado * 0.5
	cena.visual_mundo.telhados.visible = false
	await quadros(3)
	for k in 3:
		m.dispara(verm, azul, azul.pos)
		azul.vida = 100.0; azul.ferido = false
	manda_eventos()
	await salva("captura4-soldado-em-janela-alta.png")
	# --- 2) bala batendo em muro baixo ---
	var muro_c := Vector2i(-1, -1)
	for y in range(20, 180):
		for x in range(20, 180):
			if mp.tipo[y * mp.n + x] == 6 and mp.anda(Vector2i(x - 6, y)) and mp.anda(Vector2i(x + 2, y)) and mp.anda(Vector2i(x - 1, y)) and mp.anda(Vector2i(x + 1, y)) and mp.tipo[y * mp.n + x - 1] != 6 and mp.tipo[y * mp.n + x + 1] != 6:
				muro_c = Vector2i(x, y); break
		if muro_c.x >= 0: break
	var atirador = m.soldados[3]
	var alvo = m.soldados[20]
	alvo.vivo = true; atirador.vivo = true
	poe(atirador, mp.centro(Vector2i(muro_c.x - 6, muro_c.y)))
	poe(alvo, mp.centro(Vector2i(muro_c.x + 1, muro_c.y)))
	atirador.postura = 0; alvo.postura = 1
	alvo.vida = 100.0
	cena.camera.vai_para(Vector3(mp.centro(muro_c).x, 0, mp.centro(muro_c).y), 14.0)
	cena.camera.yaw = -0.9
	await quadros(3)
	for k in 3:
		m.dispara(atirador, alvo, alvo.pos)
		alvo.vida = 100.0; alvo.ferido = false; alvo.vivo = true
	manda_eventos()
	await salva("captura5-bala-batendo-no-muro.png")
	# --- 3) RPG abre buraco na parede de uma casa ---
	var casa = null
	for ed in mp.edificios:
		var r: Rect2i = ed.rect
		var y: int = r.position.y + r.size.y / 2
		var cw := Vector2i(r.position.x, y)
		if ed.andares == 1 and mp.anda(Vector2i(r.position.x - 12, y)) and mp.anda(Vector2i(r.position.x + 1, y)) and mp.tipo_em(cw) == 2:
			casa = [ed, cw, y]; break
	var cw: Vector2i = casa[1]
	var at = m.soldados[5]
	var dentro = m.soldados[21]
	at.vivo = true; dentro.vivo = true
	at.foguetes = 9
	poe(at, mp.centro(Vector2i(cw.x - 12, cw.y)))
	poe(dentro, mp.centro(Vector2i(cw.x + 2, cw.y)))
	dentro.postura = 1
	cena.camera.vai_para(Vector3(mp.centro(cw).x - 2, 0, mp.centro(cw).y), 22.0)
	cena.camera.yaw = 0.7
	cena.camera.seguindo = null
	cena.camera.yaw = -PI / 2.0 + 0.5
	var n := 0
	while mp.tipo_em(cw) != 9 and n < 8:
		dentro.vida = 100.0; dentro.ferido = false; dentro.vivo = true
		m.lanca_explosivo(at, dentro.pos, true)
		manda_eventos()
		n += 1
		await espera(0.5)
	await espera(1.6)
	dentro.vida = 100.0; dentro.vivo = true
	m.lanca_explosivo(at, dentro.pos, true)
	manda_eventos()
	await espera(0.55)
	await salva("captura6-rpg-buraco-na-parede.png")
	print("foguetes até abrir o buraco: ", n, "; tipo da parede agora: ", mp.tipo_em(cw), " (9 = buraco)")
	quit()
