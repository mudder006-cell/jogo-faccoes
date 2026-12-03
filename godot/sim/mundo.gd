extends RefCounted
# O mundo da simulação: mapa, soldados, tiros, contatos, métricas. Sem tela, determinístico por semente.
const K = preload("res://sim/constantes.gd")
const Mapa = preload("res://sim/mapa.gd")
const Memoria = preload("res://sim/memoria.gd")
const Soldado = preload("res://sim/soldado.gd")
const Esquadrao = preload("res://sim/esquadrao.gd")
const SoldadoIA = preload("res://ia/soldado_ia.gd")
const Sargento = preload("res://ia/sargento.gd")
const LiderAzul = preload("res://ia/lider.gd")
const LiderVerm = preload("res://ia/lider_vermelho.gd")

const NOMES := ["Karim", "Omar", "Youssef", "Tarek", "Samir", "Nabil", "Hassan", "Idris", "Rami", "Walid",
	"Farid", "Jamal", "Bilal", "Adel", "Malik", "Nasser", "Zaid", "Anwar", "Salim", "Majid", "Ziad", "Hadi"]
const OBJ_PADRAO := 35         # quarteirão (3,4)
const BASE_AZUL := Vector2(8.0, 354.0)

var mapa
var memoria
var rng := RandomNumberGenerator.new()
var t := 0.0
var soldados: Array = []
var esquadroes: Array = []
var contatos := [{}, {}]            # por lado: id -> {pos, t, esq}
var eventos: Array = []             # para a tela (tiros, mortes, explosões...)
var lider_azul
var lider_verm
var objetivo := -1                  # quarteirão ordenado
var fim := ""                       # "", "azul", "vermelho", "empate"
var t_consolidado := 0.0
var t_retirada := 0.0
var rodada := 1
var semente_combate := 0
var stats := {}
var ultimo_sargento_t := 0.0
var gravar_eventos := true

func _init(sem_mapa: int = 1, sem_combate: int = 1, mem = null, mapa_pronto = null) -> void:
	mapa = mapa_pronto if mapa_pronto != null else Mapa.new(sem_mapa)
	memoria = mem if mem != null else Memoria.new()
	semente_combate = sem_combate
	rng.seed = sem_mapa * 1000 + 7      # montagem do cenário: igual em todas as rodadas do mesmo mapa
	_zera_stats()
	_monta()
	rng.seed = sem_combate
	lider_azul = LiderAzul.new(self)
	lider_verm = LiderVerm.new(self)

func _zera_stats() -> void:
	stats = {
		"sob_fogo": [0.0, 0.0], "sob_fogo_cob": [0.0, 0.0],
		"baixas": [0, 0], "baixas_pos": [], "tiros": [0, 0], "assaltos": 0, "assaltos_coord": 0,
		"flancos": [], "replanos": 0, "granadas": 0, "tempo_planejando_ms": 0.0, "ticks": 0,
	}

# ---------- montagem do cenário ----------
func _nome() -> String:
	return NOMES[rng.randi_range(0, NOMES.size() - 1)]

func _cria_esquadrao(lado: int, nome: String, centro: Vector2, n: int = 6) -> Esquadrao:
	var e := Esquadrao.new()
	e.id = esquadroes.size()
	e.lado = lado
	e.nome = nome
	e.efetivo_inicial = n
	var papeis := ["sargento", "fuzileiro", "metralhador", "fuzileiro", "granadeiro", "fuzileiro"]
	for i in n:
		var s := Soldado.new()
		s.id = soldados.size()
		s.lado = lado
		s.esq = e.id
		s.slot = i
		s.papel = papeis[i]
		s.nome = _nome()
		s.arma = "metralhadora" if s.papel == "metralhador" else "fuzil"
		var a: Dictionary = K.ARMAS[s.arma]
		s.municao = a.pente
		s.pentes = a.pentes
		s.granadas = K.GRANADAS if s.papel == "granadeiro" else 0
		if lado == 0:      # batalhão regular: mais treinado
			s.pontaria = rng.randf_range(0.45, 0.85)
			s.reacao = rng.randf_range(0.4, 0.85)
		else:              # milícia defensora
			s.pontaria = rng.randf_range(0.25, 0.6)
			s.reacao = rng.randf_range(0.2, 0.65)
		s.coragem = rng.randf_range(0.3, 0.85)
		s.lideranca = rng.randf_range(0.7, 0.95) if i == 0 else rng.randf_range(0.2, 0.7)
		s.moral = 0.7 + s.coragem * 0.3
		s.pos = centro
		s.dir = Vector2.RIGHT if lado == 0 else Vector2.LEFT
		soldados.append(s)
		e.soldados.append(s)
	e.sargento = e.soldados[0].id
	esquadroes.append(e)
	return e

func _monta() -> void:
	# azul: 3 esquadrões na rua da base, líder na base (não luta)
	for k in 3:
		var c := Vector2(30.0 + k * 22.0, 354.0)
		var e := _cria_esquadrao(0, "Esq. %d" % (k + 1), c)
		var i := 0
		for s in e.soldados:
			var cel = mapa.livre_perto(mapa.cel(c + Vector2(i * 2.0 - 5.0, (i % 2) * 2.0 - 1.0)))
			s.pos = mapa.centro(cel)
			s.postura = 0
			s.ordem = {"tipo": "manter"}
			i += 1
	# vermelho: 2 esquadrões espalhados e 1 de reserva
	var zonas := [35, 27, 36]
	var nomes := ["Def. 1", "Def. 2", "Def. R"]
	for k in 3:
		var e := _cria_esquadrao(1, nomes[k], mapa.centro_quarteirao(zonas[k]))
		e.papel = "defender" if k < 2 else "reserva"
		_posta_defensores(e, zonas[k], k == 2)

func _posta_defensores(e, quarteirao: int, reserva: bool) -> void:
	var r: Rect2i = mapa.quarteiroes[quarteirao]
	var cands_j: Array = []
	var cands_b: Array = []
	for i in mapa.covers.size():
		var cp: Dictionary = mapa.covers[i]
		if r.grow(1).has_point(cp.c):
			if cp.tipo == "janela": cands_j.append(i)
			elif cp.tipo == "baixa": cands_b.append(i)
	_embaralha(cands_j)
	_embaralha(cands_b)
	var usados: Array = []
	for s in e.soldados:
		var pool: Array = cands_j if (s.slot % 2 == 1 or s.papel == "metralhador") else cands_b
		if reserva: pool = cands_b
		if pool.is_empty(): pool = cands_j if not cands_j.is_empty() else cands_b
		var escolhido := -1
		for i in pool:
			var ok := true
			for u in usados:
				if mapa.covers[u].pos.distance_to(mapa.covers[i].pos) < 5.0: ok = false; break
			if ok: escolhido = i; break
		if escolhido < 0 and not pool.is_empty(): escolhido = pool[0]
		if escolhido >= 0:
			usados.append(escolhido)
			s.pos = mapa.covers[escolhido].pos
			s.cp = escolhido
			e.postos[s.id] = escolhido
		else:
			s.pos = mapa.centro_quarteirao(quarteirao)
		s.postura = 1
		s.ordem = {"tipo": "manter"}
		s.dir = Vector2.LEFT

func _embaralha(a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = a[i]; a[i] = a[j]; a[j] = tmp

# ---------- ordem do jogador ----------
func ordem_do_jogador(quarteirao: int) -> void:
	objetivo = quarteirao
	lider_azul.recebe_ordem(quarteirao)

# ---------- passo ----------
func passo() -> void:
	if fim != "": return
	t += K.DT
	stats.ticks += 1
	for s in soldados:
		if s.vivo: SoldadoIA.passo(self, s)
	for e in esquadroes:
		if e.vivos().is_empty(): continue
		Sargento.passo(self, e)
	var t0 := Time.get_ticks_usec()
	lider_azul.passo()
	lider_verm.passo()
	stats.tempo_planejando_ms += (Time.get_ticks_usec() - t0) / 1000.0
	memoria.tempo_passa()
	_confere_fim()

func _confere_fim() -> void:
	if objetivo < 0 and t > 5.0 and lider_azul.plano.is_empty():
		pass
	var az := 0
	var vm := 0
	for s in soldados:
		if not s.vivo: continue
		if s.lado == 0: az += 1
		else: vm += 1
	if az == 0:
		fim = "vermelho"
	elif vm == 0 and objetivo >= 0:
		fim = "azul"
	elif objetivo >= 0:
		var r: Rect2i = mapa.quarteiroes[objetivo].grow(5)
		var verm_dentro := 0
		var azul_dentro := 0
		for s in soldados:
			if not s.vivo: continue
			if r.has_point(mapa.cel(s.pos)):
				if s.lado == 1: verm_dentro += 1
				else: azul_dentro += 1
		if verm_dentro == 0 and azul_dentro >= 3:
			t_consolidado += K.DT
			if t_consolidado >= K.TEMPO_CONSOLIDAR: fim = "azul"
		else:
			t_consolidado = 0.0
		# os azuis estão sem condição de luta?
		var eficazes := 0
		for e in esquadroes:
			if e.lado == 0 and e.capazes().size() >= 3: eficazes += 1
		if eficazes == 0: fim = "vermelho"
	if lider_azul.plano.get("fase", 0) == 5:
		t_retirada += K.DT
		if t_retirada > 25.0: fim = "vermelho"      # o batalhão desistiu e voltou à base
	if t >= K.TEMPO_MAX and fim == "": fim = "empate"
	if fim != "":
		eventos.append({"t": "fim", "quem": fim})

# ---------- consultas ----------
func inimigos_vivos(lado: int) -> Array:
	var r: Array = []
	for s in soldados:
		if s.vivo and s.lado != lado: r.append(s)
	return r

func amigos_vivos(lado: int) -> Array:
	var r: Array = []
	for s in soldados:
		if s.vivo and s.lado == lado: r.append(s)
	return r

func ev(d: Dictionary) -> void:
	if gravar_eventos:
		eventos.append(d)

# multiplicador de proteção de quem está numa célula de cobertura contra um atirador em `de`
func mult_protecao(a, de: Vector2) -> float:
	var c = mapa.cel(a.pos)
	var l = mapa.cover_em.get(c.y * mapa.n + c.x)
	if l == null: return 1.0
	var d = (de - a.pos)
	if d.length() < 0.01: return 1.0
	d = d.normalized()
	var melhor := 1.0
	for i in l:
		var cp: Dictionary = mapa.covers[i]
		if mapa.protege(cp, d):
			melhor = minf(melhor, mapa.mult_cobertura(cp))
	return melhor

func protegido(a, de: Vector2) -> bool:
	return mult_protecao(a, de) < 1.0

func prob_acerto(s, a, d: float) -> float:
	var arma: Dictionary = K.ARMAS[s.arma]
	var p: float = K.PREC_BASE * exp(-d / K.PREC_DIST) * (0.4 + 0.8 * s.pontaria) * arma.prec
	p *= (1.0 - 0.6 * s.sup)
	if s.ferido: p *= 0.6
	if s.movendo: p *= K.MULT_ATIRA_ANDANDO
	var mc := mult_protecao(a, s.pos)
	p *= mc
	if mc >= 1.0:
		if a.postura == 2: p *= K.MULT_DEITADO
		elif a.postura == 1: p *= K.MULT_AGACHADO
	if a.correndo: p *= K.MULT_ALVO_CORRENDO
	return clampf(p, 0.01, 0.9)

func _suprime(a, quanto: float, de: Vector2) -> void:
	var f = 1.3 - a.coragem * 0.6
	a.sup = minf(1.0, a.sup + quanto * f)
	a.tiro_de = de + Vector2(rng.randf_range(-6, 6), rng.randf_range(-6, 6))
	a.tiro_de_t = t

# um disparo (rajada). `a` = alvo visto (ou null para tiro de supressão em `ponto`)
func dispara(s, a, ponto: Vector2) -> void:
	var arma: Dictionary = K.ARMAS[s.arma]
	var rajada: int = arma.rajada
	esquadroes[s.esq].disparou_t = t
	s.municao = maxi(0, s.municao - rajada)
	stats.tiros[s.lado] += rajada
	var fim_tiro := ponto
	var acertou := false
	if a != null:
		var d = s.pos.distance_to(a.pos)
		fim_tiro = a.pos
		s.dir = (a.pos - s.pos).normalized()
		# 1) onde a bala para? Se bate na parede antes do alvo, nada de dano.
		var imp: Vector2 = mapa.ponto_de_impacto(s.pos, a.pos)
		var chega: bool = imp == a.pos
		if not chega: fim_tiro = imp
		for r in rajada:
			if not a.vivo: break
			if chega:
				var p := prob_acerto(s, a, d)
				if rng.randf() < p:
					acertou = true
					_dano(a, s, arma)
				else:
					_suprime(a, K.SUP_TIRO * (1.0 if rajada == 1 else 0.4), s.pos)
			elif imp.distance_to(a.pos) < K.RAIO_SUPRESSAO:
				_suprime(a, K.SUP_TIRO * 0.5, s.pos)
		if chega:
			for e in soldados:
				if e.vivo and e.lado != s.lado and e != a and e.pos.distance_squared_to(a.pos) < 16.0:
					_suprime(e, K.SUP_TIRO * 0.5, s.pos)
	else:
		var ang := rng.randf() * TAU
		fim_tiro = ponto + Vector2(cos(ang), sin(ang)) * rng.randf_range(0.0, 3.5)
		s.dir = (fim_tiro - s.pos).normalized() if s.pos.distance_to(fim_tiro) > 0.1 else s.dir
		fim_tiro = mapa.ponto_de_impacto(s.pos, fim_tiro)
		var escala := 1.0 if rajada == 1 else 1.6
		for e in soldados:
			if not e.vivo or e.lado == s.lado: continue
			var dd = e.pos.distance_to(fim_tiro)
			if dd < K.RAIO_SUPRESSAO:
				_suprime(e, K.SUP_TIRO * escala * (1.0 - dd / K.RAIO_SUPRESSAO), s.pos)
				if dd < 1.5 and rng.randf() < K.CHANCE_ACERTO_SUPRESSAO * rajada and mult_protecao(e, s.pos) >= 1.0:
					_dano(e, s, arma)
					acertou = true
	ev({"t": "tiro", "de": s.pos, "para": fim_tiro, "arma": s.arma, "acerto": acertou, "lado": s.lado, "id": s.id})
	_revela(s)

func _dano(a, s, arma: Dictionary) -> void:
	var dano: float = arma.dano + rng.randf_range(-arma.dano_var, arma.dano_var)
	_aplica_dano(a, s, dano)

func _aplica_dano(a, s, dano: float) -> void:
	if not a.vivo: return
	var tinha_ferido: bool = a.ferido
	a.vida -= dano
	a.moral = maxf(0.0, a.moral - 0.08)
	_suprime(a, 0.3, s.pos)
	a.ultimo_agressor = s.id
	ev({"t": "acerto", "pos": a.pos, "lado": a.lado})
	if a.vida <= 0.0:
		_mata(a, s)
	elif a.vida < K.LIMITE_FERIDO and not tinha_ferido:
		a.ferido = true
		a.postura = 2
		a.abrigo_t = -99.0
		if a.lado == 0:
			memoria.baixa(a.pos, s.pos, true)
			stats.baixas_pos.append({"t": t, "pos": a.pos, "morto": false})
		ev({"t": "ferido", "pos": a.pos, "id": a.id})

func _mata(a, s) -> void:
	a.vivo = false
	a.vida = 0.0
	a.postura = 2
	a.movendo = false
	s.baixas_causadas += 1
	stats.baixas[a.lado] += 1
	esquadroes[a.esq].perdas += 1
	contatos[1 - a.lado].erase(a.id)
	for e in esquadroes:
		e.conhecidos.erase(a.id)
	if a.lado == 0:
		memoria.baixa(a.pos, s.pos, false)
		stats.baixas_pos.append({"t": t, "pos": a.pos, "morto": true})
	ev({"t": "morte", "pos": a.pos, "id": a.id, "lado": a.lado})
	for f in soldados:
		if f.vivo and f.lado == a.lado and f.pos.distance_squared_to(a.pos) < 625.0:
			f.moral = maxf(0.0, f.moral - K.MORAL_BAIXA_MORTE * (1.0 - f.coragem * 0.5))
	# sargento morto: quem tem mais liderança assume
	var e = esquadroes[a.esq]
	if e.sargento == a.id:
		var melhor = null
		for f in e.soldados:
			if f.vivo and (melhor == null or f.lideranca > melhor.lideranca): melhor = f
		if melhor != null:
			e.sargento = melhor.id
			ev({"t": "texto", "msg": "%s: %s assume o comando do esquadrão." % [e.nome, melhor.nome]})

# o clarão e o barulho do tiro denunciam quem atirou
func _revela(s) -> void:
	if t - s.scan_revela < 1.2: return
	s.scan_revela = t
	for e in soldados:
		if not e.vivo or e.lado == s.lado: continue
		var d = e.pos.distance_to(s.pos)
		if d > K.AUDICAO: continue
		var esq = esquadroes[e.esq]
		var v = mapa.vista(e.pos, s.pos) if d < 90.0 else 2
		if v != 2 and rng.randf() < 0.45 * (0.5 + e.reacao):
			registra_contato(e, s, s.pos)
		elif d < 85.0:
			esq.ruidos.append({"pos": s.pos + Vector2(rng.randf_range(-10, 10), rng.randf_range(-10, 10)), "t": t})
			if esq.ruidos.size() > 6: esq.ruidos.pop_front()

# `e` avista `s` (relata ao esquadrão e ao líder)
func registra_contato(e, s, pos: Vector2) -> void:
	var esq = esquadroes[e.esq]
	esq.conhecidos[s.id] = {"pos": pos, "t": t}
	esq.contato_t = t
	contatos[e.lado][s.id] = {"pos": pos, "t": t, "esq": e.esq}

# granada (lança-granadas) em `ponto`
func granada(s, ponto: Vector2) -> void:
	s.granadas -= 1
	stats.granadas += 1
	ev({"t": "granada", "de": s.pos, "para": ponto, "lado": s.lado})
	for e in soldados:
		if not e.vivo or e.lado == s.lado: continue
		var d = e.pos.distance_to(ponto)
		if d <= K.GRANADA_RAIO * 2.0:
			_suprime(e, 0.8, s.pos)
		if d <= K.GRANADA_RAIO:
			var dano: float = K.GRANADA_DANO * (1.0 - d / K.GRANADA_RAIO * 0.7)
			if mapa.vista(ponto, e.pos) == 2: dano *= 0.3
			_aplica_dano(e, s, dano)
	_revela(s)

func porcentagem_cobertura(lado: int) -> float:
	var a: float = stats.sob_fogo[lado]
	return 100.0 * stats.sob_fogo_cob[lado] / a if a > 0.0 else 0.0
