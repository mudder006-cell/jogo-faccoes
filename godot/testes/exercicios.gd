extends SceneTree
# Cenários curtos, um por exercício do sargento. Cada cenário roda N vezes COM o exercício e N vezes SEM (controle),
# mesmas sementes. Tabela por exercício: disparos, duração média, baixas durante e % cumprido; mais a comparação
# com o controle (baixas e feridos do esquadrão ao fim do cenário).
# Uso: godot --headless --path godot/ --script res://testes/exercicios.gd -- n=30 saida=res://testes/relatorios/exercicios.json
const Mundo = preload("res://sim/mundo.gd")
const K = preload("res://sim/constantes.gd")
const EX = preload("res://ia/exercicios.gd")

const CENARIOS := ["contato de frente", "emboscada de perto", "emboscada de longe", "granada perto", "ferido", "entrar em prédio", "fuga por moral"]
var _n := 30

func _init() -> void:
	var saida := "res://testes/relatorios/exercicios.json"
	var so := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("n="): _n = int(a.substr(2))
		if a.begins_with("saida="): saida = a.substr(6)
		if a.begins_with("so="): so = a.substr(3)
	for a in OS.get_cmdline_user_args():
		if a == "dbg=granada": _dbg_granada(); return
		if a == "dbg=perto": _dbg_perto(); return
	var res := {}
	if so == "" or so == "gestos": res["gestos"] = _gestos()
	for nome in CENARIOS:
		if so == "gestos": break
		if so != "" and so != nome: continue
		var com := _roda(nome, true)
		var sem := _roda(nome, false)
		var st: Dictionary = com.stat
		var disp: int = st.disparos
		var conc: int = st.concluidos
		var r := {"cenarios": _n, "disparos": disp, "disparou_em_%_dos_cenarios": snappedf(100.0 * com.dispararam / _n, 0.1),
			"duracao_media_s": snappedf(st.dur / maxf(1.0, conc), 0.1), "baixas_durante_total": st.baixas, "baixas_durante_por_exercicio": snappedf(float(st.baixas) / maxf(1.0, conc), 0.01),
			"cumpridos_%": snappedf(100.0 * st.cumpridos / maxf(1.0, conc), 0.1),
			"com_exercicio": {"mortos_medio": snappedf(com.mortos, 0.01), "feridos_medio": snappedf(com.feridos, 0.01), "a_salvo_%": snappedf(com.salvo, 0.1)},
			"sem_exercicio": {"mortos_medio": snappedf(sem.mortos, 0.01), "feridos_medio": snappedf(sem.feridos, 0.01), "a_salvo_%": snappedf(sem.salvo, 0.1)}}
		res[nome] = r
		print("EXERCICIO %-20s disparou em %5.1f%% | disparos %3d | duração %5.1f s | baixas durante %3d | cumpridos %5.1f%% || COM: mortos %.2f feridos %.2f salvos %.0f%% | SEM: mortos %.2f feridos %.2f salvos %.0f%%" % [nome, r["disparou_em_%_dos_cenarios"], disp, r.duracao_media_s, st.baixas, r["cumpridos_%"], com.mortos, com.feridos, com.salvo, sem.mortos, sem.feridos, sem.salvo])
	var f := FileAccess.open(saida, FileAccess.WRITE)
	f.store_string(JSON.stringify(res, "  "))
	f.close()
	quit()

# ---------- utilidades de cenário ----------
func _livre(m, p: Vector2) -> Vector2:
	return m.mapa.centro(m.mapa.livre_perto(m.mapa.cel(p), 10))

# par de pontos (a, b) a `dist` m um do outro, ambos andáveis, com linha de visão limpa; `abertos`: poucas coberturas perto de a
func _acha(m, dist: float, abertos: bool, ini: int) -> Array:
	var cont := 0
	for y in range(20, 340, 8):
		for x in range(20, 340, 8):
			var a := Vector2(x, y)
			if not m.mapa.anda(m.mapa.cel(a)): continue
			var nc: int = m.mapa.covers_perto(a, 12.0).size()
			if abertos and nc > 1: continue
			if not abertos and nc < 3: continue
			for ang in [0.0, 90.0, 180.0, 270.0]:
				var b: Vector2 = a + Vector2.RIGHT.rotated(deg_to_rad(ang)) * dist
				if b.x < 15 or b.y < 15 or b.x > 345 or b.y > 345: continue
				if not m.mapa.anda(m.mapa.cel(b)): continue
				if m.mapa.raio3(a, 1.5, b, 1.5) < 1.0: continue
				cont += 1
				if cont > ini: return [a, b]
	return [Vector2(100, 100), Vector2(100 + dist, 100)]

func _espalha(m, e, c: Vector2, dir: Vector2, postura: int = 0) -> void:
	var perp := dir.rotated(PI / 2)
	var i := 0
	for s in e.soldados:
		var p: Vector2 = _livre(m, c + perp * ((i % 3) - 1) * 3.0 - dir * (i / 3) * 3.0)
		s.pos = p
		s.dir = dir
		s.postura = postura
		s.ordem = {"tipo": "manter"}
		s.cp = -1
		i += 1

func _esconde(m, e) -> void:
	for s in e.soldados:
		s.pos = Vector2(340.0 + s.slot, 5.0)
		s.vivo = true

func _monta(nome: String, k: int, com: bool):
	var m = Mundo.new(100 + k % 6, 1000 + k, null, null, {"esq_atacante": 1, "esq_defensor": 1, "exercicios": com})
	m.gravar_eventos = false
	if com: m.ex_permitidos = [nome]      # controle justo: só o exercício testado
	var A = m.esquadroes[0]      # quem sofre o exercício
	var D = m.esquadroes[1]      # o outro lado
	D.ordem = {"tipo": "manter"}
	D.papel = "reserva"
	m.lider_verm.prox = 1e9
	var cfg := {"max": 30.0, "A": A, "D": D}
	match nome:
		"contato de frente", "emboscada de longe", "ferido", "fuga por moral":
			var dist := 95.0 if nome != "fuga por moral" else 70.0
			var par: Array = _acha(m, dist, nome == "emboscada de longe", k)
			var dir: Vector2 = (par[1] - par[0]).normalized()
			_espalha(m, A, par[0], dir)
			_espalha(m, D, par[1], -dir, 1)
			var via := [m.mapa.centro(m.mapa.livre_perto(m.mapa.cel(par[0] + dir * 40.0))), par[0] + dir * 60.0]
			A.ordem = {"tipo": "mover", "id": 1, "via": via}
			if nome == "ferido":
				var f = A.soldados[3]
				f.vida = 30.0; f.ferido = true; f.postura = 2
				f.pos = _livre(m, par[0] + dir * 8.0)
				A.ordem = {"tipo": "segurar", "id": 1, "centro": par[0], "raio": 30.0}
				cfg.f = f
				cfg.max = 45.0
			if nome == "fuga por moral":
				A.soldados[4].vivo = false
				A.soldados[5].vivo = false
				for s in A.soldados:
					if s.vivo: s.sup = 0.9
				cfg.max = 40.0
		"emboscada de perto":
			var par2: Array = _acha(m, 22.0, false, k)
			var dir2: Vector2 = (par2[1] - par2[0]).normalized()
			_espalha(m, A, par2[0], dir2.rotated(PI / 2))   # marcha na direção perpendicular: o inimigo está pelo flanco
			A.ordem = {"tipo": "mover", "id": 1, "via": [m.mapa.centro(m.mapa.livre_perto(m.mapa.cel(par2[0] + dir2.rotated(PI / 2) * 20.0))), m.mapa.centro(m.mapa.livre_perto(m.mapa.cel(par2[0] + dir2.rotated(PI / 2) * 40.0)))]}
			_espalha(m, D, par2[1], -dir2, 1)
			for s in D.soldados:
				if s.slot in [0, 1, 4, 5]:    # a emboscada inimiga é de 2 homens (metralhadora e um fuzileiro)
					s.pos = Vector2(340.0 + s.slot, 5.0)
					s.vivo = false
				else: s.pos = _livre(m, s.pos)
		"granada perto":
			var par3: Array = _acha(m, 32.0, true, k)
			var dir3: Vector2 = (par3[1] - par3[0]).normalized()
			_espalha(m, A, par3[1], -dir3, 1)
			_espalha(m, D, par3[0], dir3, 1)
			for s in A.soldados: s.pos = _livre(m, par3[1] + (s.pos - par3[1]) * 0.5)
			A.ordem = {"tipo": "segurar", "id": 1, "centro": par3[1], "raio": 30.0}
			for s in D.soldados:
				if s.slot != 4:
					s.pos = Vector2(340.0 + s.slot, 5.0)
					s.vivo = false
			D.soldados[4].pos = _livre(m, par3[0])
			cfg.gren = D.soldados[4]
			cfg.max = 12.0
		"entrar em prédio":
			var ed = null
			var idx := 0
			for b in m.mapa.edificios:
				if b.andares == 1 and b.rect.size.x >= 5 and b.rect.size.y >= 5:
					if idx >= k % 4: ed = b; break
					idx += 1
			if ed == null: ed = m.mapa.edificios[0]
			var r: Rect2i = ed.rect
			var cc: Vector2 = m.mapa.centro(Vector2i(r.position.x + r.size.x / 2, r.position.y + r.size.y / 2))
			var porta: Vector2i = ed.portas[0]
			var pp: Vector2 = m.mapa.centro(porta)
			var fora: Vector2 = pp + (pp - cc).normalized() * 28.0
			_espalha(m, A, fora, (cc - fora).normalized())
			A.ordem = {"tipo": "assaltar", "id": 1, "alvo": cc}
			# dois defensores dentro do prédio
			var i := 0
			for s in D.soldados:
				if i < 2:
					s.pos = m.mapa.centro(m.mapa.livre_perto(Vector2i(r.position.x + 1 + i * 2, r.position.y + 2)))
					s.postura = 1
				else:
					s.pos = Vector2(340.0 + i, 5.0)
					s.vivo = false
				i += 1
			cfg.ed = m.mapa.edificio_em(cc)
			cfg.max = 50.0
	if nome != "entrar em prédio" and nome != "emboscada de perto" and nome != "granada perto":
		pass
	return [m, cfg]

func _roda(nome: String, com: bool) -> Dictionary:
	var tot := {"mortos": 0.0, "feridos": 0.0, "salvo": 0.0, "dispararam": 0}
	var stat := {"disparos": 0, "dur": 0.0, "baixas": 0, "concluidos": 0, "cumpridos": 0}
	var n_salvo := 0
	for k in _n:
		var par = _monta(nome, k, com)
		var m = par[0]
		var cfg: Dictionary = par[1]
		var A = cfg.A
		var lanc := false
		while m.t < cfg.max and m.fim == "":
			if nome == "granada perto" and not lanc and m.t >= 0.5:
				lanc = true
				var g = cfg.gren
				var alvo_g: Vector2 = A.centro() + Vector2(4.0, 1.0)
				if com:
					m.granadas_pend.append({"t": m.t + K.GRANADA_PAVIO, "pos": alvo_g, "z": 0.3, "s": g, "de": g.pos, "oz": 1.5})
				else:
					m.causa = "granada"
					m.explosao(alvo_g, 0.3, g, false)
					m.causa = "bala"
			if nome == "ferido" or nome == "fuga por moral" or nome == "contato de frente" or nome == "emboscada de longe":
				cfg.D.soldados[2].municao = 150     # metralhadora do outro lado segue atirando
			m.passo()
			if nome == "fuga por moral":
				for s in A.soldados: if s.vivo: s.sup = maxf(s.sup, 0.85) if m.t < 12.0 else s.sup
			if m.fim != "": break
		var mortos := 0
		var feridos := 0
		for s in A.soldados:
			if not s.vivo: mortos += 1
			elif s.ferido: feridos += 1
		if nome == "fuga por moral": mortos -= 2        # os 2 que o cenário já tirou
		if nome == "ferido": feridos -= 1
		tot.mortos += mortos
		tot.feridos += feridos
		# "a salvo" (só faz sentido em alguns cenários)
		var salvo := false
		match nome:
			"ferido":
				var f = cfg.f
				var amea: Vector2 = cfg.D.centro()
				salvo = f.vivo and f.cp >= 0 and m.protegido(f, amea)
			"fuga por moral":
				var longe := 0
				for s in A.soldados:
					if s.vivo and s.pos.distance_to(cfg.D.centro()) > 80.0: longe += 1
				salvo = longe >= 3
			"entrar em prédio":
				var dentro := 0
				for s in A.soldados:
					if s.vivo and not s.ferido and m.mapa.edificio_em(s.pos) == cfg.ed: dentro += 1
				var inim := 0
				for s in cfg.D.soldados:
					if s.vivo and m.mapa.edificio_em(s.pos) == cfg.ed: inim += 1
				salvo = dentro >= 3 and inim == 0
			"contato de frente", "emboscada de longe":
				var cob := 0
				for s in A.soldados:
					if s.vivo and (s.cp >= 0 or not m.ve(s, cfg.D.soldados[2])): cob += 1
				salvo = cob >= 3
			"emboscada de perto":
				var vivos_d := 0
				for s in cfg.D.soldados:
					if s.vivo and s.pos.distance_to(A.centro()) < 40.0: vivos_d += 1
				salvo = vivos_d == 0
			"granada perto":
				salvo = mortos == 0
		if salvo: n_salvo += 1
		if com and m.stats.ex.has(nome):
			var sx: Dictionary = m.stats.ex[nome]
			if sx.disparos > 0: tot.dispararam += 1
			for kk in ["disparos", "dur", "baixas", "concluidos", "cumpridos"]: stat[kk] += sx[kk]
	tot.mortos /= _n
	tot.feridos /= _n
	tot.salvo = 100.0 * n_salvo / _n
	tot.stat = stat
	return tot

func _dbg_granada() -> void:
	var par = _monta("granada perto", 0, true)
	var m = par[0]; var cfg = par[1]; var A = cfg.A
	m.passo()
	var g = cfg.gren; g.granadas = 1
	m.granadas_pend.append({"t": m.t + K.GRANADA_PAVIO, "pos": A.centro() + Vector2(4.0, 1.0), "z": 0.3, "s": g, "de": g.pos, "oz": 1.5})
	var gp: Vector2 = m.granadas_pend[0].pos
	for i in 10:
		m.passo()
		var s := "t=%.2f pend=%d " % [m.t, m.granadas_pend.size()]
		for so in A.soldados: s += " (%d,%d %s v%.0f)" % [so.pos.x - gp.x, so.pos.y - gp.y, so.ordem.get("tipo", ""), so.vida]
		print(s)
	quit()

func _dbg_perto() -> void:
	var par = _monta("emboscada de perto", 0, true)
	var m = par[0]; var A = par[1].A; var D = par[1].D
	for i in 60:
		m.passo()
		if i % 4 == 0:
			var vis = 0
			for s in A.soldados:
				for d in D.soldados:
					if s.vistos.has(d.id): vis += 1
			print("t=%.1f A=(%d,%d) D=(%d,%d) dist=%.0f conhecidos=%d vistos=%d ex=%s txt=%s" % [m.t, A.centro().x, A.centro().y, D.centro().x, D.centro().y, A.centro().distance_to(D.centro()), A.conhecidos.size(), vis, A.ex, A.texto])
	quit()

# gestos: atirador atrás de muro baixo ("levanta") ou na quina de uma parede ("quina") contra o mesmo atirador de pé, sem cobertura
func _gestos() -> Dictionary:
	var out := {}
	for tipo in ["baixa", "parede"]:
		var tiros := 0
		var acertos_cob := 0
		var acertos_pe := 0
		var achou := 0
		for k in 40:
			if achou >= 15: break
			var m = Mundo.new(100 + k % 6, 1000 + k, null, null, {"esq_atacante": 1, "esq_defensor": 1})
			m.gravar_eventos = false
			var cand: Array = []
			for i in m.mapa.covers.size():
				var cp: Dictionary = m.mapa.covers[i]
				if cp.tipo != tipo or cp.get("andar", 0) != 0: continue
				var b: Vector2 = cp.pos + cp.dir * 40.0
				if tipo == "parede": b = cp.pos + cp.dir.rotated(deg_to_rad(55.0 * (1 if (i % 2) == 0 else -1))) * 40.0
				if b.x < 15 or b.y < 15 or b.x > 345 or b.y > 345 or not m.mapa.anda(m.mapa.cel(b)): continue
				if m.mapa.raio3(b, 1.5, cp.pos, 1.2) < 1.0: continue
				cand.append(i)
			if cand.is_empty(): continue
			var ci: int = cand[(k * 7) % cand.size()]
			achou += 1
			var cp2: Dictionary = m.mapa.covers[ci]
			var X = m.esquadroes[0].soldados[1]
			var Y = m.esquadroes[1].soldados[1]
			for modo in 2:
				for so2 in m.soldados:
					if so2 != X and so2 != Y: so2.vivo = false
				X.pos = cp2.pos; X.cp = ci; X.postura = 1; X.vivo = true
				Y.pos = cp2.pos + cp2.dir * 40.0 if tipo == "baixa" else cp2.pos + cp2.dir.rotated(deg_to_rad(55.0 * (1 if (ci % 2) == 0 else -1))) * 40.0; Y.vivo = true; Y.postura = 1
				m.mapa.covers[ci]["valido"] = (modo == 0)
				if modo == 1: X.postura = 0; X.cp = -1
				m.stats.acertos = [0, 0]
				for n in 150:
					X.exposto_ate = m.t + 1.0
					X.gesto = m.gesto_contra(X, Y.pos) if modo == 0 else ""
					X.vida = 100.0; X.ferido = false; X.vivo = true
					Y.municao = 30; Y.cd = 0.0
					m.dispara(Y, X, X.pos)
					m.t += 0.05
				if modo == 0: acertos_cob += m.stats.acertos[1]
				else: acertos_pe += m.stats.acertos[1]
				tiros += 150 if modo == 0 else 0
			m.mapa.covers[ci]["valido"] = true
		out[tipo] = {"posicoes": achou, "gesto": "levanta acima do muro baixo" if tipo == "baixa" else "inclina na quina", "acertos_com_gesto": acertos_cob, "acertos_de_pe_sem_cobertura": acertos_pe, "tiros_por_modo": tiros}
		print("GESTO %s (%s): %d posições, %d tiros por modo: acertos com gesto %d, de pé sem cobertura %d" % [tipo, out[tipo].gesto, achou, tiros, acertos_cob, acertos_pe])
	return out
