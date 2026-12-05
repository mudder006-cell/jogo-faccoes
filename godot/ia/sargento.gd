extends RefCounted
# Nível do sargento: recebe o papel do líder e decide como cumprir (lances, cobertura, supressão, flanco, recuo).
const K = preload("res://sim/constantes.gd")
const SIA = preload("res://ia/soldado_ia.gd")
const EX = preload("res://ia/exercicios.gd")

static func passo(m, e) -> void:
	if m.t < e.prox: return
	e.prox = m.t + 1.0
	var vivos: Array = e.vivos()
	if vivos.is_empty(): return
	_limpa(m, e)
	e.sem_condicao = e.forca() < 2.5
	var n_sup := 0
	for s in vivos:
		if s.sup > 0.5: n_sup += 1
	e.sob_fogo = float(n_sup) / vivos.size()
	e.supressar = _ponto_supressao(m, e, vivos)
	if not e.salva.is_empty() and m.lider_atac.plano.get("salva_ate", -1.0) < m.t: e.salva = []
	e.pontos_sup = _pontos_sup(m, e)
	_designa_vigias(m, e, vivos)
	if e.lado == m.atacante and e.ordem.get("tipo", "") == "prender":
		m.stats.pontos_sup_ticks += 1
		m.stats.pontos_sup_n += e.pontos_sup.size()
	e.alvo_rpg = _escolhe_alvo_rpg(m, e)
	var tipo: String = e.ordem.get("tipo", "segurar")
	if tipo == "defender" and e.ordem.get("id", -1) != e.ordem_id:
		e.ordem_id = e.ordem.get("id", -1)
		e.postos = e.postos_base.duplicate()
		e.em_posicao = false
	if EX.passo(m, e, vivos):
		# quem defende não para de defender durante o resgate de ferido: só o resgatador sai da tarefa
		if tipo == "defender" and e.ex.get("nome", "") == "ferido":
			_troca_cobertura(m, e, vivos)
			_defender(m, e, vivos)
		return
	if tipo != "defender" and _confere_recuo(m, e, vivos):
		return
	if m.t < e.recuo_ate:
		e.texto = "recuando para a cobertura (muitas baixas ou fogo pesado)"
		return
	_troca_cobertura(m, e, vivos)
	match tipo:
		"mover": _mover(m, e, vivos)
		"prender": _prender(m, e, vivos)
		"flanquear": _flanquear(m, e, vivos)
		"assaltar": _assaltar(m, e, vivos)
		"segurar": _segurar(m, e, vivos)
		"defender": _defender(m, e, vivos)
		_: e.texto = "aguardando ordens"

static func _limpa(m, e) -> void:
	for id in e.conhecidos.keys():
		if m.t - e.conhecidos[id].t > K.CONTATO_ESQUECE or not m.soldados[id].vivo:
			e.conhecidos.erase(id)
	while e.ruidos.size() > 0 and m.t - e.ruidos[0].t > 8.0:
		e.ruidos.pop_front()

static func _ameaca(m, e, de: Vector2):
	var melhor = null
	var md := 1e9
	for id in e.conhecidos:
		var c = e.conhecidos[id]
		if m.t - c.t > 30.0: continue
		var d: float = c.pos.distance_squared_to(de)
		if d < md: md = d; melhor = c.pos
	return melhor

static func _ponto_supressao(m, e, vivos: Array):
	var c: Vector2 = e.centro()
	if e.ordem.get("tipo", "") == "prender" and e.ordem.has("alvo"):
		return e.ordem.alvo
	var melhor = null
	var md := 1e9
	for id in e.conhecidos:
		var k = e.conhecidos[id]
		if m.t - k.t > 15.0: continue
		var d: float = k.pos.distance_squared_to(c)
		if d < md and d < 90.0 * 90.0: md = d; melhor = k.pos
	if melhor == null and not e.ruidos.is_empty():
		var r = e.ruidos[e.ruidos.size() - 1]
		if m.t - r.t < 6.0: melhor = r.pos
	return melhor

# a cobertura de quem está sob fogo está acabando (resistência baixa ou buraco)? troca de posição
static func _troca_cobertura(m, e, vivos: Array) -> void:
	for s in vivos:
		if s.id == e.ex.get("resc", -1): continue
		if s.movendo or s.ferido or s.cp < 0 or s.ordem.get("tipo", "") == "ir": continue
		if m.t - s.tiro_de_t > 5.0: continue
		var cp0: Dictionary = m.mapa.covers[s.cp]
		if cp0.get("valido", true) and (m.mapa.res_frac_cover(s.cp) >= 0.25 or e.ordem.get("tipo", "") == "prender"): continue
		var ame = s.tiro_de
		var melhor := -1
		var ms := 1e9
		for i in m.mapa.covers_perto(s.pos, 14.0):
			if i == s.cp: continue
			var cp: Dictionary = m.mapa.covers[i]
			if cp.tipo == "parede" or m.mapa.res_frac_cover(i) < 0.5: continue
			if not m.mapa.protege(cp, (ame - cp.pos).normalized()): continue
			var d: float = cp.pos.distance_to(s.pos)
			if d < ms: ms = d; melhor = i
		if melhor >= 0:
			e.postos[s.id] = melhor
			if e.postos_base.has(s.id): e.postos_base[s.id] = melhor
			SIA.ir_para(m, s, m.mapa.covers[melhor].pos, true, melhor)
			m.ev({"t": "texto", "msg": "%s troca de cobertura: a dele está acabando." % s.nome})

# alvo para o RPG: inimigo conhecido dentro de prédio (janela) ou grupo de 2+ juntos, a distância de RPG
static func _escolhe_alvo_rpg(m, e):
	var tem_at := false
	for s in e.soldados:
		if s.vivo and s.foguetes > 0: tem_at = true
	if not tem_at: return null
	var c: Vector2 = e.centro()
	var melhor = null
	var ms := 0.0
	for id in e.conhecidos:
		var k = e.conhecidos[id]
		var ck: Vector2i = m.mapa.cel(k.pos)
		var parado: bool = m.mapa.edificio_em(k.pos) >= 0 or m.mapa.cover_em.has(ck.y * m.mapa.n + ck.x)
		if m.t - k.t > (K.CONTATO_PARADO_IDADE if parado else 8.0): continue
		var d: float = k.pos.distance_to(c)
		if d < K.RPG_ALC_MIN or d > K.RPG_ALC_MAX: continue
		var sc := 0.0
		if m.mapa.edificio_em(k.pos) >= 0 or m.mapa.tipo_em(m.mapa.cel(k.pos)) == 3: sc += 3.0
		var cck: Vector2i = m.mapa.cel(k.pos)
		if m.mapa.cover_em.has(cck.y * m.mapa.n + cck.x): sc += 2.0     # posição que segura o avanço (janela, muro)
		for id2 in e.conhecidos:
			if id2 != id and e.conhecidos[id2].pos.distance_to(k.pos) < 5.0 and m.t - e.conhecidos[id2].t < 8.0: sc += 1.0
		if sc >= 2.0 and sc > ms:
			ms = sc; melhor = k.pos
	return melhor

# fogo concentrado nas posições conhecidas (janelas, muros), uma por atirador; o alvo do "prender" sempre entra
static func _pontos_sup(m, e) -> Array:
	var c: Vector2 = e.centro()
	var r: Array = []
	var alvo = e.ordem.get("alvo") if e.ordem.get("tipo", "") == "prender" else null
	if alvo != null: r.append(alvo)
	var lista: Array = []
	for id in e.conhecidos:
		var k = e.conhecidos[id]
		var ck: Vector2i = m.mapa.cel(k.pos)
		var parado: bool = m.mapa.edificio_em(k.pos) >= 0 or m.mapa.cover_em.has(ck.y * m.mapa.n + ck.x)
		if m.t - k.t > (K.CONTATO_PARADO_IDADE if parado else 20.0): continue      # quem está em janela/cobertura não sai do lugar
		var d: float = k.pos.distance_to(c)
		if d > K.VISAO: continue
		if alvo != null and k.pos.distance_to(alvo) > 45.0: continue
		lista.append([d, k.pos])
	lista.sort_custom(func(a, b): return a[0] < b[0])
	for it in lista:
		if r.size() >= 6: break
		var novo := true
		for p in r:
			if p.distance_to(it[1]) < 3.0: novo = false
		if novo: r.append(it[1])
	return r


# Prontidão: 2 atiradores (nunca a metralhadora) vigiam posições conhecidas; quem prende vigia janelas/muros do alvo,
# quem defende vigia as posições inimigas conhecidas ou o setor aberto à frente. O resto fica em supressão às cegas.
static func _designa_vigias(m, e, vivos: Array) -> void:
	for s in vivos: s.vigia = null
	var tipo: String = e.ordem.get("tipo", "")
	var pts: Array = []
	if tipo == "prender":
		pts = e.vigia_extra.duplicate() if not e.vigia_extra.is_empty() else e.pontos_sup.duplicate()
	elif tipo == "defender" or tipo == "segurar":
		for id in e.conhecidos:
			var k = e.conhecidos[id]
			if m.t - k.t < 6.0: pts.append(k.pos)
		if pts.is_empty():
			var inimigo_base: Vector2 = m.lider_atac.base if e.lado != m.lider_atac.lado else m.lider_def_base
			var dir: Vector2 = (inimigo_base - e.centro()).normalized()
			var cel: Vector2i = m.mapa.livre_perto(m.mapa.cel(e.centro() + dir * 35.0), 6)
			pts.append(m.mapa.centro(cel))
	else:
		return
	if pts.is_empty(): return
	var cand: Array = []
	for s in vivos:
		if s.ferido or s.movendo or s.papel == "metralhador" or s.ordem.get("tipo", "") == "ir": continue
		if s.cp < 0 and tipo != "segurar": continue          # só quem já está num posto
		cand.append(s)
	cand.sort_custom(func(a, b): return a.reacao > b.reacao)
	for i in mini(K.VIGIAS_POR_ESQ, mini(cand.size(), pts.size())):
		cand[i].vigia = pts[i]

static func _alerta(m, e) -> bool:
	if e.sob_fogo > 0.2: return true
	if m.t - e.contato_t < 20.0:
		var c: Vector2 = e.centro()
		var a = _ameaca(m, e, c)
		if a != null and a.distance_to(c) < 110.0: return true
	return false

# ---------- recuo ----------
static func _confere_recuo(m, e, vivos: Array) -> bool:
	if m.t < e.recuo_ate: return false
	if m.t - e.ultimo_recuo < 40.0: return false
	var perdeu = 1.0 - float(vivos.size()) / e.efetivo_inicial
	var em_contato: bool = m.t - e.contato_t < 15.0
	var assalto: bool = e.ordem.get("tipo", "") == "assaltar"
	if e.sob_fogo >= K.RECUA_SUPRIMIDOS: e.t_supr_alta += 1.0
	else: e.t_supr_alta = 0.0
	var quer: bool = em_contato and (perdeu >= K.RECUA_BAIXAS or (e.t_supr_alta >= 6.0 and not assalto))
	if not quer: return false
	e.ultimo_recuo = m.t
	e.recuo_ate = m.t + K.RECUO_TEMPO
	var c: Vector2 = e.centro()
	var ame = _ameaca(m, e, c)
	var fuga: Vector2 = (m.lider_atac.base - c).normalized() if e.lado == m.lider_atac.lado else (m.lider_def_base - c).normalized()
	if ame != null: fuga = (c - ame).normalized()
	var base: Vector2 = c + fuga * 26.0
	var tomadas := {}
	for s in vivos:
		var ponto: Vector2 = base + Vector2(m.rng.randf_range(-5, 5), m.rng.randf_range(-5, 5))
		var melhor := -1
		var ms := 1e9
		for i in m.mapa.covers_perto(ponto, 9.0):
			if tomadas.has(i): continue
			var cp: Dictionary = m.mapa.covers[i]
			if ame != null and not m.mapa.protege(cp, (ame - cp.pos).normalized()): continue
			var d: float = cp.pos.distance_to(ponto)
			if d < ms: ms = d; melhor = i
		if melhor >= 0:
			tomadas[melhor] = true
			SIA.ir_para(m, s, m.mapa.covers[melhor].pos, true, melhor)
		else:
			SIA.ir_para(m, s, ponto, true)
	e.texto = "recuando para a cobertura (muitas baixas ou fogo pesado)"
	m.ev({"t": "texto", "msg": "%s recua para a cobertura." % e.nome})
	return true

# ---------- escolha de cobertura ----------
static func _cobertura_perto(m, e, f: Vector2, ameaca):
	var melhor := -1
	var ms := 1e9
	for i in m.mapa.covers_perto(f, 8.0):
		if e.tomadas.has(i): continue
		var cp: Dictionary = m.mapa.covers[i]
		if cp.tipo == "parede": continue
		var sc: float = cp.pos.distance_to(f) + (8.0 if m.mapa.res_frac_cover(i) < 0.4 else 0.0)
		if ameaca != null and not m.mapa.protege(cp, (ameaca - cp.pos).normalized()): sc += 12.0
		if sc < ms: ms = sc; melhor = i
	if melhor >= 0:
		e.tomadas[melhor] = true
		return {"pos": m.mapa.covers[melhor].pos, "cp": melhor}
	return {"pos": f, "cp": -1}

static func _jitter(s) -> Vector2:
	return Vector2((s.slot % 3 - 1) * 3.0, (s.slot / 3) * 3.0 - 1.5)

# ---------- deslocamento em lances ----------
# metas: id do soldado -> posição final (vazio = seguir e.via). Metade corre, metade cobre.
static func _lances(m, e, vivos: Array, metas: Dictionary) -> void:
	var lance: Dictionary = e.lance
	var eq: int = lance.eq
	var mov: Array = []
	var parados: Array = []
	for s in vivos:
		if s.slot % 2 == eq: mov.append(s)
		else: parados.append(s)
	if mov.is_empty():
		lance.eq = 1 - eq
		return
	var feito := true
	for s in mov:
		if s.ordem.get("tipo", "") == "ir": feito = false
	var tempo: float = m.t - lance.t0
	if not (feito or tempo > K.LANCE_TIMEOUT):
		return
	if lance.get("iniciado", false):
		lance.eq = 1 - eq
		eq = lance.eq
	lance.iniciado = true
	lance.t0 = m.t
	e.tomadas = {}
	var c: Vector2 = e.centro()
	var ameaca = _ameaca(m, e, c)
	# Fumaça ANTES de cruzar trecho aberto visto por posição conhecida: o granadeiro joga entre o trecho e a posição,
	# e o lance só começa quando a fumaça fecha (espera no máximo FUMACA_CRUZ_ESPERA s).
	if ameaca != null:
		var alvo_hop: Vector2 = e.via[mini(e.via_i + 2, e.via.size() - 1)] if metas.is_empty() else c
		var meio: Vector2 = (c + alvo_hop) * 0.5
		var cm: Vector2i = m.mapa.cel(meio)
		var aberto: bool = not m.mapa.cover_em.has(cm.y * m.mapa.n + cm.x)
		var visto: bool = aberto and ameaca.distance_to(meio) < K.VISAO and m.mapa.raio3(ameaca, K.EXPOSTO_ALTURA, meio, 1.0) >= 1.0
		if visto:
			if m.fumaca_bloqueia(ameaca, meio):
				m.stats.fumaca.cruz_fumaca += 1
			else:
				var tem := false
				for s0 in e.soldados:
					if s0.vivo and s0.fumacas > 0: tem = true
				if lance.get("t_espera", -1.0) < 0.0: lance.t_espera = m.t
				if tem and m.t - lance.t_espera < K.FUMACA_CRUZ_ESPERA:
					if e.pedido_fumaca == null and m.t - e.t_fumaca > 6.0:
						e.pedido_fumaca = meio + (ameaca - meio).normalized() * 8.0
						e.t_fumaca = m.t
					return                                   # espera a fumaça fechar antes de cruzar
				m.stats.fumaca.cruz_expostos += 1
		else:
			m.stats.fumaca.cruz_livres += 1
	lance.t_espera = -1.0
	var tgt := Vector2.ZERO
	if metas.is_empty():
		var i: int = mini(e.via_i + 2, e.via.size() - 1)
		tgt = e.via[i]
	for s in vivos:
		if s.slot % 2 != eq:
			# quem cobre procura uma cobertura aqui perto, se não tem
			var cel: Vector2i = m.mapa.cel(s.pos)
			if not m.mapa.cover_em.has(cel.y * m.mapa.n + cel.x) and s.ordem.get("tipo", "") != "ir":
				var cb = _cobertura_perto(m, e, s.pos, ameaca)
				if cb.cp >= 0 and cb.pos.distance_to(s.pos) < 9.0:
					SIA.ir_para(m, s, cb.pos, true, cb.cp)
			continue
		if s.ferido or (s.sup > 0.6 and s.coragem < 0.8): continue
		if s.moral < K.MORAL_ABALADO: continue
		var final: Vector2 = metas[s.id] if metas.has(s.id) else tgt + _jitter(s)
		var d = s.pos.distance_to(final)
		if d < 2.5: continue
		var alvo_lance := final
		if d > K.LANCE_DIST * 1.2:
			var cam: Array = m.mapa.caminho(s.pos, final)
			var acum := 0.0
			var ult: Vector2 = s.pos
			alvo_lance = final
			for p in cam:
				acum += ult.distance_to(p)
				ult = p
				if acum >= K.LANCE_DIST:
					alvo_lance = p
					break
			var cb2 = _cobertura_perto(m, e, alvo_lance, ameaca)
			SIA.ir_para(m, s, cb2.pos, true, cb2.cp)
		else:
			SIA.ir_para(m, s, final, true, e.postos.get(s.id, -1))
	e.texto_lance = "equipe %s corre, equipe %s cobre" % ["A" if eq == 0 else "B", "B" if eq == 0 else "A"]

static func _marcha(m, e, vivos: Array, metas: Dictionary) -> void:
	var tgt := Vector2.ZERO
	if metas.is_empty():
		tgt = e.via[mini(e.via_i + 4, e.via.size() - 1)]
	for s in vivos:
		if s.ferido: continue
		var final: Vector2 = metas[s.id] if metas.has(s.id) else tgt + _jitter(s)
		if s.pos.distance_to(final) < 2.5: continue
		var o: Dictionary = s.ordem
		if o.get("tipo", "") == "ir" and o.get("pos", Vector2.ZERO).distance_to(final) < 6.0: continue
		SIA.ir_para(m, s, final, false, e.postos.get(s.id, -1))

static func _novo_via(e) -> bool:
	var o: Dictionary = e.ordem
	if o.get("id", -1) != e.ordem_id:
		e.ordem_id = o.get("id", -1)
		e.via = o.get("via", [])
		e.via_i = 0
		e.chegou = false
		e.em_posicao = false
		e.lance = {"eq": 0, "t0": 0.0}
		e.postos = {}
		e.postos_alvo = Vector2(-999, -999)
		e.t_ordem = 0.0
		return true
	return false

static func _avanca_via(m, e, vivos: Array, nome: String) -> void:
	if e.via.is_empty(): return
	var c: Vector2 = e.centro()
	var melhor: int = e.via_i
	var md := 1e9
	for i in range(e.via_i, mini(e.via_i + 7, e.via.size())):
		var d: float = c.distance_to(e.via[i])
		if d < md: md = d; melhor = i
	e.via_i = melhor
	var fim: Vector2 = e.via.back()
	var todos := true
	for s in vivos:
		if s.ferido: continue          # ferido não anda com o esquadrão: não segura a chegada
		if s.pos.distance_to(fim) > 16.0: todos = false
	if todos or c.distance_to(fim) < 7.0:
		if not e.chegou:
			e.chegou = true
			e.flanco_chegou_t = m.t
		e.texto = "%s: chegou ao ponto e aguarda" % nome
		return
	e.chegou = false
	if _alerta(m, e):
		_lances(m, e, vivos, {})
		e.texto = "%s em lances (%s), %d%% da rota" % [nome, e.texto_lance, int(100.0 * e.via_i / maxf(1.0, e.via.size() - 1.0))]
	else:
		_marcha(m, e, vivos, {})
		e.texto = "%s em marcha, sem contato" % nome

static func _mover(m, e, vivos: Array) -> void:
	_novo_via(e)
	_avanca_via(m, e, vivos, "avançando")

static func _flanquear(m, e, vivos: Array) -> void:
	_novo_via(e)
	_avanca_via(m, e, vivos, "flanqueando")

# ---------- prender ----------
static func _prender(m, e, vivos: Array) -> void:
	_novo_via(e)
	var alvo: Vector2 = e.ordem.alvo
	var precisa = e.postos_alvo.distance_to(alvo) > 15.0
	for s in vivos:
		if not e.postos.has(s.id): precisa = true
	if precisa:
		_calcula_postos(m, e, vivos, alvo)
		e.em_posicao = false
		e.lance = {"eq": 0, "t0": 0.0}
		e.t_ordem = m.t
	var metas := {}
	for s in vivos:
		if e.postos.has(s.id):
			var i: int = e.postos[s.id]
			metas[s.id] = m.mapa.covers[i].pos if i >= 0 else e.postos_pos.get(s.id, s.pos)
	var perto := 0
	for s in vivos:
		if metas.has(s.id) and (s.pos.distance_to(metas[s.id]) < 4.0 or s.ferido): perto += 1
	if perto >= int(ceil(vivos.size() * 0.6)) or m.t - e.t_ordem > 50.0:
		e.em_posicao = true
	if _alerta(m, e) and not e.em_posicao:
		_lances(m, e, vivos, metas)
	else:
		_marcha(m, e, vivos, metas)
	var qtd := 0
	for s in vivos:
		if metas.has(s.id) and s.pos.distance_to(metas[s.id]) < 4.0: qtd += 1
	var onde: String = m.mapa.nome_lugar(alvo)
	if e.em_posicao:
		e.texto = "prendendo %s com fogo: %d atiradores em posição, o resto cobre" % [onde, qtd]
	else:
		e.texto = "indo às posições de tiro contra %s (%s)" % [onde, e.texto_lance if _alerta(m, e) else "em marcha"]

static func _calcula_postos(m, e, vivos: Array, alvo: Vector2) -> void:
	e.postos = {}
	e.postos_pos = {}
	e.postos_alvo = alvo
	var c: Vector2 = e.centro()
	var lista: Array = []
	# a abertura (janela/porta/trecho de muro) por onde o defensor aparece: a linha de tiro tem de chegar nela, não ao corpo
	var abertura: Vector2 = alvo
	var z_ab := 1.0
	var ca: Vector2i = m.mapa.cel(alvo)
	var lcov = m.mapa.cover_em.get(ca.y * m.mapa.n + ca.x)
	if lcov != null:
		for ci in lcov:
			var cpa: Dictionary = m.mapa.covers[ci]
			var oc: Vector2i = cpa.c + Vector2i(cpa.dir)
			abertura = m.mapa.centro(oc)
			z_ab = cpa.get("andar", 0) * m.mapa.PE + (1.5 if cpa.tipo == "janela" else 1.2)
			break
	# isolar o alvo: evitar postos que o OUTRO grupo inimigo conhecido enxerga (ele apoiaria o alvo com fogo)
	var evitar: Array = m.lider_atac.plano.get("grupo2", []) if e.lado == m.lider_atac.lado else []
	var tem_mg := false
	for s0 in vivos:
		if s0.papel == "metralhador": tem_mg = true
	var faixas: Array = [[K.DIST_PRENDER_MG_MIN, K.DIST_PRENDER_MG_MAX], [K.DIST_POSTO_MIN, K.DIST_POSTO_MAX], [12.0, 80.0]] if tem_mg else [[K.DIST_POSTO_MIN, 90.0], [12.0, 80.0]]
	for faixa in faixas:
		lista = []
		for i in m.mapa.covers_perto(alvo, faixa[1], true):
			var cp: Dictionary = m.mapa.covers[i]
			if cp.tipo == "parede": continue
			var d: float = cp.pos.distance_to(alvo)
			if d < faixa[0]: continue
			if not m.mapa.protege(cp, (alvo - cp.pos).normalized()): continue
			var andar: int = cp.get("andar", 0)
			# o posto tem de enxergar o alvo (raio 3D, do olho no andar da janela até o peito do alvo)
			if m.mapa.raio3(cp.pos, andar * m.mapa.PE + K.OLHO_DE_PE, abertura, z_ab) < 1.0: continue
			var sc: float = c.distance_to(cp.pos) * 0.5 + absf(d - (faixa[1] * 0.9 if tem_mg else 45.0)) * 0.5 + m.rng.randf() * 3.0 - K.BONUS_ANDAR * andar - 3.0 * m.mapa.res_frac_cover(i)
			for g2 in evitar:
				if g2.distance_to(cp.pos) < K.VISAO and m.mapa.raio3(g2, K.EXPOSTO_ALTURA, cp.pos, 1.2) >= 1.0: sc += 45.0
			lista.append([sc, i])
		if lista.size() >= vivos.size(): break
	lista.sort_custom(func(a, b): return a[0] < b[0])
	var usados: Array = []
	# metralhadora primeiro (melhor posição)
	var ordenados: Array = vivos.duplicate()
	ordenados.sort_custom(func(a, b): return (0 if a.papel == "metralhador" else 1) < (0 if b.papel == "metralhador" else 1))
	for s in ordenados:
		var esc := -1
		for it in lista:
			var i: int = it[1]
			var livre := true
			for u in usados:
				if m.mapa.covers[u].pos.distance_to(m.mapa.covers[i].pos) < 3.0: livre = false; break
			if livre: esc = i; break
		if esc >= 0:
			usados.append(esc)
			e.postos[s.id] = esc
		else:
			e.postos[s.id] = -1
			var dir: Vector2 = (c - alvo).normalized()
			e.postos_pos[s.id] = alvo + dir * 34.0 + Vector2(m.rng.randf_range(-6, 6), m.rng.randf_range(-6, 6))

# ---------- assaltar ----------
static func _assaltar(m, e, vivos: Array) -> void:
	_novo_via(e)
	var alvo: Vector2 = e.ordem.alvo
	e.em_assalto = true
	var conhecidos: Array = []
	for id in e.conhecidos:
		var k = e.conhecidos[id]
		if m.t - k.t < 12.0 and k.pos.distance_to(alvo) < 45.0:
			conhecidos.append(k.pos)
	var ed: int = m.mapa.edificio_em(alvo)
	var i := 0
	for s in vivos:
		var meta: Vector2 = alvo
		if not conhecidos.is_empty():
			meta = conhecidos[i % conhecidos.size()]
		elif ed >= 0:
			var r: Rect2i = m.mapa.edificios[ed].rect
			meta = m.mapa.centro(Vector2i(r.position.x + 1 + (i % maxi(1, r.size.x - 2)), r.position.y + 1 + (i % maxi(1, r.size.y - 2))))
		else:
			meta = alvo + Vector2((i % 3 - 1) * 4.0, (i / 3 - 0.5) * 4.0)
		i += 1
		if s.ferido: continue
		if s.sup > 0.7 and s.coragem < 0.6: continue
		if s.moral < K.MORAL_ABALADO: continue
		var o: Dictionary = s.ordem
		if o.get("tipo", "") == "ir" and o.get("pos", Vector2.ZERO).distance_to(meta) < 8.0: continue
		if s.pos.distance_to(meta) < 3.0: continue
		SIA.ir_para(m, s, meta, true, -1, true, true)
	e.texto = "assaltando %s: avança atirando" % m.mapa.nome_lugar(alvo)

# ---------- segurar / defender ----------
static func _segurar(m, e, vivos: Array) -> void:
	_novo_via(e)
	var centro: Vector2 = e.ordem.get("centro", e.centro())
	var raio: float = e.ordem.get("raio", 14.0)
	var ameaca = _ameaca(m, e, centro)
	e.tomadas = {}
	for s in vivos:
		if s.ferido or s.pos.distance_to(centro) < raio: continue
		if s.ordem.get("tipo", "") == "ir": continue
		var cb = _cobertura_perto(m, e, centro + _jitter(s) * 2.0, ameaca)
		SIA.ir_para(m, s, cb.pos, false, cb.cp)
	e.texto = e.ordem.get("texto", "segurando posição")

static func _defender(m, e, vivos: Array) -> void:
	for s in vivos:
		var i: int = e.postos_base.get(s.id, -1)
		if i < 0 or s.ferido or s.id == e.ex.get("resc", -1): continue
		var p: Vector2 = m.mapa.covers[i].pos
		if s.pos.distance_to(p) > 3.0 and s.ordem.get("tipo", "") != "ir" and s.sup < 0.5:
			SIA.ir_para(m, s, p, false, i)
	var onde := "casas e muros"
	e.texto = "defendendo em %s; %s" % [onde, "em contato" if m.t - e.contato_t < 10.0 else "alerta"]
