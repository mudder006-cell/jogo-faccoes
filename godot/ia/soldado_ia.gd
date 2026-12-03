extends RefCounted
# Nível do soldado: percebe, busca cobertura, atira, recarrega, anda. (Números em sim/constantes.gd)
const K = preload("res://sim/constantes.gd")

static func passo(m, s) -> void:
	var dt: float = K.DT
	var e = m.esquadroes[s.esq]
	s.sup = maxf(0.0, s.sup - K.SUP_DECAI * dt)
	s.cd -= dt
	s.cd_granada -= dt
	s.cd_rpg -= dt
	if s.recarga > 0.0:
		s.recarga -= dt
		if s.recarga <= 0.0 and s.pentes > 0:
			s.pentes -= 1
			s.municao = K.ARMAS[s.arma].pente
	if s.sup < 0.1 and m.t - s.tiro_de_t > 5.0:
		s.moral = minf(1.0, s.moral + K.MORAL_RECUPERA * dt)
	s.scan -= dt
	if s.scan <= 0.0:
		s.scan = 0.5 + 0.3 * (1.0 - s.reacao)
		if s.sup <= K.SUP_AGACHADO_NAO_ATIRA or s.movendo:
			# quem está abrigado precisa espiar por cima da cobertura: expõe a cabeça por um instante
			if not s.movendo and m.cobertura_contra(s, s.tiro_de if m.t - s.tiro_de_t < 6.0 else s.pos + s.dir * 10.0) >= 0.0:
				s.peek_ate = m.t + K.PEEK_TEMPO
			perceber(m, s)
	var protegido := _protegido(m, s)
	if s.sup > 0.25:
		m.stats.sob_fogo[s.lado] += dt
		s.t_sob_fogo += dt
		var cat := "protegido"
		if not protegido:
			var cc: Vector2i = m.mapa.cel(s.pos)
			var tem_cel: bool = m.mapa.cover_em.has(cc.y * m.mapa.n + cc.x)
			if s.ferido:
				cat = "ferido_andando_para_abrigo" if s.movendo else "ferido_sem_abrigo_a_12m"
				var am = _ameaca(m, s)
				if am != null and not s.movendo:
					for ci in m.mapa.covers_perto(s.pos, 12.0):
						var cpx: Dictionary = m.mapa.covers[ci]
						if cpx.tipo != "parede" and m.mapa.protege(cpx, (am - cpx.pos).normalized()):
							cat = "ferido_com_abrigo_a_12m_mas_exposto"
							break
			elif s.movendo: cat = "movendo"
			elif tem_cel and m.t < s.exposto_ate: cat = "exposto_ao_atirar"
			elif tem_cel: cat = "celula_nao_protege_da_direcao"
			else: cat = "sem_celula_de_cobertura"
		m.stats.cat[s.lado][cat] = m.stats.cat[s.lado].get(cat, 0.0) + dt
		if protegido:
			m.stats.sob_fogo_cob[s.lado] += dt
			s.t_sob_fogo_cob += dt
	# postura
	if s.ferido:
		s.postura = 2
	elif s.movendo:
		s.postura = 0
	elif s.sup > K.SUP_DEITA and not protegido:
		s.postura = 2
	elif protegido or s.sup > K.SUP_AGACHA or m.t - e.contato_t < 10.0:
		s.postura = 1
	else:
		s.postura = 0
	# iniciativa: sob fogo ou abalado, procura abrigo
	var abalado: bool = s.moral < K.MORAL_ABALADO
	var assalto: bool = s.ordem.get("assalto", false)
	var indo_abrigo: bool = s.ordem.get("tipo", "") == "ir" and s.ordem.get("auto", false)
	if s.ferido and not protegido and not indo_abrigo and m.t - s.abrigo_t > 3.0 and s.sup > 0.0:
		s.abrigo_t = m.t
		_procura_abrigo(m, s)
	var corajoso: bool = s.coragem > 0.75 or (assalto and s.sup < 0.8 and s.coragem > 0.45)
	if (s.sup > 0.3 or abalado) and not protegido and not corajoso and not indo_abrigo and m.t - s.abrigo_t > 3.0:
		s.abrigo_t = m.t
		_procura_abrigo(m, s)
	# anda
	if s.ordem.get("tipo", "") == "ir":
		_anda(m, s, dt)
	else:
		s.movendo = false
		s.correndo = false
	# atira
	if (not s.movendo or s.ordem.get("atira_andando", false)) and s.recarga <= 0.0 and s.cd <= 0.0:
		_atira(m, s, e, abalado)

static func _ameaca(m, s):
	if m.t - s.tiro_de_t < 6.0:
		return s.tiro_de
	var melhor = null
	var md := 1e9
	for id in s.vistos:
		var v = s.vistos[id]
		if m.t - v.t < 3.0:
			var d: float = v.pos.distance_squared_to(s.pos)
			if d < md: md = d; melhor = v.pos
	return melhor

static func _protegido(m, s) -> bool:
	var a = _ameaca(m, s)
	if a == null: return false
	return m.protegido(s, a)

static func perceber(m, s) -> void:
	for id in s.vistos.keys():
		if m.t - s.vistos[id].t > 3.0: s.vistos.erase(id)
	var visao2: float = K.VISAO * K.VISAO
	for a in m.soldados:
		if not a.vivo or a.lado == s.lado: continue
		var d2: float = a.pos.distance_squared_to(s.pos)
		if d2 > visao2: continue
		var d := sqrt(d2)
		var fresco: bool = s.vistos.has(a.id) and m.t - s.vistos[a.id].t < 2.0
		var para = (a.pos - s.pos) / maxf(d, 0.01)
		if not fresco and s.dir.dot(para) < K.CONE_VISAO and d > 12.0: continue
		if not m.ve(s, a): continue
		var p := 1.0
		if not fresco:
			p = (0.5 + 0.5 * s.reacao) * (1.0 - 0.5 * d / K.VISAO)
			if a.postura == 2: p *= 0.5
			elif a.postura == 1: p *= 0.75
			if m.mult_protecao(a, s.pos) < 1.0: p *= 0.7
			if a.movendo: p *= 1.3
			if m.t - a.t_atirou < 1.5: p *= 1.6
			if s.sup > 0.6: p *= 0.5
		if m.rng.randf() < p:
			s.vistos[a.id] = {"pos": a.pos, "t": m.t}
			m.registra_contato(s, a, a.pos)

# ---------- cobertura ----------
static func _procura_abrigo(m, s) -> void:
	var ameaca = _ameaca(m, s)
	if ameaca == null: return
	var melhor := -1
	var ms := 1e9
	for i in m.mapa.covers_perto(s.pos, 12.0):
		var cp: Dictionary = m.mapa.covers[i]
		var d: Vector2 = ameaca - cp.pos
		if d.length() < 1.0: continue
		if not m.mapa.protege(cp, d.normalized()): continue
		var sc: float = cp.pos.distance_to(s.pos)
		if cp.tipo == "parede": sc += 3.0
		if m.mapa.res_frac_cover(i) < 0.3: sc += 6.0
		sc += m.rng.randf() * 1.5
		if sc < ms: ms = sc; melhor = i
	if melhor >= 0:
		var cp: Dictionary = m.mapa.covers[melhor]
		ir_para(m, s, cp.pos, true, melhor)
		s.ordem["auto"] = true

# ---------- movimento ----------
static func ir_para(m, s, destino: Vector2, correr: bool, cp: int = -1, atira_andando: bool = false, assalto: bool = false) -> void:
	s.andar = 0          # sai do posto alto (a escada é abstrata)
	s.sobe_t = -1.0
	var cam: Array = m.mapa.caminho(s.pos, destino)
	if cam.size() > 0: cam.remove_at(0)
	s.caminho = cam
	s.ordem = {"tipo": "ir", "pos": destino, "correr": correr, "cp": cp, "atira_andando": atira_andando, "assalto": assalto}
	if cam.is_empty():
		s.ordem = {"tipo": "manter", "pos": destino, "cp": cp}
		s.cp = cp

static func para(m, s) -> void:
	s.caminho = []
	s.ordem = {"tipo": "manter"}
	s.movendo = false

static func _anda(m, s, dt: float) -> void:
	var vel: float = K.VEL_MARCHA
	if s.ordem.get("correr", false): vel = K.VEL_CORRER
	if s.ferido: vel = K.VEL_FERIDO
	elif s.sup > 0.5: vel *= 0.6
	s.correndo = s.ordem.get("correr", false) and not s.ferido
	s.movendo = true
	var resto := vel * dt
	while resto > 0.0 and not s.caminho.is_empty():
		var alvo: Vector2 = s.caminho[0]
		var d = s.pos.distance_to(alvo)
		if d <= resto:
			s.pos = alvo
			s.caminho.remove_at(0)
			resto -= d
		else:
			var dir = (alvo - s.pos) / d
			s.pos += dir * resto
			s.dir = dir
			resto = 0.0
	if s.caminho.is_empty():
		var cp: int = s.ordem.get("cp", -1)
		var dest: Vector2 = s.ordem.get("pos", s.pos)
		var alvo_andar: int = m.mapa.covers[cp].get("andar", 0) if cp >= 0 else 0
		if alvo_andar > 0:
			# sobe a escada até a janela do posto
			if s.sobe_t < 0.0: s.sobe_t = K.TEMPO_ANDAR * alvo_andar
			s.sobe_t -= dt
			s.movendo = false
			if s.sobe_t > 0.0: return
			s.andar = alvo_andar
			s.sobe_t = -1.0
		s.ordem = {"tipo": "manter", "pos": dest, "cp": cp}
		s.cp = cp
		s.movendo = false
		s.correndo = false

# ---------- tiro ----------
static func _atira(m, s, e, abalado: bool) -> void:
	# sob supressão o abrigado não se levanta para atirar (só de muito perto), ou atira pouco
	if s.sup > K.SUP_AGACHADO_NAO_ATIRA and not _perto_inimigo(m, s, 25.0): return
	if s.sup > K.SUP_ATIRA_POUCO and m.rng.randf() < 0.5: return
	if abalado and m.rng.randf() < 0.6: return
	var arma: Dictionary = K.ARMAS[s.arma]
	if s.municao <= 0:
		if s.pentes > 0: s.recarga = arma.recarga
		return
	var alvo = _escolhe_alvo(m, s)
	# AT: foguete de RPG contra quem está em prédio/janela ou em grupo (o sargento aponta o alvo)
	if s.foguetes > 0 and s.cd_rpg <= 0.0 and not s.movendo:
		var pr = _alvo_rpg(m, s, e)
		if pr != null and _sem_amigo_perto(m, s, pr, K.RPG_RAIO + K.FOGO_AMIGO_MARGEM):
			m.lanca_explosivo(s, pr, true)
			s.cd_rpg = K.RPG_CD
			s.cd = 1.5
			s.t_atirou = m.t
			return
	# fumaça pedida pelo líder (cobrir o assalto)
	if s.fumacas > 0 and e.pedido_fumaca != null and s.cd_granada <= 0.0 and not s.movendo:
		var pf: Vector2 = e.pedido_fumaca
		var df: float = pf.distance_to(s.pos)
		if df >= K.FUMACA_ALC_MIN and df <= K.FUMACA_ALC_MAX:
			m.lanca_fumaca(s, pf)
			e.pedido_fumaca = null
			s.cd_granada = 4.0
			s.cd = 1.0
			s.t_atirou = m.t
			return
	# granadeiro: contra quem está em prédio ou em grupo
	if s.granadas > 0 and s.cd_granada <= 0.0 and not s.movendo:
		var pg = _alvo_granada(m, s, e)
		if pg != null and _sem_amigo_perto(m, s, pg, K.GRANADA_RAIO + K.FOGO_AMIGO_MARGEM):
			m.lanca_explosivo(s, pg, false)
			s.cd_granada = K.GRANADA_CD
			s.cd = 1.2
			s.t_atirou = m.t
			return
	if alvo != null and _amigo_na_linha(m, s, alvo):
		alvo = null
	if alvo != null:
		m.dispara(s, alvo, alvo.pos)
		s.t_atirou = m.t
		s.cd += arma.cd
		if s.municao <= 0 and s.pentes > 0: s.recarga = arma.recarga
		return
	# supressão contra onde se sabe que o inimigo está
	if e.supressar != null and not s.movendo:
		var pt: Vector2 = e.supressar
		if not e.pontos_sup.is_empty(): pt = e.pontos_sup[s.slot % e.pontos_sup.size()]
		var d := pt.distance_to(s.pos)
		if d < 90.0 and d > 8.0 and s.municao > arma.pente * 0.2:
			var topa: bool = s.papel == "metralhador" or m.rng.randf() < 0.55
			if topa:
				m.dispara(s, null, pt)
				s.t_atirou = m.t
				s.cd += arma.cd * 1.3
				return
	s.cd = 0.0

static func _escolhe_alvo(m, s):
	var melhor = null
	var md := 1e9
	for id in s.vistos:
		var v = s.vistos[id]
		if m.t - v.t > 1.5: continue
		var a = m.soldados[id]
		if not a.vivo: continue
		var d: float = a.pos.distance_to(s.pos)
		if d > K.VISAO * 1.2: continue
		# prefere quem atira em nós
		var sc := d - (15.0 if a.id == s.ultimo_agressor else 0.0)
		if sc < md:
			md = sc; melhor = a
	if melhor != null and not m.ve(s, melhor):
		return null
	return melhor

static func _alvo_granada(m, s, e):
	var melhor = null
	var ms := 0.0
	for id in e.conhecidos:
		var c = e.conhecidos[id]
		if m.t - c.t > 8.0: continue
		var d: float = c.pos.distance_to(s.pos)
		if d < 15.0 or d > K.GRANADA_ALC_MAX: continue
		var em_predio: bool = m.mapa.edificio_em(c.pos) >= 0
		var vizinhos := 0
		for id2 in e.conhecidos:
			if id2 != id and e.conhecidos[id2].pos.distance_to(c.pos) < 6.0 and m.t - e.conhecidos[id2].t < 8.0: vizinhos += 1
		var cc: Vector2i = m.mapa.cel(c.pos)
		var em_cob: bool = m.mapa.cover_em.has(cc.y * m.mapa.n + cc.x)
		var sc := (2.0 if em_predio else 0.0) + (1.5 if em_cob else 0.0) + vizinhos
		if sc < 1.0: continue
		if m.mapa.raio3(s.pos, m.z_olho(s), c.pos, 1.0) < 1.0 and not em_predio: continue
		if sc > ms: ms = sc; melhor = c.pos
	return melhor

static func _sem_amigo_perto(m, s, p: Vector2, raio: float) -> bool:
	for f in m.soldados:
		if f.vivo and f.lado == s.lado and f != s and f.pos.distance_to(p) < raio: return false
	return true

static func _alvo_rpg(m, s, e):
	# o sargento aponta quem está em janela/prédio (e.alvo_rpg); senão, grupo de 2+ conhecidos
	var a = e.alvo_rpg
	if a != null:
		var d: float = a.distance_to(s.pos)
		if d >= K.RPG_ALC_MIN and d <= K.RPG_ALC_MAX: return a
	return null

static func _perto_inimigo(m, s, raio: float) -> bool:
	for a in m.soldados:
		if a.vivo and a.lado != s.lado and a.pos.distance_squared_to(s.pos) < raio * raio: return true
	return false

# fogo amigo: há companheiro na linha de tiro até o alvo?
static func _amigo_na_linha(m, s, alvo) -> bool:
	var d: Vector2 = alvo.pos - s.pos
	var dist := d.length()
	if dist < 3.0: return false
	var dir := d / dist
	for f in m.soldados:
		if not f.vivo or f.lado != s.lado or f == s: continue
		var w: Vector2 = f.pos - s.pos
		var along := w.dot(dir)
		if along < 1.0 or along > dist - 1.0: continue
		if absf(w.x * dir.y - w.y * dir.x) < 1.0: return true
	return false
