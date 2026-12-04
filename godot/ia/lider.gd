extends RefCounted
# Líder de batalhão (azul). Fica na base, não luta. Só sabe o que os esquadrões veem ou relatam.
# Plano em fases: aproximar -> prender -> flanquear -> assaltar -> consolidar.
const K = preload("res://sim/constantes.gd")

const FASES := ["Aproximar", "Prender", "Flanquear", "Assaltar", "Consolidar", "Retirada"]

var m
var lado := 0              # lado que este líder comanda (0 azul, 1 vermelho)
var base := Vector2.ZERO   # base do líder (onde ele fica; não luta)
var plano := {}
var diario: Array = []
var astar_plan: AStarGrid2D
var prox := 0.0
var seq := 0
var t_ult_plano := -99.0

func _init(mundo, lado_: int = 0, base_: Vector2 = Vector2(8.0, 354.0)) -> void:
	m = mundo
	lado = lado_
	base = base_

# ---------- utilidades ----------
func _log(msg: String) -> void:
	var t: int = int(m.t)
	var l := "[%02d:%02d] %s" % [t / 60, t % 60, msg]
	diario.append(l)
	if diario.size() > 40: diario.pop_front()
	m.ev({"t": "texto", "msg": msg})

func _nome_q(q: int) -> String:
	var r: Rect2i = m.mapa.quarteiroes[q]
	return "%d,%d" % [r.position.x / 25 + 1, r.position.y / 25 + 1]

func esquadroes_azuis() -> Array:
	var r: Array = []
	for e in m.esquadroes:
		if e.lado == lado: r.append(e)
	return r

# Com superioridade numérica estimada (soldados abatidos são contados), até remanescentes continuam lutando.
func limiar() -> float:
	return 2.5

func _eficaz(e) -> bool:
	if e.forca() < K.FORCA_MIN_PAPEL or e.sem_condicao: return false
	# recuo curto não derruba o plano: só conta se durar mais de 12 s
	return not (m.t >= e.ultimo_recuo + 12.0 and m.t < e.recuo_ate)

func contatos_frescos(idade: float) -> Array:
	var r: Array = []
	for id in m.contatos[lado]:
		var c = m.contatos[lado][id]
		if m.t - c.t <= idade and m.soldados[id].vivo:
			r.append(c)
	return r

func _amostra(path: Array, passo: float = 10.0) -> Array:
	var r: Array = []
	if path.is_empty(): return r
	var acum := 0.0
	var ult: Vector2 = path[0]
	for p in path:
		acum += ult.distance_to(p)
		ult = p
		if acum >= passo:
			r.append(p); acum = 0.0
	if r.is_empty() or r.back().distance_to(path.back()) > 1.0:
		r.append(path.back())
	return r

func _prepara_pesos(expostos: Array) -> void:
	if astar_plan == null:
		astar_plan = m.mapa._novo_astar()
	var mp = m.mapa
	var nn: int = mp.n
	var mem = m.memoria
	for y in nn:
		for x in nn:
			var i: int = y * nn + x
			var tp: int = mp.tipo[i]
			if tp == 2 or tp == 5 or tp == 6 or tp == 7 or tp == 8: continue
			var w := 1.0
			if tp == 1 or tp == 0:
				if not mp.cover_em.has(i): w = K.W_RUA_ABERTA
			w += K.W_PERIGO * minf(mem.perigo_em(Vector2(x * 2.0 + 1, y * 2.0 + 1)), 4.0) * 0.5
			astar_plan.set_point_weight_scale(Vector2i(x, y), w)
	# linhas de tiro conhecidas: visibilidade 3D (raio contra paredes por andar, janelas altas, muros), alcance da visão
	var R := int(K.EXPOSTO_RAIO / K.CELULA)
	for ex in expostos:
		var p: Vector2 = ex
		var c: Vector2i = mp.cel(p)
		for dy in range(-R, R + 1, 2):
			for dx in range(-R, R + 1, 2):
				var cc := Vector2i(c.x + dx, c.y + dy)
				if not mp.dentro(cc): continue
				var d := sqrt(float(dx * dx + dy * dy)) * K.CELULA
				if d > K.EXPOSTO_RAIO: continue
				var pc: Vector2 = mp.centro(cc)
				if mp.raio3(p, K.EXPOSTO_ALTURA, pc, 1.2) >= 1.0:
					var extra: float = K.W_EXPOSTO * (1.0 - d / (K.EXPOSTO_RAIO + 5.0))
					for off in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
						var c2: Vector2i = cc + off
						if mp.anda(c2):
							astar_plan.set_point_weight_scale(c2, astar_plan.get_point_weight_scale(c2) + extra)

func _origens_conhecidas() -> Array:
	# lugares de onde saiu tiro em rodadas anteriores (memória) perto do objetivo
	var r: Array = []
	if plano.is_empty(): return r
	var mem = m.memoria
	var c: Vector2 = plano.centro
	for i in mem.tiro_de.size():
		if mem.tiro_de[i] >= 0.8:
			var p := Vector2((i % mem.m + 0.5) * K.MEM_CEL, (i / mem.m + 0.5) * K.MEM_CEL)
			if p.distance_to(c) < 130.0: r.append([mem.tiro_de[i], p])
	r.sort_custom(func(a, b): return a[0] > b[0])
	var l: Array = []
	for k in mini(5, r.size()): l.append(r[k][1])
	return l

func _caminho_plano(a: Vector2, b: Vector2) -> Array:
	return m.mapa.caminho(a, b, astar_plan)

func _tam(path: Array) -> float:
	var d := 0.0
	for i in range(1, path.size()): d += path[i - 1].distance_to(path[i])
	return d

# Modo de comparação SEM plano: sem fases, sem concentração, sem prender/flanco, sem fumaça/salva.
# Os esquadrões só avançam direto ao quarteirão e seguram lá; sargentos e soldados lutam normalmente.
func _ordem_direta(q: int) -> void:
	var c: Vector2 = m.mapa.centro_quarteirao(q)
	plano = {"fase": 0, "objetivo": q, "centro": c, "alvo": c, "t_fase": m.t, "papeis": {}, "rota": [], "suspeitas": [], "t_posicao": -1.0, "alvo_nome": "", "motivo": "sem plano", "coord": false, "rota_valida": false}
	var k := 0
	var azuis: Array = []
	for e in esquadroes_azuis():
		if not e.vivos().is_empty(): azuis.append(e)
	if astar_plan == null: astar_plan = m.mapa._novo_astar()
	for e in azuis:
		var off := Vector2(0, (k - (azuis.size() - 1) * 0.5) * 14.0)
		var dest: Vector2 = m.mapa.centro(m.mapa.livre_perto(m.mapa.cel(c + off), 10))
		var p: Array = m.mapa.caminho(e.centro(), dest)
		seq += 1
		e.papel = "avançar"
		e.ordem = {"tipo": "mover", "id": seq, "via": _amostra(p, 10.0)}
		plano.papeis[e.id] = "avançar"
		k += 1
	plano.texto = "Sem plano: os esquadrões avançam direto ao quarteirão."

# ---------- ordem do jogador ----------
func recebe_ordem(q: int) -> void:
	if m.sem_plano:
		_ordem_direta(q)
		return
	var c: Vector2 = m.mapa.centro_quarteirao(q)
	plano = {"fase": 0, "objetivo": q, "centro": c, "alvo": c, "t_fase": m.t, "papeis": {}, "rota": [], "suspeitas": [],
		"t_posicao": -1.0, "alvo_nome": "", "motivo": "", "coord": false, "rota_valida": false}
	diario.clear()
	_log("Ordem recebida: tomar o quarteirão %s." % _nome_q(q))
	var origens := _origens_conhecidas()
	plano.suspeitas = origens
	if m.memoria.pontos_quentes(1, 1.0).size() > 0:
		_log("Memória: %d lugares perigosos e %d origens de tiro das rodadas anteriores pesam na rota." % [m.memoria.pontos_quentes(40, 1.0).size(), origens.size()])
	_prepara_pesos(origens)
	_planeja_aproximacao()

func _planeja_aproximacao() -> void:
	var c: Vector2 = plano.centro
	var dir_obj: Vector2 = (base - c).normalized()
	var azuis := esquadroes_azuis()
	var vivos_e: Array = []
	for e in azuis:
		if not e.vivos().is_empty(): vivos_e.append(e)
	# três eixos de aproximação, em ângulos diferentes vistos do quarteirão, a DIST_REUNIAO dele (fora da visão inimiga)
	var rotas: Array = []
	var n_e := vivos_e.size()
	for k in n_e:
		var ang: float = deg_to_rad(K.EIXO_ANGULO * (k - (n_e - 1) * 0.5))
		var pt: Vector2 = c + dir_obj.rotated(ang) * K.DIST_REUNIAO
		pt.x = clampf(pt.x, 6.0, 394.0); pt.y = clampf(pt.y, 6.0, 394.0)
		var cel: Vector2i = m.mapa.livre_perto(m.mapa.cel(pt), 12)
		pt = m.mapa.centro(cel)
		var p: Array = _caminho_plano(vivos_e[k].centro(), pt)
		rotas.append({"e": vivos_e[k], "pt": pt, "via": _amostra(p, 10.0), "len": _tam(p)})
		# rotas cobertas DIFERENTES: encarece as células perto desta rota para a próxima divergir
		for q in p:
			var cq: Vector2i = m.mapa.cel(q)
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					var c2 := Vector2i(cq.x + dx, cq.y + dy)
					if m.mapa.anda(c2): astar_plan.set_point_weight_scale(c2, astar_plan.get_point_weight_scale(c2) + 0.6)
	# sincronização: quem tem caminho mais curto parte depois, para todos chegarem juntos
	var lmax := 0.0
	for r in rotas: lmax = maxf(lmax, r.len)
	plano.partidas = []
	plano.chegadas = {}
	plano.subfase = "reunir"
	for r in rotas:
		var e = r.e
		var atraso: float = (lmax - r.len) / K.VEL_MARCHA
		seq += 1
		e.papel = "avançar"
		e.chegou = false
		e.ordem = {"tipo": "segurar", "id": seq, "centro": e.centro(), "raio": 12.0, "texto": "aguardando a hora de partir (aproximação sincronizada)"}
		plano.papeis[e.id] = "avançar"
		plano.partidas.append({"e": e, "t": m.t + atraso, "via": r.via, "ponto": r.pt, "feito": false})
	plano.fase = 0
	plano.t_fase = m.t
	plano.t_reuniao = m.t + lmax / K.VEL_MARCHA + K.REUNIAO_ESPERA
	_log("Fase 1: os esquadrões seguem por %d eixos diferentes até pontos a %d m do quarteirão, partindo em horas ajustadas para chegarem juntos." % [rotas.size(), int(K.DIST_REUNIAO)])

func _avanca_ao_encontro() -> void:
	# já reunidos: avançam juntos, por eixos distintos, até perto do quarteirão procurando contato
	var c: Vector2 = plano.centro
	var dir_obj: Vector2 = (base - c).normalized()
	var azuis: Array = []
	for e in esquadroes_azuis():
		if not e.vivos().is_empty(): azuis.append(e)
	var k := 0
	for e in azuis:
		var ang: float = deg_to_rad(K.EIXO_ANGULO * 0.8 * (k - (azuis.size() - 1) * 0.5))
		var pt: Vector2 = c + dir_obj.rotated(ang) * K.DIST_APROXIMA
		pt.x = clampf(pt.x, 6.0, 394.0); pt.y = clampf(pt.y, 6.0, 394.0)
		pt = m.mapa.centro(m.mapa.livre_perto(m.mapa.cel(pt), 12))
		var p: Array = _caminho_plano(e.centro(), pt)
		seq += 1
		e.ordem = {"tipo": "mover", "id": seq, "via": _amostra(p, 10.0)}
		k += 1
	plano.subfase = "avancar"
	plano.t_fase = m.t
	_log("Esquadrões reunidos; avançam juntos até a %d m do quarteirão, procurando contato." % int(K.DIST_APROXIMA))

# ---------- laço do líder ----------
func passo() -> void:
	if plano.is_empty() or m.fim != "": return
	if m.sem_plano:
		if m.t >= prox:
			prox = m.t + K.LIDER_PASSO
			for e in esquadroes_azuis():
				if e.ordem.get("tipo", "") == "mover" and e.chegou:
					seq += 1
					e.ordem = {"tipo": "assaltar", "id": seq, "alvo": plano.centro}      # sem plano: ao chegar, limpa o quarteirão de frente
		return
	if m.t < prox: return
	prox = m.t + K.LIDER_PASSO
	var fresco := contatos_frescos(K.CONTATO_VELHO)
	m.stats.fase_t[plano.fase] += K.LIDER_PASSO
	if m.stats.t_contato < 0.0 and not fresco.is_empty(): m.stats.t_contato = m.t
	match plano.fase:
		0: _fase_aproximar(fresco)
		1: _fase_prender(fresco)
		2: _fase_flanquear(fresco)
		3: _fase_assaltar(fresco)
		4: _fase_consolidar(fresco)
	if plano.fase in [1, 2, 3]:
		_atualiza_grupo2()
		_fumaca_grupo2()
		_confere_replanejo(fresco)
	_atualiza_texto()

func _centro_contatos(lista: Array, perto_de: Vector2) -> Vector2:
	# centro do grupo de contatos mais próximo de `perto_de`
	if lista.is_empty(): return plano.centro
	var melhor = lista[0]
	for c in lista:
		if c.pos.distance_to(perto_de) < melhor.pos.distance_to(perto_de): melhor = c
	var soma := Vector2.ZERO
	var n := 0
	for c in lista:
		if c.pos.distance_to(melhor.pos) < 30.0:
			soma += c.pos; n += 1
	return soma / n

# agrupa contatos (<= GRUPO_CLUSTER m entre si) e escolhe UM grupo para atacar: o mais fraco (menos contatos), em empate o mais perto.
# Guarda os outros grupos em plano.grupo2 (serão cegados/observados).
func _escolhe_grupo(lista: Array, perto_de: Vector2) -> Vector2:
	var grupos: Array = []
	for cn in lista:
		var ach = null
		for g in grupos:
			if g.centro.distance_to(cn.pos) < K.GRUPO_CLUSTER: ach = g; break
		if ach == null:
			grupos.append({"centro": cn.pos, "n": 1, "soma": cn.pos})
		else:
			ach.n += 1; ach.soma += cn.pos; ach.centro = ach.soma / ach.n
	if grupos.is_empty(): return plano.centro
	var melhor = grupos[0]
	for g in grupos:
		var sg: float = g.n * 100.0 + g.centro.distance_to(perto_de)
		var sm: float = melhor.n * 100.0 + melhor.centro.distance_to(perto_de)
		if sg < sm: melhor = g
	plano.grupo2 = []
	for g in grupos:
		if g != melhor: plano.grupo2.append(g.centro)
	return melhor.centro

func _fase_aproximar(fresco: Array) -> void:
	var azuis := esquadroes_azuis()
	if plano.get("subfase", "") == "reunir":
		for pa in plano.partidas:
			if not pa.feito and m.t >= pa.t:
				pa.feito = true
				seq += 1
				pa.e.ordem = {"tipo": "mover", "id": seq, "via": pa.via}
				pa.e.chegou = false
		var todos := true
		var algum := false
		for pa in plano.partidas:
			var e = pa.e
			if e.vivos().is_empty(): continue
			if pa.feito and e.chegou and e.ordem.get("tipo", "") == "mover":
				if not plano.chegadas.has(e.id): plano.chegadas[e.id] = m.t
			if not plano.chegadas.has(e.id): todos = false
			else: algum = true
		if todos and algum:
			var ts: Array = plano.chegadas.values()
			m.stats.sync.append(ts.max() - ts.min())
			_log("Os três esquadrões chegaram aos pontos de reunião com %d s de diferença." % int(ts.max() - ts.min()))
			_avanca_ao_encontro()
		elif m.t > plano.t_reuniao:
			_avanca_ao_encontro()
	var contato := not contatos_frescos(20.0).is_empty()
	var perto_obj := false
	var suspeita = null
	for e in azuis:
		if e.vivos().is_empty(): continue
		var c: Vector2 = e.centro()
		if c.distance_to(plano.centro) < 60.0: perto_obj = true
		for s in plano.suspeitas:
			if c.distance_to(s) < 90.0: suspeita = s
	if contato:
		var frente = _esq_mais_perto(plano.centro)
		var c0: Vector2 = frente.centro() if frente != null else plano.centro
		_entra_prender(_escolhe_grupo(contatos_frescos(20.0), c0), "contato com o inimigo")
	elif suspeita != null:
		_entra_prender(suspeita, "lição da rodada anterior: de lá já saiu fogo que nos custou gente")
	elif perto_obj:
		_entra_prender(plano.centro, "chegamos ao quarteirão sem contato")
	elif m.t - plano.t_fase > K.FASE_TRAVADA * 2.0:
		_entra_prender(plano.centro, "o avanço demorou demais")

func _esq_mais_perto(p: Vector2):
	var r = null
	var md := 1e9
	for e in esquadroes_azuis():
		if e.vivos().is_empty() or not _eficaz(e): continue
		var d: float = e.centro().distance_to(p)
		if d < md: md = d; r = e
	return r

func _por_distancia(p: Vector2) -> Array:
	var l: Array = []
	for e in esquadroes_azuis():
		if _eficaz(e): l.append(e)
	l.sort_custom(func(a, b): return a.centro().distance_to(p) < b.centro().distance_to(p))
	return l

func _entra_prender(c: Vector2, motivo: String, trocar_papeis: bool = false) -> void:
	m.stats.entradas[1] += 1
	var rank := _por_distancia(c)
	if rank.is_empty():
		_fracasso()
		return
	if trocar_papeis and rank.size() >= 2:
		var t = rank[0]; rank[0] = rank[1]; rank[1] = t
	elif not trocar_papeis:
		# mantém quem já prendia e quem manobrava, se ainda estão em condição
		for papel in ["manobrar", "prender"]:
			for i in rank.size():
				if plano.papeis.get(rank[i].id, "") == papel:
					var e0 = rank[i]
					rank.remove_at(i)
					rank.push_front(e0)
					break
	plano.fase = 1
	plano.t_fase = m.t
	plano.alvo = c
	plano.alvo_nome = m.mapa.nome_lugar(c)
	plano.t_posicao = -1.0
	plano.pico = 0
	plano.salva_ate = -1.0
	for e0 in esquadroes_azuis(): e0.salva = []
	plano.rota = []
	plano.rota_valida = false
	plano.motivo = motivo
	plano.papeis = {}
	t_ult_plano = m.t
	var dir_base: Vector2 = (base - c).normalized()
	# com 3 esquadrões em condição, DOIS prendem (mais fogo de supressão) e o terceiro flanqueia; com 2, um prende e um flanqueia
	var n_prender := 2 if rank.size() >= 3 else 1
	for i in rank.size():
		var e = rank[i]
		seq += 1
		if i < n_prender:
			e.papel = "prender"
			e.ordem = {"tipo": "prender", "alvo": c, "id": seq}
		elif i == n_prender:
			e.papel = "manobrar"
			e.ordem = {"tipo": "segurar", "id": seq, "centro": _posto_oculto(e.centro()), "raio": 12.0, "texto": "fora de vista, esperando a ordem de flanquear"}
		else:
			e.papel = "reserva"
			e.ordem = {"tipo": "segurar", "id": seq, "centro": _posto_oculto(rank[0].centro() + dir_base * 30.0), "raio": 12.0, "texto": "em reserva, fora de vista, atrás do esquadrão que prende"}
		plano.papeis[e.id] = e.papel
	for e in esquadroes_azuis():
		if not plano.papeis.has(e.id) and not e.vivos().is_empty():
			seq += 1
			e.papel = "reserva"
			e.ordem = {"tipo": "segurar", "id": seq, "centro": e.centro(), "raio": 12.0, "texto": "sem condição de luta; refazendo-se na retaguarda"}
			plano.papeis[e.id] = "reserva"
	# o outro grupo inimigo conhecido é cegado com fumaça e observado por 1-2 soldados em prontidão (esquadrão que prende de apoio)
	for e0 in esquadroes_azuis(): e0.vigia_extra = []
	if n_prender == 2 and not plano.get("grupo2", []).is_empty():
		var apoio = rank[1]
		apoio.vigia_extra = plano.grupo2.duplicate()
		var g2: Vector2 = plano.grupo2[0]
		var dg: float = g2.distance_to(apoio.centro())
		if dg >= K.FUMACA_ALC_MIN and dg <= K.FUMACA_ALC_MAX and m.t - apoio.t_fumaca > 20.0:
			apoio.pedido_fumaca = g2
			apoio.t_fumaca = m.t
	var nomes_p: Array = []
	for i in n_prender: nomes_p.append(rank[i].nome)
	_log("Fase 2: %s. %s prende %s." % [motivo, " e ".join(nomes_p), plano.alvo_nome])

func _fracasso() -> void:
	if plano.fase == 5: return
	plano.fase = 5
	plano.papeis = {}
	plano.motivo = "nenhum esquadrão em condição de lutar"
	for e in esquadroes_azuis():
		if e.vivos().is_empty(): continue
		seq += 1
		e.papel = "retirada"
		e.ordem = {"tipo": "segurar", "id": seq, "centro": base + Vector2(20, 0), "raio": 25.0, "texto": "retirada para a base"}
	_log("Sem esquadrões em condição de lutar: o líder manda recuar para a base e desiste do quarteirão.")

func _assalto_frontal(e) -> void:
	m.stats.assalto_motivos["assalto frontal (só um esquadrão em condição)"] = m.stats.assalto_motivos.get("assalto frontal (só um esquadrão em condição)", 0) + 1
	m.stats.assaltos += 1
	plano.fase = 3
	plano.t_fase = m.t
	plano.coord = false
	t_ult_plano = m.t
	seq += 1
	e.papel = "manobrar"
	plano.papeis[e.id] = "manobrar"
	e.ordem = {"tipo": "assaltar", "id": seq, "alvo": plano.alvo}

func _fase_prender(fresco: Array) -> void:
	var prender = _esq_do_papel("prender")
	if prender == null:
		_replaneja("o esquadrão que prendia ficou sem condição")
		return
	if prender.em_posicao:
		if plano.t_posicao < 0.0:
			plano.t_posicao = m.t
			if m.stats.t_posicao < 0.0: m.stats.t_posicao = m.t
			_log("%s está em posição e começou a prender o inimigo." % prender.nome)
		var tem_manobra = _esq_do_papel("manobrar") != null
		# superioridade de fogo: o fogo inimigo que se ouve caiu (a prontidão e a supressão estão funcionando)
		var rec: int = m.tiros_recentes(1 - lado, 20.0)
		plano.pico = maxi(plano.get("pico", 0), rec)
		var superior: bool = (m.t - plano.t_posicao >= K.SUPERIORIDADE_MIN_POSICAO) and (rec <= maxf(2.0, K.SUPERIORIDADE_FRACAO * plano.pico))
		var estouro: bool = m.t - plano.t_posicao >= K.PRENDER_MAX
		if tem_manobra and (superior or estouro) and plano.get("salva_ate", -1.0) < 0.0:
			_inicia_salva()
		if tem_manobra and (superior or estouro) and plano.get("salva_ate", -1.0) >= 0.0 and m.t >= plano.salva_ate:
			_log("Superioridade de fogo (fogo inimigo ouvido caiu de %d para %d tiros em 20 s); mando flanquear." % [plano.pico, rec] if superior else "Tempo máximo prendendo; mando flanquear.")
			_entra_flanquear()
		elif not tem_manobra and m.t - plano.t_posicao > 40.0:
			# um esquadrão só: se está inteiro, assalta de frente sob o próprio fogo; senão desiste
			if prender.capazes().size() >= 5:
				_log("Só resta %s em condição; assalto frontal." % prender.nome)
				_assalto_frontal(prender)
			else:
				_fracasso()
	if m.t - plano.t_fase > K.FASE_TRAVADA:
		if _esq_do_papel("manobrar") != null:
			_log("A fase de prender travou; mando flanquear mesmo assim.")
			_entra_flanquear()
		else:
			_replaneja("a fase de prender travou")

# salva de RPG e lança-granadas sobre todas as posições conhecidas do ponto escolhido, antes de o flanco sair
func _inicia_salva() -> void:
	var C: Vector2 = plano.alvo
	var pts: Array = [C]
	for id in m.contatos[lado]:
		var cn = m.contatos[lado][id]
		if cn.pos.distance_to(C) < 35.0 and m.t - cn.t < K.CONTATO_PARADO_IDADE and not m.soldados[id].vivo == false:
			var novo := true
			for q in pts:
				if q.distance_to(cn.pos) < 3.0: novo = false
			if novo: pts.append(cn.pos)
	plano.salva_ate = m.t + K.SALVA_DUR
	for e in esquadroes_azuis():
		if plano.papeis.get(e.id, "") == "prender": e.salva = pts.duplicate()
	_log("Salva de RPG e granadas sobre %d posições conhecidas antes do flanco sair." % pts.size())

# o outro grupo defensivo fica cegado enquanto durar o ataque: fumaça renovada sobre a posição dele
func _fumaca_grupo2() -> void:
	if plano.get("grupo2", []).is_empty(): return
	for e in esquadroes_azuis():
		if plano.papeis.get(e.id, "") != "prender" or not _eficaz(e) or e.pedido_fumaca != null: continue
		if m.t - e.t_fumaca < K.FUMACA_GRUPO2_CD: continue
		var n_fum := 0
		for s0 in e.soldados:
			if s0.vivo: n_fum += s0.fumacas
		if n_fum < 2: continue          # guarda pelo menos 1 fumaça por esquadrão para o assalto
		for g2 in plano.grupo2:
			var dg: float = g2.distance_to(e.centro())
			if dg >= K.FUMACA_ALC_MIN and dg <= K.FUMACA_ALC_MAX and not m.fumaca_em(g2):
				e.pedido_fumaca = g2
				e.t_fumaca = m.t
				return

# outros grupos defensivos conhecidos (longe do ponto escolhido): vão para plano.grupo2 (evitados, cegados, vigiados)
func _atualiza_grupo2() -> void:
	var grupos: Array = []
	for id in m.contatos[lado]:
		var cn = m.contatos[lado][id]
		if not m.soldados[id].vivo or m.t - cn.t > K.CONTATO_PARADO_IDADE: continue
		if cn.pos.distance_to(plano.alvo) < K.GRUPO_CLUSTER * 1.3: continue
		var ach = null
		for g in grupos:
			if g.centro.distance_to(cn.pos) < K.GRUPO_CLUSTER: ach = g; break
		if ach == null: grupos.append({"centro": cn.pos, "n": 1, "soma": cn.pos})
		else:
			ach.n += 1; ach.soma += cn.pos; ach.centro = ach.soma / ach.n
	plano.grupo2 = []
	for g in grupos: plano.grupo2.append(g.centro)

# ponto perto de `perto` que NENHUM contato conhecido enxerga (raio 3D); quem espera não deve ficar à vista
func _posto_oculto(perto: Vector2) -> Vector2:
	var cs: Array = []
	for id in m.contatos[lado]:
		var cn = m.contatos[lado][id]
		if m.soldados[id].vivo and m.t - cn.t < K.CONTATO_PARADO_IDADE: cs.append(cn.pos)
	if cs.is_empty(): return perto
	var melhor: Vector2 = perto
	var md := 1e9
	var c0: Vector2i = m.mapa.cel(perto)
	for dy in range(-14, 15, 2):
		for dx in range(-14, 15, 2):
			var cc := Vector2i(c0.x + dx, c0.y + dy)
			if not m.mapa.anda(cc): continue
			var p: Vector2 = m.mapa.centro(cc)
			var oculto := true
			for q in cs:
				if q.distance_to(p) < K.VISAO and m.mapa.raio3(q, K.EXPOSTO_ALTURA, p, 1.2) >= 1.0:
					oculto = false
					break
			if not oculto: continue
			var d: float = p.distance_to(perto) - (3.0 if m.mapa.cover_em.has(cc.y * m.mapa.n + cc.x) else 0.0)
			if d < md: md = d; melhor = p
	return melhor

func _esq_do_papel(p: String):
	for e in esquadroes_azuis():
		if plano.papeis.get(e.id, "") == p and _eficaz(e): return e
	return null

# ---------- flanco ----------
func _entra_flanquear() -> void:
	m.stats.entradas[2] += 1
	m.stats.flanco.iniciados += 1
	plano.flanco_contado = false
	var prender = _esq_do_papel("prender")
	var man = _esq_do_papel("manobrar")
	if man == null:
		return
	var C: Vector2 = plano.alvo
	var f := _calcula_flanco(prender, man, C)
	if m.stats.t_flanco < 0.0: m.stats.t_flanco = m.t
	plano.fase = 2
	plano.t_fase = m.t
	plano.rota = f.rota
	plano.rota_valida = f.rota.size() > 1
	plano.flanco_ponto = f.ponto
	plano.flanco_perdas_ini = man.perdas
	plano.t_espera = -1.0
	t_ult_plano = m.t
	seq += 1
	man.papel = "manobrar"
	man.ordem = {"tipo": "flanquear", "id": seq, "via": f.rota, "alvo": C}
	# a reserva sobe para o lugar do esquadrão que prende
	for e in esquadroes_azuis():
		if plano.papeis.get(e.id, "") == "reserva" and _eficaz(e):
			seq += 1
			e.ordem = {"tipo": "segurar", "id": seq, "centro": prender.centro() + (base - C).normalized() * 12.0, "raio": 14.0, "texto": "em reserva, junto de quem prende"}
	var lado := _lado_texto(f.ponto - C)
	_log("Fase 3: %s flanqueia pelo lado %s (rota de %d m, %d%% dela fora das linhas de tiro conhecidas) enquanto %s segue prendendo." % [man.nome, lado, int(f.comprimento), int(100.0 * (1.0 - f.exposto)), prender.nome])

func _lado_texto(v: Vector2) -> String:
	if absf(v.x) > absf(v.y):
		return "leste" if v.x > 0.0 else "oeste"
	return "sul" if v.y > 0.0 else "norte"

func _calcula_flanco(prender, man, C: Vector2) -> Dictionary:
	var P: Vector2 = prender.centro()
	var origem: Vector2 = man.centro()
	var d: Vector2 = (C - P)
	d = d.normalized() if d.length() > 1.0 else Vector2.RIGHT
	var expostos: Array = [C]
	for c in contatos_frescos(K.CONTATO_ESQUECE):
		if c.pos.distance_to(C) > 5.0: expostos.append(c.pos)
	for o in _origens_conhecidas(): expostos.append(o)
	if expostos.size() > 8: expostos.resize(8)
	_prepara_pesos(expostos)
	var melhor := {"score": 1e18, "rota": [], "ponto": C, "comprimento": 0.0, "exposto": 1.0}
	for ang in [-120.0, -90.0, -60.0, 60.0, 90.0, 120.0]:
		var q: Vector2 = C + (-d).rotated(deg_to_rad(ang)) * K.FLANCO_RAIO
		q.x = clampf(q.x, 4.0, 395.0); q.y = clampf(q.y, 4.0, 395.0)
		var qc: Vector2i = m.mapa.livre_perto(m.mapa.cel(q), 10)
		q = m.mapa.centro(qc)
		if q.distance_to(P) < 15.0: continue
		var cam: Array = _caminho_plano(origem, q)
		if cam.size() < 2: continue
		var custo := 0.0
		for i in range(1, cam.size()):
			var cc: Vector2i = m.mapa.cel(cam[i])
			custo += cam[i - 1].distance_to(cam[i]) * astar_plan.get_point_weight_scale(cc)
		var score := custo
		if m.mapa.raio3(q, 1.5, C, 1.2) >= 1.0 and C.distance_to(q) < 30.0: score += 10.0
		score += 25.0 * minf(m.memoria.tiro_em(q), 3.0)
		score -= 30.0 * clampf(m.memoria.flanco_ok_em(q), -3.0, 3.0)
		if score < melhor.score:
			melhor = {"score": score, "rota": _amostra(cam, 10.0), "ponto": q, "comprimento": _tam(cam), "exposto": 0.0}
	if melhor.rota.is_empty():
		var cam2: Array = _caminho_plano(origem, C)
		melhor.rota = _amostra(cam2, 10.0)
		melhor.ponto = C
		melhor.comprimento = _tam(cam2)
	# métricas da rota escolhida e da rota direta (sem pesos), contra as linhas de tiro conhecidas
	var conhecidos: Array = []
	for c in contatos_frescos(K.CONTATO_ESQUECE): conhecidos.append(c.pos)
	if conhecidos.is_empty(): conhecidos.append(C)
	var mf := _metrica_rota(melhor.rota, conhecidos)
	melhor.exposto = mf.exposto
	var direta := _amostra(m.mapa.caminho(origem, melhor.ponto), 10.0)
	var md := _metrica_rota(direta, conhecidos)
	m.stats.flancos.append({"t": m.t, "dist_media": mf.dist, "exposto": mf.exposto, "dist_direta": md.dist, "exposto_direta": md.exposto,
		"comprimento": melhor.comprimento, "rodada": m.rodada})
	return melhor

func _metrica_rota(rota: Array, conhecidos: Array) -> Dictionary:
	if rota.is_empty(): return {"dist": 0.0, "exposto": 0.0}
	var soma := 0.0
	var exp := 0
	for p in rota:
		var dmin := 1e9
		var visto := false
		for c in conhecidos:
			var d: float = p.distance_to(c)
			dmin = minf(dmin, d)
			if d < K.VISAO and m.mapa.raio3(c, K.EXPOSTO_ALTURA, p, 1.2) >= 1.0: visto = true
		soma += dmin
		if visto: exp += 1
	return {"dist": soma / rota.size(), "exposto": float(exp) / rota.size()}

func _fase_flanquear(fresco: Array) -> void:
	var man = _esq_do_papel("manobrar")
	var prender = _esq_do_papel("prender")
	if man == null or prender == null:
		m.stats.flanco.perdidos += 1
		_replaneja("um dos esquadrões do flanco ficou sem condição")
		return
	if man.chegou:
		if not plano.get("flanco_contado", false):
			plano.flanco_contado = true
			m.stats.flanco.chegaram += 1
		# assalto final só com o alvo suprimido ou enfumaçado
		if _neutralizado(plano.alvo):
			_entra_assaltar(true)
		elif plano.get("t_espera", -1.0) < 0.0:
			plano.t_espera = m.t
			if prender != null: prender.pedido_fumaca = plano.alvo
			_log("%s chegou ao flanco; espero o alvo ficar suprimido ou enfumaçado (fumaça pedida a %s)." % [man.nome, prender.nome])
		elif m.t - plano.t_espera > K.ESPERA_ASSALTO:
			_log("O alvo não ficou suprimido a tempo; assalto assim mesmo.")
			_entra_assaltar(true)
	elif m.t - plano.t_fase > K.FASE_TRAVADA:
		_log("O flanco demorou demais; assalto com o que tenho.")
		_entra_assaltar(false)

# ---------- assalto ----------
# o alvo está enfumaçado ou com a maioria dos defensores perto dele suprimida? (relato dos observadores)
func _neutralizado(C: Vector2) -> bool:
	if m.fumaca_em(C): return true
	var n := 0
	var sup := 0
	for e in m.soldados:
		if e.vivo and e.lado == 1 - lado and e.pos.distance_to(C) < 25.0:
			n += 1
			if e.sup >= K.SUPRIMIDO_NIVEL: sup += 1
	return n == 0 or float(sup) / n >= K.SUPRIMIDO_FRACAO

func _entra_assaltar(flanco_ok: bool) -> void:
	m.stats.entradas[3] += 1
	var prender = _esq_do_papel("prender")
	var man = _esq_do_papel("manobrar")
	if man == null: return
	var C: Vector2 = plano.alvo
	var prender_ativo := false
	for pe in esquadroes_azuis():
		if plano.papeis.get(pe.id, "") == "prender" and not pe.vivos().is_empty() and pe.em_posicao and (m.t - pe.disparou_t) < 30.0: prender_ativo = true
	var coord: bool = prender_ativo and plano.rota_valida and flanco_ok
	var mot: Array = []
	if prender == null: mot.append("sem esquadrão que prende")
	elif not prender_ativo:
		var det := "prender: "
		var algum := false
		for pe in esquadroes_azuis():
			if plano.papeis.get(pe.id, "") != "prender": continue
			algum = true
			if pe.vivos().is_empty(): det += "[destruído] "
			elif not pe.em_posicao and (m.t - pe.disparou_t) >= 30.0: det += "[fora de posição e sem atirar] "
			elif not pe.em_posicao: det += "[fora de posição, mas atirando] "
			else: det += "[em posição, sem atirar há 30 s] "
		if not algum: det += "[nenhum esquadrão com papel prender]"
		mot.append(det)
	if not plano.rota_valida: mot.append("sem rota de flanco")
	if not flanco_ok: mot.append("flanco não chegou (tempo esgotado)")
	if mot.is_empty(): mot.append("coordenado")
	for k0 in mot: m.stats.assalto_motivos[k0] = m.stats.assalto_motivos.get(k0, 0) + 1
	if flanco_ok: m.stats.flanco.baixas += man.perdas - plano.get("flanco_perdas_ini", 0)
	m.stats.assaltos += 1
	var n_at := 0
	var n_df := 0
	for so in m.soldados:
		if not so.vivo: continue
		if so.lado == lado and so.pos.distance_to(C) < 60.0: n_at += 1
		elif so.lado != lado and so.pos.distance_to(C) < 25.0: n_df += 1
	m.stats.razoes.append(float(n_at) / maxf(1.0, n_df))
	if m.stats.t_assalto < 0.0: m.stats.t_assalto = m.t
	if coord: m.stats.assaltos_coord += 1
	plano.coord = coord
	# lição de flanco
	if plano.rota_valida:
		var bom: bool = (man.perdas - plano.get("flanco_perdas_ini", 0)) <= 1 and flanco_ok
		m.memoria.flanco(plano.rota, bom)
	plano.fase = 3
	plano.t_fase = m.t
	t_ult_plano = m.t
	seq += 1
	man.ordem = {"tipo": "assaltar", "id": seq, "alvo": C}
	man.papel = "manobrar"
	for e in esquadroes_azuis():
		if plano.papeis.get(e.id, "") == "reserva" and _eficaz(e):
			seq += 1
			e.ordem = {"tipo": "mover", "id": seq, "via": _amostra(_caminho_plano(e.centro(), C + (base - C).normalized() * 25.0), 10.0)}
	_log("Fase 4: %s assalta %s pelo flanco, com %s mantendo o fogo. %s" % [man.nome, plano.alvo_nome, prender.nome if prender != null else "ninguém", "(prender + flanco coordenados)" if coord else "(sem coordenação completa)"])

func _fase_assaltar(fresco: Array) -> void:
	var man = _esq_do_papel("manobrar")
	if man == null:
		_replaneja("o esquadrão de assalto ficou sem condição")
		return
	var C: Vector2 = plano.alvo
	var ativos := contatos_frescos(20.0)
	var perto := 0
	for c in ativos:
		if c.pos.distance_to(plano.centro) < 55.0 or c.pos.distance_to(C) < 40.0: perto += 1
	if man.centro().distance_to(C) < 25.0 and perto == 0:
		_entra_consolidar()
	elif m.t - plano.t_fase > K.FASE_TRAVADA:
		_replaneja("o assalto travou", true)
	else:
		# novo foco: se o inimigo conhecido está em outro lugar, o assalto vai até lá
		if not ativos.is_empty() and m.t - t_ult_plano > 15.0:
			var cc := _centro_contatos(ativos, man.centro())
			if cc.distance_to(C) > 25.0:
				plano.alvo = cc
				plano.alvo_nome = m.mapa.nome_lugar(cc)
				seq += 1
				man.ordem = {"tipo": "assaltar", "id": seq, "alvo": cc}
				for pe in esquadroes_azuis():
					if plano.papeis.get(pe.id, "") == "prender" and _eficaz(pe):
						seq += 1
						pe.ordem = {"tipo": "prender", "alvo": cc, "id": seq}
				t_ult_plano = m.t
				_log("O inimigo está agora em %s; o assalto e o fogo de apoio mudam de alvo." % plano.alvo_nome)

func _entra_consolidar() -> void:
	m.stats.entradas[4] += 1
	plano.fase = 4
	plano.t_fase = m.t
	var q: Rect2i = m.mapa.quarteiroes[plano.objetivo]
	var cantos: Array = [Vector2(0.3, 0.3), Vector2(0.7, 0.3), Vector2(0.3, 0.7), Vector2(0.7, 0.7)]
	var k := 0
	for e in esquadroes_azuis():
		if e.vivos().is_empty(): continue
		seq += 1
		var p := Vector2((q.position.x + q.size.x * cantos[k % 4].x) * K.CELULA, (q.position.y + q.size.y * cantos[k % 4].y) * K.CELULA)
		e.papel = "consolidar"
		e.ordem = {"tipo": "segurar", "id": seq, "centro": p, "raio": 14.0, "texto": "consolidando o quarteirão"}
		plano.papeis[e.id] = "consolidar"
		k += 1
	_log("Fase 5: quarteirão limpo; os esquadrões se espalham para consolidar.")

func _fase_consolidar(fresco: Array) -> void:
	var novos := contatos_frescos(8.0)
	for c in novos:
		if c.pos.distance_to(plano.centro) < 130.0 and m.t - plano.t_fase > 5.0:
			_log("Ponto tomado; passo ao próximo grupo inimigo conhecido.")
			plano.grupo2 = []
			_entra_prender(c.pos, "novo grupo inimigo", false)
			return

# ---------- replanejar ----------
func _confere_replanejo(fresco: Array) -> void:
	if m.t - t_ult_plano < 35.0: return
	for e in esquadroes_azuis():
		var papel: String = plano.papeis.get(e.id, "")
		if papel in ["prender", "manobrar"] and not _eficaz(e) and not e.vivos().is_empty() or (papel in ["prender", "manobrar"] and e.vivos().is_empty()):
			_replaneja("%s ficou sem condição de lutar" % e.nome)
			return
	# inimigo novo, longe do que sabíamos
	var novos := contatos_frescos(6.0)
	for c in novos:
		var do_grupo2 := false
		for g2 in plano.get("grupo2", []):
			# outro grupo já conhecido: não é novidade, salvo se vem para cima de quem prende (contra-ataque da reserva)
			if g2.distance_to(c.pos) < K.GRUPO_CLUSTER * 1.3 and not (_esq_do_papel("prender") != null and c.pos.distance_to(_esq_do_papel("prender").centro()) < 60.0): do_grupo2 = true
		if do_grupo2: continue
		if c.pos.distance_to(plano.alvo) > 55.0 and c.pos.distance_to(plano.centro) < 110.0:
			var prender = _esq_do_papel("prender")
			var cc: Vector2 = _centro_contatos(novos, prender.centro() if prender != null else plano.alvo)
			_replaneja("apareceu inimigo novo em %s" % m.mapa.nome_lugar(cc), false, cc)
			return

func _replaneja(motivo: String, trocar: bool = false, novo_alvo = null) -> void:
	m.stats.replanos += 1
	var chave: String = motivo.substr(0, 22)
	m.stats.motivos[chave] = m.stats.motivos.get(chave, 0) + 1
	var c: Vector2 = novo_alvo if novo_alvo != null else plano.alvo
	_log("Replanejando: %s." % motivo)
	_entra_prender(c, motivo, trocar)

# ---------- texto para o painel ----------
func _atualiza_texto() -> void:
	var f: int = plano.fase
	var l: Array = []
	l.append("Fase %d de 5 — %s" % [f + 1, FASES[f]] if f < 5 else "Retirada — o plano fracassou")
	var partes: Array = []
	for e in esquadroes_azuis():
		var papel: String = plano.papeis.get(e.id, "")
		if e.vivos().is_empty():
			partes.append("%s: destruído" % e.nome)
			continue
		match papel:
			"prender": partes.append("%s prende %s" % [e.nome, plano.alvo_nome])
			"manobrar":
				if f >= 2 and plano.rota_valida:
					partes.append("%s flanqueia pelo lado %s" % [e.nome, _lado_texto(plano.get("flanco_ponto", plano.alvo) - plano.alvo)])
				else:
					partes.append("%s manobra (flanco)" % e.nome)
			"reserva": partes.append("%s em reserva" % e.nome)
			"consolidar": partes.append("%s consolida" % e.nome)
			_: partes.append("%s avança" % e.nome)
	l.append("; ".join(partes) + ".")
	if plano.get("motivo", "") != "":
		l.append("Motivo: " + plano.motivo + ".")
	plano.texto = "\n".join(l)

func texto_plano() -> String:
	return plano.get("texto", "Sem ordem. Clique num quarteirão para mandar o líder tomá-lo.")
