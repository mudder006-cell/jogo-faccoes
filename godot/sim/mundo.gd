extends RefCounted
# O mundo da simulação: mapa, soldados, tiros, contatos, métricas. Sem tela, determinístico por semente.
const K = preload("res://sim/constantes.gd")
const Mapa = preload("res://sim/mapa.gd")
const Memoria = preload("res://sim/memoria.gd")
const Soldado = preload("res://sim/soldado.gd")
const Esquadrao = preload("res://sim/esquadrao.gd")
const SoldadoIA = preload("res://ia/soldado_ia.gd")
const Sargento = preload("res://ia/sargento.gd")
const Exercicios = preload("res://ia/exercicios.gd")
const LiderAzul = preload("res://ia/lider.gd")
const LiderVerm = preload("res://ia/lider_vermelho.gd")

const NOMES := ["Karim", "Omar", "Youssef", "Tarek", "Samir", "Nabil", "Hassan", "Idris", "Rami", "Walid",
	"Farid", "Jamal", "Bilal", "Adel", "Malik", "Nasser", "Zaid", "Anwar", "Salim", "Majid", "Ziad", "Hadi"]
const OBJ_PADRAO := 35         # quarteirão (3,4)
const OBJ_ESPELHO := 28        # cenário espelhado (o vermelho ataca): reflexo do (3,4)
const BASE_AZUL := Vector2(8.0, 354.0)
const BASE_VERM_ATAQUE := Vector2(354.0, 6.0)   # cenário espelhado: o vermelho ataca vindo do canto oposto

var mapa
var memoria
var rng := RandomNumberGenerator.new()
var t := 0.0
var soldados: Array = []
var esquadroes: Array = []
var contatos := [{}, {}]            # por lado: id -> {pos, t, esq}
var eventos: Array = []             # para a tela (tiros, mortes, explosões...)
var lider_atac        # líder do lado que ataca (planeja em fases)
var lider_azul        # (apelido de lider_atac, por compatibilidade)
var lider_verm        # líder simples do lado que defende
var atacante := 0     # lado que ataca (0 = azul, padrão)
var lider_def_base := Vector2(300.0, 200.0)
var tiros_t := [[], []]            # instantes dos tiros mirados por lado (o líder "ouve" o fogo)
var causa := "bala"
var medir := true                  # liga as medidas de diagnóstico (custam um pouco)
var pend_expo := {}                # defensor que se levantou para atirar: {t, obs}
var fumacas: Array = []             # {pos, t_ini, t_fim}
var objetivo := -1                  # quarteirão ordenado
var fim := ""                       # "", "azul", "vermelho", "empate"
var t_consolidado := 0.0
var t_retirada := 0.0
var rodada := 1
var semente_combate := 0
var stats := {}
var ultimo_sargento_t := 0.0
var gravar_eventos := true

var reserva_vermelha := false      # cenário: o defensor tem um 3º esquadrão de reserva?
var inicial := [0, 0]
var exercicios := true           # manual de exercícios do sargento ligado (rodada 7)
var supm_atual := -1
var ex_permitidos: Array = []     # só para testes: restringe a estes exercícios (vazio = todos)
var arrastos: Array = []          # feridos sendo arrastados: {resc, ferido}
var granadas_pend: Array = []     # granadas no chão esperando o pavio: {t, pos, z, s}
var sem_plano := false          # modo de comparação: o líder só manda avançar direto ao quarteirão
var n_esq_atac := 3
var n_esq_def := 2
var bonus_qualidade := [0.0, 0.0]   # parâmetro do cenário: soma à pontaria/reação do lado (padrão 0 = iguais)

func _init(sem_mapa: int = 1, sem_combate: int = 1, mem = null, mapa_pronto = null, opcoes: Dictionary = {}) -> void:
	reserva_vermelha = opcoes.get("reserva_vermelha", false)
	atacante = opcoes.get("atacante", 0)
	sem_plano = opcoes.get("plano", "lider") == "nenhum"
	exercicios = opcoes.get("exercicios", true)
	n_esq_atac = opcoes.get("esq_atacante", 3)       # cenário: esquadrões de 6 por lado
	n_esq_def = opcoes.get("esq_defensor", 2)
	bonus_qualidade = [opcoes.get("bonus_qualidade_azul", 0.0), opcoes.get("bonus_qualidade_vermelho", 0.0)]
	mapa = mapa_pronto if mapa_pronto != null else Mapa.new(sem_mapa)
	memoria = mem if mem != null else Memoria.new()
	semente_combate = sem_combate
	rng.seed = sem_mapa * 1000 + 7      # montagem do cenário: igual em todas as rodadas do mesmo mapa
	_zera_stats()
	_monta()
	rng.seed = sem_combate
	for so in soldados: inicial[so.lado] += 1
	lider_def_base = mapa.centro_quarteirao(objetivo_padrao())
	lider_atac = LiderAzul.new(self, atacante, BASE_AZUL if atacante == 0 else BASE_VERM_ATAQUE)
	lider_azul = lider_atac
	lider_verm = LiderVerm.new(self, 1 - atacante)

func _zera_stats() -> void:
	stats = {
		"sob_fogo": [0.0, 0.0], "sob_fogo_cob": [0.0, 0.0],
		"baixas": [0, 0], "acertos": [0, 0], "acertos_amigos": 0, "feridos": [0, 0], "baixas_pos": [], "tiros": [0, 0], "cat": [{}, {}], "mortes": [], "expl": {"rpg": 0, "granada": 0, "perto": 0, "mortos": 0, "feridos": 0, "motivos": {}}, "prender": {"t": 0.0, "def_ticks": 0, "def_sup": 0, "ge2": 0, "ticks": 0}, "expo": [], "cegas": [0, 0], "entradas": [0, 0, 0, 0, 0, 0], "assalto_motivos": {}, "flanco": {"iniciados": 0, "chegaram": 0, "baixas": 0, "perdidos": 0}, "assaltos_total": 0, "razoes": [], "sync": [], "fumaca": {"lancadas": 0, "cruz_fumaca": 0, "cruz_expostos": 0, "cruz_livres": 0}, "salva": {"disp": 0, "perto": 0}, "mirados": [0, 0], "vigia_tiros": 0, "pontos_sup_ticks": 0, "pontos_sup_n": 0, "fase_t": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0], "motivos": {}, "t_contato": -1.0, "t_posicao": -1.0, "t_flanco": -1.0, "t_assalto": -1.0, "assaltos": 0, "assaltos_coord": 0,
		"flancos": [], "ex": {}, "supm": {"cegas": [0, 0], "ticks": [0, 0, 0, 0], "tiros": [0, 0], "acertos": [0, 0], "janela": []}, "replanos": 0, "granadas": 0, "tempo_planejando_ms": 0.0, "ticks": 0,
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
	var papeis := ["sargento", "fuzileiro", "metralhador", "fuzileiro", "granadeiro", "antitanque"]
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
		s.foguetes = K.FOGUETES if s.papel == "antitanque" else 0
		s.fumacas = K.FUMACA_N if s.papel == "granadeiro" else 0
		s.pontaria = clampf(rng.randf_range(0.35, 0.75) + bonus_qualidade[lado], 0.05, 1.0)   # mesma faixa para os dois lados
		s.reacao = clampf(rng.randf_range(0.3, 0.8) + bonus_qualidade[lado], 0.05, 1.0)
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
	# atacante: 3 esquadrões na rua da base, líder na base (não luta); no cenário espelhado o ataque é do vermelho
	var at := atacante
	for k in n_esq_atac:
		var c := Vector2(30.0 + k * 22.0, 354.0) if at == 0 else Vector2(330.0 - k * 22.0, 6.0)
		var e := _cria_esquadrao(at, "Esq. %d" % (k + 1), c)
		var i := 0
		for s in e.soldados:
			var cel = mapa.livre_perto(mapa.cel(c + Vector2(i * 2.0 - 5.0, (i % 2) * 2.0 - 1.0)))
			s.pos = mapa.centro(cel)
			s.postura = 0
			s.ordem = {"tipo": "manter"}
			s.dir = Vector2.RIGHT if at == 0 else Vector2.LEFT
			i += 1
	# defensor: 2 esquadrões espalhados em casas e muros (e, opcional, 1 de reserva)
	var zonas := [35, 27, 36] if at == 0 else [28, 36, 27]
	var nomes := ["Def. 1", "Def. 2", "Def. R"]
	for k in (3 if reserva_vermelha else n_esq_def):
		var e := _cria_esquadrao(1 - at, nomes[k], mapa.centro_quarteirao(zonas[k]))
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
			s.andar = mapa.covers[escolhido].get("andar", 0)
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
func objetivo_padrao() -> int:
	return OBJ_PADRAO if atacante == 0 else OBJ_ESPELHO

func ordem_do_jogador(quarteirao: int) -> void:
	objetivo = quarteirao
	lider_atac.recebe_ordem(quarteirao)

# ---------- passo ----------
func passo() -> void:
	if fim != "": return
	t += K.DT
	stats.ticks += 1
	if not granadas_pend.is_empty():
		if exercicios: Exercicios.granadas(self)
		for i in range(granadas_pend.size() - 1, -1, -1):
			var g: Dictionary = granadas_pend[i]
			if t < g.t: continue
			granadas_pend.remove_at(i)
			ev({"t": "explosivo", "de": g.de, "para": g.pos, "z": g.z, "rpg": false, "lado": g.s.lado, "oz": g.oz})
			causa = "granada"
			explosao(g.pos, g.z, g.s, false)
			causa = "bala"
			Exercicios.granada_explodiu(self, g)
	for s in soldados:
		if s.vivo: SoldadoIA.passo(self, s)
	if not arrastos.is_empty(): Exercicios.arrasta(self)
	for e in esquadroes:
		if e.vivos().is_empty(): continue
		Sargento.passo(self, e)
	var t0 := Time.get_ticks_usec()
	lider_atac.passo()
	lider_verm.passo()
	stats.tempo_planejando_ms += (Time.get_ticks_usec() - t0) / 1000.0
	memoria.tempo_passa()
	if medir: _medidas()
	for i in range(fumacas.size() - 1, -1, -1):
		if t >= fumacas[i].t_fim: fumacas.remove_at(i)
	_confere_fim()

func nome_lado(l: int) -> String:
	return "azul" if l == 0 else "vermelho"

func _medidas() -> void:
	# (b) supressão dos defensores na fase "prender"
	if lider_atac.plano.get("fase", -1) == 1:
		stats.prender.t += K.DT
		stats.prender.ticks += 1
		var n_sup := 0
		var alvo_p: Vector2 = lider_atac.plano.get("alvo", Vector2.ZERO)
		for s in soldados:
			if s.vivo and s.lado != atacante and s.pos.distance_to(alvo_p) < 30.0:      # só os defensores do alvo
				stats.prender.def_ticks += 1
				if s.sup > 0.5:
					stats.prender.def_sup += 1
					n_sup += 1
		if n_sup >= 2: stats.prender.ge2 += 1
	# (b2) supressão na fase de flanco/assalto: os defensores perto do alvo estão suprimidos?
	var fz: int = lider_atac.plano.get("fase", -1)
	if fz == 2 or fz == 3:
		var alvo_s: Vector2 = lider_atac.plano.get("alvo", Vector2.ZERO)
		for s in soldados:
			if s.vivo and not s.ferido and s.lado != atacante and s.pos.distance_to(alvo_s) < 40.0:
				stats.supm.ticks[0] += 1
				if s.sup >= K.SUP_ATIRA_POUCO: stats.supm.ticks[1] += 1
				if s.sup >= K.SUP_AGACHADO_NAO_ATIRA: stats.supm.ticks[2] += 1
	# (c) defensor exposto: ninguém atirou nele em 2 s?
	for id in pend_expo.keys():
		if t - pend_expo[id].t > 2.0:
			stats.expo.append({"obs": pend_expo[id].obs, "atraso": -1.0})
			pend_expo.erase(id)

func _confere_fim() -> void:
	var at := atacante
	var df := 1 - at
	var n := [0, 0]
	for s in soldados:
		if em_combate(s): n[s.lado] += 1        # só conta quem ainda pode lutar (não ferido e com munição)
	if n[at] == 0:
		fim = nome_lado(df)
	elif n[df] == 0 and objetivo >= 0:
		fim = nome_lado(at)
	elif objetivo >= 0:
		var r: Rect2i = mapa.quarteiroes[objetivo].grow(5)
		var dentro := [0, 0]
		for s in soldados:
			if em_combate(s) and r.has_point(mapa.cel(s.pos)): dentro[s.lado] += 1
		if dentro[df] == 0 and dentro[at] >= 3:
			t_consolidado += K.DT
			if t_consolidado >= K.TEMPO_CONSOLIDAR: fim = nome_lado(at)
		else:
			t_consolidado = 0.0
		# lado sem nenhum esquadrão em condição de luta perde (igual para os dois)
		var ef := [0, 0]
		for e in esquadroes:
			var fc := 0.0
			for so in e.soldados:
				if em_combate(so): fc += 1.0
				elif so.vivo and so.ferido: fc += 0.5
			if fc >= 2.5: ef[e.lado] += 1
		if ef[at] == 0: fim = nome_lado(df)
		elif ef[df] == 0: fim = nome_lado(at)
	# colapso por moral, igual para os dois lados: quem sobra com 1/3 ou menos do efetivo contra o dobro desiste
	if t > 60.0 and objetivo >= 0 and fim == "":
		if n[df] * 3 <= inicial[df] and n[at] >= 2 * n[df]: fim = nome_lado(at)
		elif n[at] * 3 <= inicial[at] and n[df] >= 2 * n[at]: fim = nome_lado(df)
	if lider_atac.plano.get("fase", 0) == 5:      # o líder desistiu do quarteirão: o ataque fracassou
		t_retirada += K.DT
		if t_retirada > 25.0 and fim == "": fim = nome_lado(df)
	if t >= K.TEMPO_MAX and fim == "": fim = "empate"
	if fim != "":
		eventos.append({"t": "fim", "quem": fim})

# soldado em condição de lutar: vivo, não ferido e com algo para atirar (igual para os dois lados)
func em_combate(s) -> bool:
	if not s.vivo or s.ferido: return false
	return s.municao > 0 or s.pentes > 0 or s.foguetes > 0 or s.granadas > 0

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

# Altura do obstáculo da cobertura VÁLIDA que protege `a` de um atirador em `desde` (-1 = nenhuma).
func cobertura_contra(a, desde: Vector2) -> float:
	var c = mapa.cel(a.pos)
	var l = mapa.cover_em.get(c.y * mapa.n + c.x)
	if l == null: return -1.0
	var d: Vector2 = desde - a.pos
	if d.length() < 0.01: return -1.0
	d = d.normalized()
	var topo := -1.0
	for i in l:
		var cp: Dictionary = mapa.covers[i]
		if cp.get("andar", 0) != a.andar: continue
		if not mapa.protege(cp, d): continue      # só vale se válida e se protege DESTA direção
		var h := 1.75
		match cp.tipo:
			"baixa":
				var o: Vector2i = cp.c + Vector2i(cp.dir)
				h = mapa.altura_cel[o.y * mapa.n + o.x]
			"janela": h = 0.9
		topo = maxf(topo, h)
	return topo

# gesto do atirador atrás da cobertura válida contra `desde`: "levanta" (acima do muro baixo), "quina" (inclinado na
# quina da parede: só uma tira do corpo aparece), "janela" ou "" (sem cobertura: de pé/agachado)
func gesto_contra(a, desde: Vector2) -> String:
	a.gesto_cp = -1
	if not K.FISICA_R7: return ""
	var c = mapa.cel(a.pos)
	var l = mapa.cover_em.get(c.y * mapa.n + c.x)
	if l == null: return ""
	var d: Vector2 = desde - a.pos
	if d.length() < 0.01: return ""
	d = d.normalized()
	var g := ""
	for i in l:
		var cp: Dictionary = mapa.covers[i]
		if cp.get("andar", 0) != a.andar or not mapa.protege(cp, d): continue
		match cp.tipo:
			"baixa": g = "levanta"
			"parede":
				a.gesto_cp = i
				return "quina"
			"janela": g = "janela"
	return g

# Regra única de exposição (provisória, constantes.gd): escondido = 0,5 m e não enxerga por cima da cobertura;
# olhar por cima expõe só a cabeça (0,25 m acima do topo); atirar expõe cabeça e ombros (0,55 m acima do topo).
# Sem cobertura que proteja daquela direção vale a postura real.
func altura_corpo(a, desde: Vector2) -> float:
	var postura_h: float = K.ALT_DE_PE if (a.postura == 0 or a.movendo) else (K.ALT_AGACHADO if a.postura == 1 else K.ALT_DEITADO)
	if not a.movendo:
		var topo := cobertura_contra(a, desde)
		if topo >= 0.0:
			if t < a.exposto_ate: return minf(K.ALT_DE_PE, topo + K.EXPOE_OMBROS)
			if t < a.peek_ate: return minf(K.ALT_DE_PE, topo + K.EXPOE_CABECA)
			return K.ALT_ESCONDIDO
	if a.postura == 2 and not a.movendo and t < a.exposto_ate: return K.ALT_DEITADO + 0.35
	return postura_h

func topo_cobertura_celula(s) -> float:
	var c = mapa.cel(s.pos)
	var l = mapa.cover_em.get(c.y * mapa.n + c.x)
	var topo := -1.0
	if l != null and not s.movendo:
		for i in l:
			var cp: Dictionary = mapa.covers[i]
			if cp.get("andar", 0) != s.andar or not cp.get("valido", true): continue
			var h := 1.75
			match cp.tipo:
				"baixa":
					var o: Vector2i = cp.c + Vector2i(cp.dir)
					h = mapa.altura_cel[o.y * mapa.n + o.x]
				"janela": h = 0.9
			topo = maxf(topo, h)
	return topo

# altura do olho/cano: com cobertura (qualquer direção), espiando ou atirando fica pouco acima do topo; escondido, a 0,5 m
func z_olho(s, exposto: bool = true) -> float:
	var z: float = s.andar * mapa.PE
	var c = mapa.cel(s.pos)
	var l = mapa.cover_em.get(c.y * mapa.n + c.x)
	var topo := -1.0
	if l != null and not s.movendo:
		for i in l:
			var cp: Dictionary = mapa.covers[i]
			if cp.get("andar", 0) != s.andar or not cp.get("valido", true): continue
			var h := 1.75
			match cp.tipo:
				"baixa":
					var o: Vector2i = cp.c + Vector2i(cp.dir)
					h = mapa.altura_cel[o.y * mapa.n + o.x]
				"janela": h = 0.9
			topo = maxf(topo, h)
	if topo >= 0.0:
		return z + (minf(K.OLHO_DE_PE, topo + K.EXPOE_CABECA) if exposto else K.ALT_ESCONDIDO)
	if s.postura == 2 and not s.movendo: return z + (K.OLHO_DEITADO + 0.25 if t < s.exposto_ate else K.OLHO_DEITADO)
	return z + (K.OLHO_DE_PE if s.postura == 0 or s.movendo else 1.0)

func fumaca_bloqueia(p1: Vector2, p2: Vector2) -> bool:
	for f in fumacas:
		if t < f.t_ini: continue
		var seg := p2 - p1
		var l2 := seg.length_squared()
		var u := 0.0 if l2 < 0.0001 else clampf((f.pos - p1).dot(seg) / l2, 0.0, 1.0)
		if (p1 + seg * u).distance_to(f.pos) < K.FUMACA_RAIO: return true
	return false

func fumaca_em(p: Vector2) -> bool:
	for f in fumacas:
		if t >= f.t_ini and f.pos.distance_to(p) < K.FUMACA_RAIO: return true
	return false

func lanca_fumaca(s, ponto: Vector2) -> void:
	s.fumacas -= 1
	stats.fumaca.lancadas += 1
	var pos: Vector2 = ponto + Vector2(rng.randfn(0.0, 2.0), rng.randfn(0.0, 2.0))
	fumacas.append({"pos": pos, "t_ini": t + K.FUMACA_ATRASO, "t_fim": t + K.FUMACA_ATRASO + K.FUMACA_DUR})
	ev({"t": "fumaca", "de": s.pos, "para": pos, "dur": K.FUMACA_DUR})

func ve(s, a) -> bool:
	if not fumacas.is_empty() and fumaca_bloqueia(s.pos, a.pos): return false
	if s.sup > K.SUP_AGACHADO_NAO_ATIRA and cobertura_contra(s, a.pos) >= 0.0 and t >= s.exposto_ate and t >= s.peek_ate:
		return false      # cabeça baixa sob fogo pesado: não enxerga
	var ze := z_olho(s)
	var h := altura_corpo(a, s.pos)
	var base: float = a.andar * mapa.PE
	if mapa.raio3(s.pos, ze, a.pos, base + h * 0.95) >= 1.0: return true
	return mapa.raio3(s.pos, ze, a.pos, base + h * 0.55) >= 1.0

func tiros_recentes(lado: int, janela: float) -> int:
	var n := 0
	for x in tiros_t[lado]:
		if t - x <= janela: n += 1
	return n

func _sigma(s, arma: Dictionary, so_suprimir: bool) -> float:
	var sg: float = (K.DISP_BASE - K.DISP_PONT * s.pontaria) * arma.disp
	sg *= (1.0 + K.DISP_SUP * s.sup)
	if s.ferido: sg *= K.DISP_FERIDO
	if s.movendo: sg *= K.DISP_ANDANDO
	if s.postura == 1: sg *= K.DISP_AGACHADO
	elif s.postura == 2: sg *= K.DISP_DEITADO
	if so_suprimir: sg += K.DISP_SUPRESSAO_TIRO
	if s.mirado: sg *= K.DISP_MIRADO
	return sg

func _suprime(a, quanto: float, de: Vector2) -> void:
	var f = 1.3 - a.coragem * 0.6
	a.sup = minf(1.0, a.sup + quanto * f)
	a.tiro_de = de + Vector2(rng.randf_range(-6, 6), rng.randf_range(-6, 6))
	a.tiro_de_t = t

# Um disparo (rajada). `a` = alvo visto (ou null: tiro de supressão em `ponto`).
# Cada bala é um raio 3D com erro angular (rng da simulação) que segue até bater na geometria
# (parede, janela, muro, carro, entulho, laje) ou num corpo (altura conforme postura/exposição).
func dispara(s, a, ponto: Vector2) -> void:
	causa = "bala"
	var arma: Dictionary = K.ARMAS[s.arma]
	var rajada: int = arma.rajada
	esquadroes[s.esq].disparou_t = t
	s.municao = maxi(0, s.municao - rajada)
	stats.tiros[s.lado] += rajada
	var o: Vector2 = s.pos
	var oz := z_olho(s)
	if medir and a != null:
		if s.lado != atacante and not pend_expo.has(s.id):
			var obs := 0
			for f in soldados:
				if f.vivo and f.lado == atacante and f.pos.distance_to(s.pos) < K.VISAO and ve(f, s): obs += 1
			pend_expo[s.id] = {"t": t, "obs": obs}
		elif s.lado == atacante and pend_expo.has(a.id):
			stats.expo.append({"obs": pend_expo[a.id].obs, "atraso": t - pend_expo[a.id].t})
			pend_expo.erase(a.id)
	var fz_d: int = lider_atac.plano.get("fase", -1)
	if medir and s.lado != atacante and a != null and (fz_d == 2 or fz_d == 3):
		stats.supm.tiros[1 if s.sup >= K.SUP_ATIRA_POUCO else 0] += rajada
		supm_atual = 1 if s.sup >= K.SUP_ATIRA_POUCO else 0
	else: supm_atual = -1
	if a == null: stats.cegas[s.lado] += rajada
	else: stats.mirados[s.lado] += rajada
	if s.mirado: stats.vigia_tiros += 1
	if a != null:
		tiros_t[s.lado].append(t)
		if tiros_t[s.lado].size() > 400: tiros_t[s.lado] = tiros_t[s.lado].slice(200)
		s.exposto_ate = t + K.EXPOE_DEPOIS        # tiro mirado: expõe cabeça e ombros
		s.gesto = gesto_contra(s, a.pos)
	else:
		# tiro de supressão é "às cegas": a arma sobe por cima da cobertura mas o corpo não se expõe
		var topo_c := topo_cobertura_celula(s)
		if topo_c >= 0.0: oz = s.andar * mapa.PE + topo_c + 0.15
	var alvo2: Vector2 = ponto
	var alvoz := 1.0
	if a != null:
		alvo2 = a.pos
		alvoz = a.andar * mapa.PE + 0.7 * maxf(altura_corpo(a, s.pos), K.ALT_AGACHADO)
	var d2 := o.distance_to(alvo2)
	if d2 < 0.5: return
	var dir2: Vector2 = (alvo2 - o) / d2
	s.dir = dir2
	var slope0 := (alvoz - oz) / d2
	var sg := _sigma(s, arma, a == null)
	var comp := minf(d2 + 40.0, 320.0)
	var acertou := false
	var fim_tiro := alvo2
	var fim_zz := alvoz
	var escala_sup := 1.0 if rajada == 1 else 0.45
	var sup_efetiva := false
	var mg: bool = s.arma == "metralhadora"
	for r in rajada:
		var yaw := rng.randfn(0.0, sg)
		var dd := dir2.rotated(yaw)
		var slope := tan(atan(slope0) + rng.randfn(0.0, sg * 0.7))
		var fim_x := o + dd * comp
		var far_z := oz + slope * comp
		var s_ini := 0.0
		var mult := 1.0
		var barreiras := 0
		var s_fim := comp
		var vitima = null
		var s_vit := 0.0
		while true:
			var o_s := o + dd * s_ini
			var rem := comp - s_ini
			if rem < 1.0: break
			var tb = mapa.raio3(o_s, oz + slope * s_ini, fim_x, far_z)
			var alc = s_ini + tb * rem
			s_vit = alc
			for e in soldados:
				if not e.vivo or e == s: continue
				var w: Vector2 = e.pos - o
				var s2 := w.dot(dd)
				if s2 < maxf(0.5, s_ini - 0.1) or s2 > alc: continue
				var larg: float = K.RAIO_CORPO
				if e.gesto == "quina" and t < e.exposto_ate and e.gesto_cp >= 0 and mapa.protege(mapa.covers[e.gesto_cp], (o - e.pos).normalized()):
					larg *= K.QUINA_PERFIL        # a parede só protege de onde ela protege
				if absf(w.x * dd.y - w.y * dd.x) > larg: continue
				if s2 >= s_vit: continue
				var zr := oz + slope * s2
				var base: float = e.andar * mapa.PE
				if zr >= base and zr <= base + altura_corpo(e, o):
					vitima = e
					s_vit = s2
			if vitima != null:
				s_fim = s_vit
				break
			s_fim = alc
			if tb >= 1.0: break
			var ci: int = mapa.ult_bloqueio
			if ci < 0: break
			var rompeu: bool = mapa.desgasta(ci, K.RES_BALA[s.arma], false)
			if rompeu:
				s_ini = alc - 0.05
				continue
			if barreiras < 2 and rng.randf() < mapa.pen_chance(ci, mg):
				barreiras += 1
				mult *= K.PEN_DANO
				s_ini = s_ini + mapa.ult_saida * rem + 0.05      # só o mínimo para sair da célula atravessada
				continue
			break
		var fim := o + dd * s_fim
		# supressão: quem está perto da trajetória (ou do ponto onde parou)
		for e in soldados:
			if not e.vivo or e.lado == s.lado or e == vitima: continue
			var w2: Vector2 = e.pos - o
			var s3 := clampf(w2.dot(dd), 0.0, s_fim)
			if s3 < 0.5 and w2.length() > K.SUP_RAIO_BALA: continue
			var q = e.pos.distance_to(o + dd * s3)
			if q < K.SUP_RAIO_BALA:
				_suprime(e, K.SUP_TIRO * escala_sup * (1.0 - q / K.SUP_RAIO_BALA), o)
				if a == null and s.lado == atacante: sup_efetiva = true
		if vitima != null:
			if vitima.lado != s.lado: acertou = true
			_dano(vitima, s, arma, mult)
		if r == 0:
			fim_tiro = fim
			fim_zz = oz + slope * s_fim
	if a == null and s.lado == atacante and medir:
		stats.supm.cegas[0] += 1
		if sup_efetiva: stats.supm.cegas[1] += 1
	if supm_atual >= 0 and acertou: stats.supm.acertos[supm_atual] += 1
	ev({"t": "tiro", "de": o, "para": fim_tiro, "arma": s.arma, "acerto": acertou, "lado": s.lado, "id": s.id, "z": oz, "fz": fim_zz})
	_revela(s)

func _dano(a, s, arma: Dictionary, mult: float = 1.0) -> void:
	var dano: float = (arma.dano + rng.randf_range(-arma.dano_var, arma.dano_var)) * mult
	_aplica_dano(a, s, dano)

func _aplica_dano(a, s, dano: float) -> void:
	if not a.vivo: return
	var tinha_ferido: bool = a.ferido
	if a.lado != s.lado: stats.acertos[s.lado] += 1
	else: stats.acertos_amigos += 1
	a.vida -= dano
	a.moral = maxf(0.0, a.moral - 0.08)
	_suprime(a, 0.3, s.pos)
	a.ultimo_agressor = s.id
	ev({"t": "acerto", "pos": a.pos, "lado": a.lado})
	if a.vida <= 0.0:
		_mata(a, s)
	elif a.vida < K.LIMITE_FERIDO and not tinha_ferido:
		stats.feridos[a.lado] += 1
		if medir and a.lado != atacante and (causa == "rpg" or causa == "granada"): stats.expl.feridos += 1
		a.ferido = true
		a.postura = 2
		a.abrigo_t = -99.0
		if a.lado == atacante:
			memoria.baixa(a.pos, s.pos, true)
			stats.baixas_pos.append({"t": t, "pos": a.pos, "morto": false})
		ev({"t": "ferido", "pos": a.pos, "id": a.id})

func _mata(a, s) -> void:
	stats.mortes.append({"lado": a.lado, "t": t, "dist": a.pos.distance_to(s.pos), "movendo": a.movendo, "cob": cobertura_contra(a, s.pos) >= 0.0,
		"papel": esquadroes[a.esq].papel, "fase": lider_atac.plano.get("fase", -1) if a.lado == atacante else -1, "andar_atirador": s.andar, "postura": a.postura, "sup": a.sup,
		"atirador_exposto": t < s.exposto_ate, "atirador_esq": esquadroes[s.esq].nome, "causa": causa, "ferido": a.ferido})
	a.vivo = false
	a.vida = 0.0
	a.postura = 2
	a.movendo = false
	s.baixas_causadas += 1
	stats.baixas[a.lado] += 1
	if medir and a.lado != atacante and (causa == "rpg" or causa == "granada"): stats.expl.mortos += 1
	esquadroes[a.esq].perdas += 1
	contatos[1 - a.lado].erase(a.id)
	for e in esquadroes:
		e.conhecidos.erase(a.id)
	if a.lado == atacante:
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
		# clarão e estampido: quem tem linha de visão 3D até o atirador (e não está de cabeça baixa) o localiza
		if d < K.VISAO * 1.2 and ve(e, s):
			if rng.randf() < 0.85 * (1.0 - 0.5 * d / K.AUDICAO) * (0.6 + 0.4 * e.reacao):
				registra_contato(e, s, s.pos)
				continue
		if d < 150.0:
			esq.ruidos.append({"pos": s.pos + Vector2(rng.randf_range(-8, 8), rng.randf_range(-8, 8)), "t": t})
			if esq.ruidos.size() > 6: esq.ruidos.pop_front()

# `e` avista `s` (relata ao esquadrão e ao líder)
func registra_contato(e, s, pos: Vector2) -> void:
	var esq = esquadroes[e.esq]
	esq.conhecidos[s.id] = {"pos": pos, "t": t}
	esq.contato_t = t
	contatos[e.lado][s.id] = {"pos": pos, "t": t, "esq": e.esq}

# Projétil de explosivo (granada de lança-granadas ou foguete de RPG): voa como um raio 3D com erro
# angular e explode no primeiro obstáculo (parede, muro, carro...) ou corpo. A explosão gasta a
# resistência das paredes (abre buraco) e fere quem está perto, com ou sem parede no meio.
func lanca_explosivo(s, ponto: Vector2, rpg: bool) -> void:
	var o: Vector2 = s.pos
	var oz := z_olho(s)
	var d2 := o.distance_to(ponto)
	if d2 < 1.0: return
	var dir2: Vector2 = (ponto - o) / d2
	s.dir = dir2
	var sg: float = K.RPG_DISP if rpg else K.GRANADA_DISP
	sg *= (1.0 + K.DISP_SUP * s.sup)
	if s.movendo: sg *= K.DISP_ANDANDO
	var dd := dir2.rotated(rng.randfn(0.0, sg))
	var slope := ((1.0 - oz) / d2) + rng.randfn(0.0, sg * 0.7)
	var comp := minf(d2 + 25.0, 260.0)
	var tb = mapa.raio3(o, oz, o + dd * comp, oz + slope * comp)
	var alc = tb * comp
	# corpo no caminho?
	var vit_s = alc
	for e in soldados:
		if not e.vivo or e == s: continue
		var w: Vector2 = e.pos - o
		var s2 := w.dot(dd)
		if s2 < 1.0 or s2 > vit_s: continue
		if absf(w.x * dd.y - w.y * dd.x) > K.RAIO_CORPO: continue
		var zr := oz + slope * s2
		var base: float = e.andar * mapa.PE
		if zr >= base and zr <= base + altura_corpo(e, o): vit_s = s2
	alc = maxf(0.5, vit_s - 0.4)
	var pos = o + dd * alc
	var zpos := clampf(oz + slope * alc, 0.3, 40.0)
	if rpg:
		s.foguetes -= 1
	else:
		s.granadas -= 1
		stats.granadas += 1
	if medir and s.lado == atacante:
		stats.expl["rpg" if rpg else "granada"] += 1
		var dmin := 1e9
		for e in soldados:
			if e.vivo and e.lado != s.lado: dmin = minf(dmin, e.pos.distance_to(pos))
		if dmin < 4.0: stats.expl.perto += 1
		if lider_atac.plano.get("salva_ate", -1.0) > t:
			stats.salva.disp += 1
			if dmin < 4.0: stats.salva.perto += 1
	if not rpg and K.FISICA_R7:
		# granada: cai e explode depois do pavio (dá tempo de os soldados perto reagirem)
		granadas_pend.append({"t": t + K.GRANADA_PAVIO, "pos": pos, "z": zpos, "s": s, "de": o, "oz": oz})
		_revela(s)
		return
	ev({"t": "explosivo", "de": o, "para": pos, "z": zpos, "rpg": rpg, "lado": s.lado, "oz": oz})
	causa = "rpg" if rpg else "granada"
	explosao(pos, zpos, s, rpg)
	causa = "bala"
	_revela(s)

func explosao(pos: Vector2, z: float, s, rpg: bool) -> void:
	var raio: float = K.RPG_RAIO if rpg else K.GRANADA_RAIO
	var dano_max: float = K.RPG_DANO if rpg else K.GRANADA_DANO
	var res: float = K.RES_RPG if rpg else K.RES_GRANADA
	var raio_b: float = K.RAIO_BURACO_RPG if rpg else K.RAIO_BURACO_GRANADA
	# 1) paredes e coberturas gastam resistência (podem virar buraco ANTES de calcular quem fica protegido)
	var c0 = mapa.cel(pos)
	var rc := int(ceil(raio_b / K.CELULA)) + 1
	for dy in range(-rc, rc + 1):
		for dx in range(-rc, rc + 1):
			var c := Vector2i(c0.x + dx, c0.y + dy)
			if not mapa.dentro(c): continue
			var i = c.y * mapa.n + c.x
			if mapa.mat_cel[i] == 0: continue
			var d = mapa.centro(c).distance_to(pos)
			if d <= raio_b:
				mapa.desgasta(i, res * (1.0 - 0.6 * d / raio_b), true)
	# 2) pessoas (inclusive amigos: fogo amigo)
	var predio_imp = mapa.edificio_em(pos)
	for e in soldados:
		if not e.vivo: continue
		var d = e.pos.distance_to(pos)
		var r_ef := raio
		if predio_imp >= 0 and mapa.edificio_em(e.pos) == predio_imp: r_ef *= K.RAIO_MESMO_PREDIO
		if d > r_ef * 2.0: continue
		var base: float = e.andar * mapa.PE
		_suprime(e, 0.8 if d < r_ef * 1.5 else 0.4, pos)
		if d > r_ef or absf(base + 1.0 - z) > mapa.PE + 1.0: continue
		var dano: float = dano_max * (1.0 - 0.7 * d / r_ef)
		if mapa.raio3(pos, z, e.pos, base + 1.0) < 1.0: dano *= K.PROTEGIDO_EXPLOSAO
		_aplica_dano(e, s, dano)

func porcentagem_cobertura(lado: int) -> float:
	var a: float = stats.sob_fogo[lado]
	return 100.0 * stats.sob_fogo_cob[lado] / a if a > 0.0 else 0.0
