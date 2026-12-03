extends Node3D
# Cena principal: liga a simulação à tela. A simulação (sim/ e ia/) não conhece nada daqui.
const K = preload("res://sim/constantes.gd")
const Mundo = preload("res://sim/mundo.gd")
const Memoria = preload("res://sim/memoria.gd")
const Mapa = preload("res://sim/mapa.gd")
const MundoVisual = preload("res://tela/mundo_visual.gd")
const SoldadoVisual = preload("res://tela/soldado_visual.gd")
const CameraRTS = preload("res://tela/camera_rts.gd")
const Efeitos = preload("res://tela/efeitos.gd")
const Hud = preload("res://tela/hud.gd")

var m                         # simulação
var memoria
var semente_mapa := 7
var semente_combate := 1
var rodada := 1
var visual_mundo
var camera
var efeitos
var hud
var visuais: Array = []
var acc := 0.0
var velocidade := 1.0
var pausado := false
var nevoa := false
var selecionado = null
var q_sobre := -1
var q_ordem := -1
var marcas_contato: Array = []
var modo_ordem := true
var automatico := false       # usado nas capturas

func _ready() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.55, 0.7, 0.9)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.7, 0.72, 0.78)
	e.ambient_light_energy = 0.8
	env.environment = e
	add_child(env)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-55, -35, 0)
	sol.light_energy = 1.1
	add_child(sol)
	visual_mundo = MundoVisual.new()
	add_child(visual_mundo)
	camera = CameraRTS.new()
	add_child(camera)
	efeitos = Efeitos.new()
	add_child(efeitos)
	hud = Hud.new()
	add_child(hud)
	hud.pediu.connect(_acao)
	memoria = Memoria.new()
	nova_partida(true)
	efeitos.iniciar(camera)
	camera.vai_para(Vector3(120, 0, 290), 170.0)

func nova_partida(novo_mapa: bool) -> void:
	for v in visuais:
		v.queue_free()
	visuais.clear()
	selecionado = null
	if novo_mapa:
		memoria = Memoria.new()
		rodada = 1
		m = Mundo.new(semente_mapa, semente_combate, memoria)
		visual_mundo.construir(m.mapa)
		camera.mapa = m.mapa
	else:
		memoria.fim_de_rodada()
		rodada += 1
		# nova rodada = mapa restaurado (paredes e muros intactos), para a lição ser comparável
		var mapa = Mapa.new(semente_mapa)
		visual_mundo.construir(mapa)
		camera.mapa = mapa
		m = Mundo.new(semente_mapa, semente_combate + rodada * 17, memoria, mapa)
	m.rodada = rodada
	for s in m.soldados:
		var v := SoldadoVisual.new()
		add_child(v)
		v.montar(s, m.esquadroes[s.esq].nome)
		visuais.append(v)
	acc = 0.0
	hud.limpa_mensagens()
	hud.lbl_fim.text = ""
	if novo_mapa:
		modo_ordem = true
		q_ordem = -1
	elif q_ordem >= 0:
		m.ordem_do_jogador(q_ordem)
		modo_ordem = false
		hud.mensagem("Rodada %d no mesmo mapa: o líder repete a ordem, agora com as lições da rodada anterior." % rodada)

func _acao(a: String) -> void:
	match a:
		"pausa": pausado = not pausado
		"v1": velocidade = 1.0; pausado = false
		"v2": velocidade = 2.0; pausado = false
		"v4": velocidade = 4.0; pausado = false
		"ordem": modo_ordem = true
		"rodada": nova_partida(false)
		"mapa":
			semente_mapa += 1
			nova_partida(true)
		"telhado":
			visual_mundo.telhados.visible = not visual_mundo.telhados.visible
			camera.telhados_visiveis = visual_mundo.telhados.visible
		"nevoa": nevoa = not nevoa
		"ajuda": hud.painel_ajuda.visible = not hud.painel_ajuda.visible

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		match ev.keycode:
			KEY_SPACE: _acao("pausa")
			KEY_1: _acao("v1")
			KEY_2: _acao("v2")
			KEY_4: _acao("v4")
			KEY_R: _acao("telhado")
			KEY_V: _acao("nevoa")
			KEY_N: _acao("rodada")
			KEY_M: _acao("mapa")
			KEY_O: _acao("ordem")
			KEY_H: _acao("ajuda")
			KEY_F:
				if selecionado != null:
					camera.seguindo = visuais[selecionado.id]
					camera.seta_dist(9.0)
			KEY_ESCAPE: selecionado = null
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		var p = _chao_sob_mouse()
		if p == null: return
		if modo_ordem:
			var q: int = m.mapa.quarteirao_em(Vector2(p.x, p.z))
			if q >= 0:
				q_ordem = q
				m.ordem_do_jogador(q)
				modo_ordem = false
				hud.mensagem("Ordem dada: tomar o quarteirão marcado. O líder está planejando.")
		else:
			selecionado = _soldado_perto(p)

func _chao_sob_mouse():
	var vp := get_viewport()
	var pos := vp.get_mouse_position()
	var cam: Camera3D = camera.cam
	var o := cam.project_ray_origin(pos)
	var d := cam.project_ray_normal(pos)
	if absf(d.y) < 0.0001: return null
	var t := -o.y / d.y
	if t < 0: return null
	return o + d * t

func _soldado_perto(p: Vector3):
	var melhor = null
	var md: float = maxf(2.0, camera.dist * 0.04)
	for s in m.soldados:
		if not s.vivo: continue
		if nevoa and s.lado == 1 and not _conhecido(s): continue
		var d: float = Vector2(p.x, p.z).distance_to(s.pos)
		if d < md: md = d; melhor = s
	return melhor

func _conhecido(s) -> bool:
	var c = m.contatos[0].get(s.id)
	return c != null and m.t - c.t < 6.0

func _process(delta: float) -> void:
	if not pausado and m.fim == "":
		acc += delta * velocidade
		var n := 0
		while acc >= K.DT and n < 12:
			m.passo()
			acc -= K.DT
			n += 1
			for v in visuais: v.passo_sim()
		if n == 12: acc = 0.0
	var frac := 1.0 if pausado else clampf(acc / K.DT, 0.0, 1.0)
	for e in m.eventos:
		if e.t == "texto":
			hud.mensagem(e.msg)
		elif e.t == "fim":
			pass
		else:
			efeitos.evento(e)
	m.eventos.clear()
	var dcam: float = camera.dist
	for i in visuais.size():
		var v = visuais[i]
		var s = m.soldados[i]
		v.visible = not (nevoa and s.lado == 1 and s.vivo and not _conhecido(s))
		v.atualiza(frac, dcam, s == selecionado)
	# realce do quarteirão sob o mouse
	if modo_ordem:
		var p = _chao_sob_mouse()
		q_sobre = m.mapa.quarteirao_em(Vector2(p.x, p.z)) if p != null else -1
		visual_mundo.mostra_realce(q_sobre)
		hud.lbl_dica.text = "Clique num quarteirão: o líder recebe a ordem \"tome este quarteirão\"."
	else:
		visual_mundo.mostra_realce(q_ordem)
		hud.lbl_dica.text = ""
	_atualiza_hud()

func _tempo_txt() -> String:
	return "%02d:%02d" % [int(m.t) / 60, int(m.t) % 60]

func _atualiza_hud() -> void:
	var az := 0
	var vm := 0
	for s in m.soldados:
		if s.vivo:
			if s.lado == 0: az += 1
			else: vm += 1
	var vel := "PAUSADO" if pausado else "%dx" % int(velocidade)
	hud.lbl_tempo.text = "Rodada %d | %s | %s | Azul %d/%d  Vermelho %d/%d" % [rodada, _tempo_txt(), vel, az, m.inicial[0], vm, m.inicial[1]]
	var l: Array = []
	l.append("[b][color=#8ab4ff]PLANO DO LÍDER[/color][/b]")
	l.append(m.lider_azul.texto_plano())
	l.append("")
	l.append("[b][color=#8ab4ff]O QUE CADA ESQUADRÃO FAZ[/color][/b]")
	for e in m.esquadroes:
		if e.lado != 0: continue
		var vivos = e.vivos().size()
		var sarg = m.soldados[e.sargento]
		var papel: String = e.papel
		l.append("[b]%s[/b] (%s, %d/6, sgt %s%s): %s" % [e.nome, papel, vivos, sarg.nome, "" if sarg.vivo else " morto", e.texto if vivos > 0 else "destruído"])
	l.append("")
	l.append("[b][color=#8ab4ff]DIÁRIO[/color][/b]")
	var d: Array = m.lider_azul.diario
	for i in range(maxi(0, d.size() - 6), d.size()):
		l.append(d[i])
	var quentes: Array = memoria.pontos_quentes(3, 0.7)
	if not quentes.is_empty():
		l.append("")
		l.append("[b][color=#8ab4ff]MEMÓRIA[/color][/b] %d lugares perigosos lembrados (ex.: (%d, %d))." % [memoria.pontos_quentes(40, 0.7).size(), quentes[0].x, quentes[0].y])
	hud.txt_plano.text = "\n".join(l)
	if selecionado != null and selecionado.vivo:
		hud.painel_sol.visible = true
		var s = selecionado
		var e = m.esquadroes[s.esq]
		var post = ["de pé", "agachado", "deitado"][s.postura]
		hud.txt_sol.text = "[b]%s[/b] (%s, %s)\nVida %d  Moral %d%%  Supressão %d%%\nMunição %d (+%d pentes)%s\nPontaria %.2f  Reação %.2f  Coragem %.2f\n%s, %s\nEsquadrão: %s" % [s.nome, s.papel, "azul" if s.lado == 0 else "vermelho", int(s.vida), int(s.moral * 100), int(s.sup * 100), s.municao, s.pentes, ("  Granadas %d" % s.granadas) if s.granadas > 0 else "", s.pontaria, s.reacao, s.coragem, post, "em cobertura" if (m.protegido(s, s.tiro_de) and m.t - s.tiro_de_t < 6.0) else "sem cobertura", e.texto]
	else:
		hud.painel_sol.visible = false
	if m.fim != "":
		var txt := ""
		match m.fim:
			"azul": txt = "VITÓRIA: o quarteirão foi tomado em %s.\nTecle N para outra rodada no mesmo mapa." % _tempo_txt()
			"vermelho": txt = "DERROTA: o batalhão não conseguiu tomar o quarteirão.\nTecle N: o líder tenta de novo com as lições aprendidas."
			_: txt = "TEMPO ESGOTADO: sem vencedor. Tecle N para nova rodada."
		hud.lbl_fim.text = txt
		hud.lbl_fim.add_theme_color_override("font_color", Color(0.5, 1, 0.5) if m.fim == "azul" else Color(1, 0.5, 0.45))
