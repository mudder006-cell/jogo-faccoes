extends RefCounted
# Manual de exercícios do sargento (rodada 7). Cada exercício tem NOME, gatilho, passos e condição de fim.
# O sargento escolhe sozinho (mesmas regras para os dois lados). Só um exercício por esquadrão de cada vez
# (exceto "granada perto", que é reação de cada soldado). Números provisórios em sim/constantes.gd (EX_*).
#   fuga por moral      gatilho: muito suprimido e com baixas  | passos: cada um corre à cobertura mais próxima longe do inimigo
#   emboscada de perto  gatilho: inimigo < 40 m de surpresa     | passos: assaltar na hora contra quem atira
#   emboscada de longe  gatilho: fogo de > 40 m, esquadrão aberto | passos: fumaça, sair da linha de tiro, relatar
#   contato de frente   gatilho: tiro vindo da frente           | passos: abrigar, responder ao fogo, relatar
#   ferido              gatilho: companheiro ferido exposto     | passos: fumaça, fogo de cobertura, arrastar, a salvo
#   entrar em prédio    gatilho: assalto a um prédio, perto     | passos: granada pela janela, entrar em dupla, cômodo a cômodo
#   granada perto       gatilho: granada caindo a < 9 m         | passos: pular para longe / atrás de cobertura
const K = preload("res://sim/constantes.gd")
const SIA = preload("res://ia/soldado_ia.gd")

const NOMES := ["fuga por moral", "emboscada de perto", "emboscada de longe", "contato de frente", "ferido", "entrar em prédio", "granada perto"]

static func stat(m, nome: String) -> Dictionary:
	if not m.stats.ex.has(nome):
		m.stats.ex[nome] = {"disparos": 0, "dur": 0.0, "baixas": 0, "concluidos": 0, "cumpridos": 0}
	return m.stats.ex[nome]

static func _inicia(m, e, nome: String, passo: String) -> void:
	e.ex = {"nome": nome, "passo": passo, "t0": m.t, "t_passo": m.t, "v0": e.vivos().size()}
	stat(m, nome).disparos += 1
	_texto(m, e, passo, true)

static func _passo(m, e, passo: String) -> void:
	e.ex.passo = passo
	e.ex.t_passo = m.t
	_texto(m, e, passo, false)

static func _texto(m, e, passo: String, inicio: bool) -> void:
	e.texto = "exercício %s, %s" % [e.ex.nome, passo]
	if inicio: m.ev({"t": "texto", "msg": "%s: exercício %s." % [e.nome, e.ex.nome]})

static func _fim(m, e, cumpriu: bool) -> void:
	if e.ex.nome == "ferido":
		m.arrastos = m.arrastos.filter(func(a): return a.resc != e.ex.resc)
	var st: Dictionary = stat(m, e.ex.nome)
	st.dur += m.t - e.ex.t0
	st.baixas += maxi(0, e.ex.v0 - e.vivos().size())
	st.concluidos += 1
	if cumpriu: st.cumpridos += 1
	e.ex_cd[e.ex.nome] = m.t + K.EX_CD
	e.ex = {}

# ---------- consultas ----------
static func _livre(m, e, nome: String) -> bool:
	if not m.ex_permitidos.is_empty() and not (nome in m.ex_permitidos): return false     # teste de um exercício isolado
	return m.t >= e.ex_cd.get(nome, -99.0)

# inimigo conhecido (fresco) mais perto do esquadrão: {pos, id} ou null
static func _inimigo(m, e, de: Vector2, idade: float = 5.0):
	var melhor = null
	var md := 1e9
	for id in e.conhecidos:
		var k = e.conhecidos[id]
		if m.t - k.t > idade or not m.soldados[id].vivo: continue
		var d: float = k.pos.distance_squared_to(de)
		if d < md: md = d; melhor = {"pos": k.pos, "id": id}
	return melhor

# de onde vem o fogo: tiro recebido recentemente (vence) ou inimigo conhecido
static func _ameaca(m, e, vivos: Array):
	var melhor = null
	var mt := -1.0
	for s in vivos:
		if m.t - s.tiro_de_t < 3.0 and s.tiro_de_t > mt:
			mt = s.tiro_de_t
			melhor = s.tiro_de
	if melhor != null: return melhor
	var k = _inimigo(m, e, e.centro(), 6.0)
	return k.pos if k != null else null

static func _rumo(vivos: Array) -> Vector2:
	var d := Vector2.ZERO
	for s in vivos: d += s.dir
	return d.normalized() if d.length() > 0.01 else Vector2.RIGHT

static func _fora_da_linha(m, s, ameaca: Vector2) -> bool:
	if s.movendo: return false
	if m.protegido(s, ameaca): return true
	if m.fumaca_bloqueia(ameaca, s.pos): return true
	return m.mapa.raio3(ameaca, 1.5, s.pos, 1.0) < 1.0

static func _cobertura_longe(m, s, ameaca: Vector2, raio: float, tomadas: Dictionary, afastar: bool):
	var melhor := -1
	var ms := 1e9
	var d0: float = s.pos.distance_to(ameaca)
	for i in m.mapa.covers_perto(s.pos, raio):
		if tomadas.has(i): continue
		var cp: Dictionary = m.mapa.covers[i]
		var d: Vector2 = ameaca - cp.pos
		if d.length() < 1.0 or not m.mapa.protege(cp, d.normalized()): continue
		if afastar and cp.pos.distance_to(ameaca) < d0 + 4.0: continue       # tem de ficar mais longe do inimigo
		if not afastar and cp.pos.distance_to(ameaca) < d0 - 10.0: continue  # nem muito mais perto
		var sc: float = cp.pos.distance_to(s.pos) + (6.0 if m.mapa.res_frac_cover(i) < 0.3 else 0.0)
		if sc < ms: ms = sc; melhor = i
	if melhor >= 0: tomadas[melhor] = true
	return melhor

# cobertura de 4 a 16 m à frente (mais perto do inimigo que o soldado), que protege contra o inimigo e que o soldado alcança
static func _cobertura_avante(m, s, inimigo: Vector2, tomadas: Dictionary) -> int:
	var melhor := -1
	var ms := 1e9
	var d0: float = s.pos.distance_to(inimigo)
	for i in m.mapa.covers_perto(s.pos, 16.0):
		if tomadas.has(i): continue
		var cp: Dictionary = m.mapa.covers[i]
		var dc: float = cp.pos.distance_to(inimigo)
		if dc > d0 - 4.0 or dc < 6.0: continue
		if not m.mapa.protege(cp, (inimigo - cp.pos).normalized()): continue
		var sc: float = cp.pos.distance_to(s.pos) + dc * 0.5
		if sc < ms: ms = sc; melhor = i
	if melhor >= 0: tomadas[melhor] = true
	return melhor

static func _ir_cobertura(m, s, ameaca: Vector2, raio: float, tomadas: Dictionary, afastar: bool) -> void:
	var i: int = _cobertura_longe(m, s, ameaca, raio, tomadas, afastar)
	if i >= 0:
		SIA.ir_para(m, s, m.mapa.covers[i].pos, true, i)
	else:
		var fuga: Vector2 = (s.pos - ameaca).normalized()
		SIA.ir_para(m, s, s.pos + fuga * 25.0, true)

# relata ao líder só o que o esquadrão viu (na posição em que viu, nunca na real) ou, se só ouviu o tiro, a direção aproximada
# do som que o esquadrão realmente ouviu (já guardada em e.ruidos, com erro)
static func _relata(m, e, vivos: Array, onde: Vector2) -> bool:
	if vivos.is_empty(): return false
	var relatou := false
	for id in e.conhecidos:
		var k = e.conhecidos[id]
		if m.t - k.t > 6.0 or not m.soldados[id].vivo: continue
		m.registra_contato(vivos[0], m.soldados[id], k.pos)
		relatou = true
	if not relatou:
		# só ouviu: vale o ruído que o próprio esquadrão já registrou ao ouvir os tiros (com erro e idade, sem inventar outro)
		for r in e.ruidos:
			if m.t - r.t < 6.0: relatou = true
	return relatou

# ---------- ponto de entrada (chamado pelo sargento a cada decisão) ----------
# devolve true se o exercício assumiu o esquadrão neste instante
static func passo(m, e, vivos: Array) -> bool:
	if not m.exercicios: return false
	var capazes: Array = []
	for s in vivos:
		if not s.ferido: capazes.append(s)
	var visto_agora = _inimigo(m, e, e.centro(), 4.0)
	var antes: float = e.ex_ult_contato
	if visto_agora != null: e.ex_ult_contato = m.t
	if e.ex.is_empty():
		_gatilhos(m, e, vivos, capazes, antes)
	if e.ex.is_empty(): return false
	return _rodar(m, e, vivos, capazes)

static func _gatilhos(m, e, vivos: Array, capazes: Array, antes: float) -> void:
	var tipo: String = e.ordem.get("tipo", "segurar")
	var defende: bool = tipo == "defender"
	var assalta: bool = tipo == "assaltar"
	var perdeu: float = 1.0 - float(vivos.size()) / e.efetivo_inicial
	var n_sup := 0
	for s in vivos:
		if s.sup > 0.5: n_sup += 1
	var c: Vector2 = e.centro()
	# 1) fuga por moral
	if not assalta and not capazes.is_empty() and _livre(m, e, "fuga por moral") and m.t - e.contato_t < 15.0 and float(n_sup) / vivos.size() >= K.RECUA_SUPRIMIDOS and perdeu >= K.EX_FUGA_BAIXAS:
		_inicia(m, e, "fuga por moral", "correndo para a cobertura mais próxima, longe do inimigo")
		var amea = _ameaca(m, e, vivos)
		e.ex.ameaca = amea if amea != null else (m.lider_atac.base if e.lado == m.lider_atac.lado else m.lider_def_base)
		e.ex.pos0 = c
		e.ex.d0 = c.distance_to(e.ex.ameaca)
		e.ex.ds = {}
		for s in vivos: e.ex.ds[s.id] = s.pos.distance_to(e.ex.ameaca)
		e.recuo_ate = m.t + K.RECUO_TEMPO
		e.ultimo_recuo = m.t
		var tomadas := {}
		for s in vivos: _ir_cobertura(m, s, e.ex.ameaca, 35.0, tomadas, true)
		return
	if defende:
		# quem defende também usa ferido (e fuga por moral, acima); os demais exercícios são de quem se move
		if _livre(m, e, "ferido") and m.t - e.contato_t < 40.0 and not capazes.is_empty(): _gatilho_ferido(m, e, vivos, capazes)
		return
	if capazes.size() < 2: return
	var vis = _inimigo(m, e, c, 3.0)
	# 2) emboscada de perto: inimigo a menos de 25 m, de surpresa (não havia contato há 15 s) ou pelo flanco
	if vis != null and not assalta and _livre(m, e, "emboscada de perto") and capazes.size() >= 3 and e.forca() >= 3.0 and c.distance_to(vis.pos) < K.EX_ASSALTO:
		var surpresa: bool = m.t - antes >= 15.0
		var para: Vector2 = (vis.pos - c).normalized()
		var flanco: bool = _rumo(vivos).dot(para) < 0.5
		# só assalta com superioridade: pelo menos 3 capazes para cada inimigo conhecido a menos de 50 m
		var n_ini := 0
		for id in e.conhecidos:
			var k = e.conhecidos[id]
			if m.t - k.t < 6.0 and m.soldados[id].vivo and k.pos.distance_to(c) < 50.0: n_ini += 1
		if (surpresa or flanco) and float(capazes.size()) >= K.EX_SUPERIORIDADE * n_ini:
			_inicia(m, e, "emboscada de perto", "assaltando na hora contra quem atira")
			e.ex.fraca = false
			return
	var amea2 = _ameaca(m, e, vivos)
	if amea2 != null and m.t - e.contato_t < 8.0:
		var dist: float = c.distance_to(amea2)
		var abertos := 0
		for s in capazes:
			if not _fora_da_linha(m, s, amea2): abertos += 1
		# 3) emboscada de longe: fogo vindo de mais de 40 m e o esquadrão exposto
		if not assalta and _livre(m, e, "emboscada de longe") and dist >= K.EX_PERTO and dist <= K.VISAO and float(abertos) / capazes.size() >= 0.5 and (e.sob_fogo > 0.15 or m.t - _ult_tiro(vivos) < 3.0):
			_inicia(m, e, "emboscada de longe", "lançando fumaça")
			e.ex.ameaca = amea2
			var lanc = null
			for s in capazes:
				if s.fumacas > 0: lanc = s; break
			if lanc != null and dist >= K.FUMACA_ALC_MIN:
				m.lanca_fumaca(lanc, lanc.pos + (amea2 - lanc.pos).normalized() * minf(18.0, dist * 0.4))
				lanc.cd_granada = 4.0
			else:
				_passo(m, e, "saindo da linha de tiro")
				_sai_da_linha(m, e, capazes)
			return
		# 4) contato de frente: tiro vindo da frente
		if not assalta and _livre(m, e, "contato de frente") and (tipo == "mover" or tipo == "flanquear" or (tipo == "prender" and not e.em_posicao)) and m.t - _ult_tiro(vivos) < 2.0:
			var frente: bool = _rumo(vivos).dot((amea2 - c).normalized()) > 0.4
			if frente:
				_inicia(m, e, "contato de frente", "abrigando")
				e.ex.ameaca = amea2
				var tomadas2 := {}
				for s in capazes: _ir_cobertura(m, s, amea2, 14.0, tomadas2, false)
				return
	# 5) ferido: companheiro ferido exposto, esquadrão não está assaltando
	if not assalta and _livre(m, e, "ferido") and m.t - e.contato_t < 40.0:
		if _gatilho_ferido(m, e, vivos, capazes): return
	# 6) entrar em prédio: assalto a um prédio, perto dele
	if assalta and _livre(m, e, "entrar em prédio") and capazes.size() >= 4:
		var alvo: Vector2 = e.ordem.get("alvo", c)
		var ed: int = m.mapa.edificio_em(alvo)
		if ed >= 0 and c.distance_to(alvo) < K.EX_PREDIO_DIST and m.mapa.edificios[ed].andares <= 1:
			_inicia(m, e, "entrar em prédio", "granada pela janela")
			e.ex.ed = ed
			var r: Rect2i = m.mapa.edificios[ed].rect
			e.ex.centro = m.mapa.centro(Vector2i(r.position.x + r.size.x / 2, r.position.y + r.size.y / 2))
			var q1 := Vector2i(r.position.x + r.size.x / 4, r.position.y + r.size.y / 4)
			var q2 := Vector2i(r.position.x + (r.size.x * 3) / 4, r.position.y + (r.size.y * 3) / 4)
			e.ex.salas = [m.mapa.centro(m.mapa.livre_perto(q1)), m.mapa.centro(m.mapa.livre_perto(q2))]
			e.ex.fase = 0
			var gr = null
			for s in capazes:
				if s.granadas > 0 and s.cd_granada <= 0.0 and s.pos.distance_to(e.ex.centro) >= 12.0: gr = s; break
			if gr != null: m.lanca_explosivo(gr, e.ex.centro, false)
			return

# o ponto onde se viu o inimigo está sem cobertura contra quem olha de `de`? (só geometria do mapa)
static func _exposto_visto(m, pos: Vector2, de: Vector2) -> bool:
	var c: Vector2i = m.mapa.cel(pos)
	var l = m.mapa.cover_em.get(c.y * m.mapa.n + c.x)
	if l == null: return true
	var d: Vector2 = (de - pos).normalized()
	for i in l:
		if m.mapa.protege(m.mapa.covers[i], d): return false
	return true

static func _ult_tiro(vivos: Array) -> float:
	var t := -99.0
	for s in vivos: t = maxf(t, s.tiro_de_t)
	return t

static func _sai_da_linha(m, e, capazes: Array) -> void:
	var tomadas := {}
	for s in capazes: _ir_cobertura(m, s, e.ex.ameaca, 30.0, tomadas, true)

# ---------- execução ----------
static func _rodar(m, e, vivos: Array, capazes: Array) -> bool:
	var x: Dictionary = e.ex
	var el: float = m.t - x.t_passo
	var total: float = m.t - x.t0
	if capazes.size() < 1:
		_fim(m, e, false)
		return false
	match x.nome:
		"fuga por moral":
			e.texto = "exercício fuga por moral, %s" % ("correndo para a cobertura" if total < 10.0 else "reagrupando abrigados")
			if m.t >= e.recuo_ate:
				var ok := 0
				for s in vivos:
					if s.pos.distance_to(x.ameaca) >= x.ds.get(s.id, x.d0) + 3.0 and (m.protegido(s, x.ameaca) or s.cp >= 0): ok += 1
				_fim(m, e, float(ok) / vivos.size() >= 0.6)
				return false
			return true
		"emboscada de perto":
			var vis = _inimigo(m, e, e.centro(), 4.0)
			var perto: bool = vis != null and e.centro().distance_to(vis.pos) < K.EX_PERTO + 10.0
			if not perto or total > K.EX_PERTO_MAX or capazes.size() < 2:
				var limpo: bool = vis == null or e.centro().distance_to(vis.pos) >= K.EX_PERTO
				_fim(m, e, limpo and capazes.size() >= 2)
				return false
			# 1) abre fogo parado por 3 s (parado atira melhor); 2) se o inimigo ainda está lá, assalta em lances: uma metade avança, a outra cobre
			if total < K.EX_PERTO_ESPERA:
				e.texto = "exercício emboscada de perto, respondendo ao fogo antes de avançar"
				e.supressar = vis.pos
				return false        # os soldados reagem normalmente (abrigo e tiro) durante a espera
			# assalto em lances curtos de cobertura em cobertura: uma metade avança atirando andando, a outra cobre atirando.
			# Sem cobertura no caminho, ninguém corre no aberto: responde ao fogo e sai para a cobertura mais próxima longe do inimigo.
			if x.passo == "saindo para a cobertura":
				if el > 6.0: _fim(m, e, false); return false
				return true
			if x.passo != "assaltando em lances": _passo(m, e, "assaltando em lances")
			if not x.has("grupo"): x.grupo = 0; x.t_lance = m.t - 99.0
			var a_pe := 0
			for s in capazes:
				if s.slot % 2 == x.grupo and s.ordem.get("tipo", "") == "ir": a_pe += 1
			if m.t - x.t_lance >= 6.0 or (a_pe == 0 and m.t - x.t_lance >= 2.0):
				x.grupo = 1 - x.grupo
				x.t_lance = m.t
				var achou := 0
				var tomadas := {}
				var baixas_ex: int = x.v0 - e.vivos().size()
				# só avança se o inimigo visto está exposto (pela posição em que o soldado o vê, não pelo estado real dele) e ainda não perdemos ninguém
				var avanca: bool = K.EX_AVANCA and baixas_ex < 1 and _exposto_visto(m, vis.pos, e.centro())
				for s in capazes:
					if s.slot % 2 != x.grupo:
						if s.ordem.get("tipo", "") == "ir": SIA.para(m, s)
						continue
					if not avanca: continue
					var cp := _cobertura_avante(m, s, vis.pos, tomadas)
					if cp >= 0:
						achou += 1
						SIA.ir_para(m, s, m.mapa.covers[cp].pos, true, cp, true, false)
				if achou == 0:
					_passo(m, e, "saindo para a cobertura")
					var tomadas2 := {}
					for s in capazes: _ir_cobertura(m, s, vis.pos, 20.0, tomadas2, true)
			return true
		"emboscada de longe":
			if x.passo == "lançando fumaça":
				if el >= 2.0:
					_passo(m, e, "saindo da linha de tiro")
					_sai_da_linha(m, e, capazes)
				return true
			if x.passo == "saindo da linha de tiro":
				var fora := 0
				for s in capazes:
					if _fora_da_linha(m, s, x.ameaca): fora += 1
				if float(fora) / capazes.size() >= 0.7 or el > K.EX_LONGE_MAX:
					_passo(m, e, "relatando ao líder")
					x.cumpriu = float(fora) / capazes.size() >= 0.7
					x.relatou = _relata(m, e, vivos, x.ameaca)
				return true
			_fim(m, e, x.cumpriu)
			return true
		"contato de frente":
			if x.passo == "abrigando":
				var ab := 0
				for s in capazes:
					if s.cp >= 0 and not s.movendo and m.protegido(s, x.ameaca): ab += 1
				if float(ab) / capazes.size() >= 0.6 or el > 6.0:
					x.cobertos = float(ab) / capazes.size() >= 0.6
					_passo(m, e, "respondendo ao fogo")
				return true
			if x.passo == "respondendo ao fogo":
				e.supressar = x.ameaca
				if el > K.EX_RESPOSTA:
					_passo(m, e, "relatando ao líder")
					x.relatou = _relata(m, e, vivos, x.ameaca)
				return true
			_fim(m, e, x.cobertos and x.relatou)
			return true
		"ferido":
			return _roda_ferido(m, e, vivos, capazes, x, el, total)
		"entrar em prédio":
			return _roda_predio(m, e, vivos, capazes, x, el, total)
	return false

static func _roda_ferido(m, e, vivos: Array, capazes: Array, x: Dictionary, el: float, total: float) -> bool:
	var f = m.soldados[x.ferido]
	var resc = m.soldados[x.resc]
	if not f.vivo or not resc.vivo or resc.ferido or total > 70.0 or e.ordem.get("tipo", "") == "assaltar":
		_fim(m, e, false)
		return false
	var cp: Dictionary = m.mapa.covers[x.cp]
	if x.passo == "fumaça e fogo de cobertura":
		if x.ameaca != null: e.supressar = x.ameaca
		if el >= 3.0:
			_passo(m, e, "buscando o ferido")
			SIA.ir_para(m, resc, f.pos, true)
		return true
	if x.passo == "buscando o ferido":
		if resc.pos.distance_to(f.pos) < 2.5:
			_passo(m, e, "arrastando para a cobertura")
			SIA.ir_para(m, resc, cp.pos, false)
			m.arrastos.append({"resc": resc.id, "ferido": f.id})
		elif resc.ordem.get("tipo", "") != "ir":
			SIA.ir_para(m, resc, f.pos, true)
		return true
	if x.passo == "arrastando para a cobertura":
		if resc.ordem.get("tipo", "") != "ir" or resc.pos.distance_to(cp.pos) < 1.0:
			m.arrastos = m.arrastos.filter(func(a): return a.resc != resc.id)
			var na_celula: bool = f.pos.distance_to(cp.pos) < 1.5
			f.cp = x.cp if na_celula else -1       # só tem a cobertura se de fato terminou nela
			f.ordem = {"tipo": "manter", "pos": f.pos, "cp": f.cp}
			f.caminho = []
			e.ex_resgatados.append(f.id)
			_passo(m, e, "ferido a salvo")
			x.salvo = x.ameaca == null or m.protegido(f, x.ameaca) or f.pos.distance_to(x.ameaca) > K.VISAO
		return true
	_fim(m, e, x.salvo)
	return true

static func _roda_predio(m, e, vivos: Array, capazes: Array, x: Dictionary, el: float, total: float) -> bool:
	var ed: int = x.ed
	var dentro := 0
	for s in capazes:
		if m.mapa.edificio_em(s.pos) == ed: dentro += 1
	var A: Array = []
	var B: Array = []
	for i in capazes.size():
		if i % 2 == 0: A.append(capazes[i])
		else: B.append(capazes[i])
	if total > K.EX_PREDIO_MAX:
		var inim = _inimigo(m, e, x.centro, 6.0)
		_fim(m, e, float(dentro) / capazes.size() >= 0.6 and (inim == null or m.mapa.edificio_em(inim.pos) != ed))
		return false
	if x.passo == "granada pela janela":
		if el >= 3.0:
			_passo(m, e, "entrando em dupla")
			for s in A: SIA.ir_para(m, s, x.salas[0], true, -1, true, true)
			x.b_enviado = false
		return true
	if x.passo == "entrando em dupla":
		var a_dentro := 0
		for s in A:
			if m.mapa.edificio_em(s.pos) == ed: a_dentro += 1
		if not x.b_enviado and (a_dentro * 2 >= A.size() or el > 10.0):
			x.b_enviado = true
			for s in B: SIA.ir_para(m, s, x.salas[0], true, -1, true, true)
		if x.b_enviado and el > 6.0:
			_passo(m, e, "limpando cômodo a cômodo")
			for s in A: SIA.ir_para(m, s, x.salas[1], false, -1, true, true)
			x.b_enviado = false
		return true
	# limpando cômodo a cômodo: dupla A à frente, dupla B vai atrás
	if not x.b_enviado and el > 4.0:
		x.b_enviado = true
		for s in B: SIA.ir_para(m, s, x.salas[1], false, -1, true, true)
	if x.b_enviado and el > 10.0:
		var inim2 = _inimigo(m, e, x.centro, 6.0)
		_fim(m, e, float(dentro) / capazes.size() >= 0.6 and (inim2 == null or m.mapa.edificio_em(inim2.pos) != ed))
	return true

# ---------- granada perto (reação de cada soldado, igual para os dois lados) ----------
static func granadas(m) -> void:
	if not m.ex_permitidos.is_empty() and not ("granada perto" in m.ex_permitidos): return
	for g in m.granadas_pend:
		if g.get("avisada", false): continue
		g.avisada = true
		g.reagiram = []
		for s in m.soldados:
			if not s.vivo or s.ferido or s.pos.distance_to(g.pos) > K.EX_GRANADA_AVISO: continue
			if absf(s.andar * m.mapa.PE - g.z) > m.mapa.PE: continue
			var dg: float = s.pos.distance_to(g.pos)
			# só reage quem vê a granada cair (linha de visão) ou a ouve a até 5 m; nada através de parede
			if dg > K.EX_GRANADA_OUVE and m.mapa.raio3(s.pos, m.z_olho(s), g.pos, maxf(g.z, 0.3)) < 1.0: continue
			if m.rng.randf() > 0.4 + 0.6 * s.reacao: continue
			var e = m.esquadroes[s.esq]
			var tomadas := {}
			var i: int = _cobertura_longe(m, s, g.pos, 4.0, tomadas, true)
			if i >= 0:
				SIA.ir_para(m, s, m.mapa.covers[i].pos, true, i)
			else:
				var fuga: Vector2 = (s.pos - g.pos).normalized() if s.pos.distance_to(g.pos) > 0.5 else Vector2.RIGHT
				SIA.ir_para(m, s, g.pos + fuga * (K.GRANADA_RAIO + 3.0), true)
			g.reagiram.append({"id": s.id, "esq": e.nome})
			stat(m, "granada perto").disparos += 1

# no instante da explosão: quem reagiu escapou (longe do raio ou protegido)?
static func granada_explodiu(m, g) -> void:
	if not g.has("reagiram") or g.reagiram.is_empty(): return
	var st: Dictionary = stat(m, "granada perto")
	for r in g.reagiram:
		var s = m.soldados[r.id]
		st.dur += K.GRANADA_PAVIO
		st.concluidos += 1
		var d: float = s.pos.distance_to(g.pos)
		var livre: bool = s.vivo and (d > K.GRANADA_RAIO or m.mapa.raio3(g.pos, g.z, s.pos, s.andar * m.mapa.PE + 1.0) < 1.0)
		if not s.vivo: st.baixas += 1
		if livre: st.cumpridos += 1

# o ferido arrastado acompanha quem o arrasta (a cada passo da simulação)
static func arrasta(m) -> void:
	for a in m.arrastos:
		var r = m.soldados[a.resc]
		var f = m.soldados[a.ferido]
		if r.vivo and f.vivo:
			f.pos = r.pos - r.dir * 0.9
			f.andar = 0
			f.ordem = {"tipo": "manter"}
			f.caminho = []
			f.movendo = false

# Resgate de ferido (os dois lados). Regras realistas:
#  - sem ameaça conhecida não conta como exposto; ferido já em cobertura que o protege da ameaça fica onde está
#  - só se arrasta quem está exposto, por até EX_ARRASTO_MAX m, para uma cobertura que protege da ameaça e é mais longe dela
#  - ferido dentro de prédio só é puxado para dentro do mesmo prédio, nunca para o aberto
static func _gatilho_ferido(m, e, vivos: Array, capazes: Array) -> bool:
	var amea3 = _ameaca(m, e, vivos)
	if amea3 == null: return false
	for f in vivos:
		if not f.ferido or f.id in e.ex_resgatados: continue
		if f.cp >= 0 and m.protegido(f, amea3): continue
		var resc = null
		var md := 30.0
		for s in capazes:
			if s.sup > 0.6: continue
			var d: float = s.pos.distance_to(f.pos)
			var pref: float = d + (8.0 if s.papel == "sargento" else 0.0)
			if d < 30.0 and pref < md: md = pref; resc = s
		if resc == null: continue
		var ed0: int = m.mapa.edificio_em(f.pos)
		var tomadas3 := {}
		var ci: int = _cobertura_arrasto(m, f, amea3, ed0, tomadas3)
		if ci < 0: continue
		_inicia(m, e, "ferido", "fumaça e fogo de cobertura")
		e.ex.ferido = f.id
		e.ex.resc = resc.id
		e.ex.cp = ci
		e.ex.ameaca = amea3
		e.ex.fase = 0
		var lanc2 = null
		for s in capazes:
			if s.fumacas > 0 and s != resc: lanc2 = s; break
		if lanc2 != null and f.pos.distance_to(amea3) >= K.FUMACA_ALC_MIN:
			m.lanca_fumaca(lanc2, f.pos + (amea3 - f.pos).normalized() * 12.0)
			lanc2.cd_granada = 4.0
		return true
	return false

# cobertura curta para o ferido: protege da ameaça, é mais longe dela, até EX_ARRASTO_MAX m e, se ele está em prédio, no mesmo prédio
static func _cobertura_arrasto(m, f, ameaca: Vector2, ed0: int, tomadas: Dictionary) -> int:
	var melhor := -1
	var ms := 1e9
	var d0: float = f.pos.distance_to(ameaca)
	for i in m.mapa.covers_perto(f.pos, K.EX_ARRASTO_MAX):
		if tomadas.has(i): continue
		var cp: Dictionary = m.mapa.covers[i]
		var d: Vector2 = ameaca - cp.pos
		if d.length() < 1.0 or not m.mapa.protege(cp, d.normalized()): continue
		if cp.pos.distance_to(ameaca) < d0: continue
		if ed0 >= 0 and m.mapa.edificio_em(cp.pos) != ed0: continue
		var dist: float = cp.pos.distance_to(f.pos)
		if dist > K.EX_ARRASTO_MAX: continue
		if dist < ms: ms = dist; melhor = i
	return melhor
