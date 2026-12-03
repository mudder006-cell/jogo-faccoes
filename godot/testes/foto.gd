extends SceneTree
# Tira capturas de tela (precisa de tela/xvfb). Uso: ... --script res://testes/foto.gd -- pasta=/caminho
const K = preload("res://sim/constantes.gd")
var cena

func avanca(seg: float, mostra_efeitos: bool = false) -> void:
	var n := int(seg / K.DT)
	for i in n:
		cena.m.passo()
		for v in cena.visuais: v.passo_sim()
		if mostra_efeitos and i > n - 16:
			for e in cena.m.eventos:
				if e.t != "texto" and e.t != "fim": cena.efeitos.evento(e)
		else:
			for e in cena.m.eventos:
				if e.t == "texto": cena.hud.mensagem(e.msg)
		cena.m.eventos.clear()

func salva(nome: String) -> void:
	for i in 6: await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(nome)
	print("salvou ", nome, " ", img.get_size())

func _init() -> void:
	var pasta := "/tmp"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("pasta="): pasta = a.substr(6)
	cena = load("res://tela/principal.tscn").instantiate()
	root.add_child(cena)
	await process_frame
	await process_frame
	cena.pausado = true
	cena.semente_mapa = 100
	cena.nova_partida(true)
	cena.efeitos.iniciar(cena.camera)
	cena.q_ordem = 35
	cena.m.ordem_do_jogador(35)
	cena.modo_ordem = false
	avanca(150.0)
	cena._process(0.016)
	cena.camera.vai_para(Vector3(150, 0, 270), 230.0)
	cena.camera.yaw = 0.0
	await salva(pasta + "/captura1-visao-geral.png")
	# combate de perto: o azul em combate com mais fogo
	avanca(40.0, true)
	var alvo = null
	var melhor := -1.0
	for s in cena.m.soldados:
		var c = cena.m.mapa.cel(s.pos)
		var com_cob = cena.m.mapa.cover_em.has(c.y * cena.m.mapa.n + c.x) and cena.m.mapa.edificio_em(s.pos) < 0
		if s.vivo and s.lado == 0 and com_cob and s.sup + (1.0 if s.t_sob_fogo > 0 else 0.0) > melhor and cena.m.t - s.t_atirou < 3.0:
			melhor = s.sup + 1.0; alvo = s
	if alvo == null:
		for s in cena.m.soldados:
			if s.vivo and s.lado == 0: alvo = s; break
	cena.selecionado = alvo
	cena.camera.seguindo = cena.visuais[alvo.id]
	cena.camera.vai_para(Vector3(alvo.pos.x, 0, alvo.pos.y), 9.0)
	cena.camera.yaw = atan2(alvo.dir.x, alvo.dir.y) + PI
	cena._process(0.016)
	await salva(pasta + "/captura2-combate-de-perto.png")
	cena.camera.seguindo = null
	cena.selecionado = null
	avanca(50.0)
	cena._process(0.016)
	var c = cena.m.esquadroes[0].centro()
	cena.camera.vai_para(Vector3(c.x + 40, 0, c.y - 20), 90.0)
	await salva(pasta + "/captura3-painel-do-plano.png")
	print("t=", cena.m.t, " fase ", cena.m.lider_azul.plano.fase)
	print(cena.m.lider_azul.diario)
	quit()

