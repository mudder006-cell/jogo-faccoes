extends SceneTree
# Medidas do mapa do país (headless). Uso: godot --headless --path godot --script res://testes/mapa_pais.gd [-- rapido=1]
# Grava testes/relatorios/mapa/medidas.json
const GP = preload("res://sim/gerador_pais.gd")
const Pedaco = preload("res://sim/pedaco.gd")
const Gestor = preload("res://sim/gestor_pedacos.gd")
const Mapa = preload("res://sim/mapa.gd")
const Mundo = preload("res://sim/mundo.gd")

var rel := {}

func ms(t0: int) -> float:
	return (Time.get_ticks_usec() - t0) / 1000.0

func mb() -> float:
	return OS.get_static_memory_usage() / 1048576.0

func media(a: Array) -> float:
	var s := 0.0
	for v in a: s += v
	return s / maxf(1.0, a.size())

func maximo(a: Array) -> float:
	var m := 0.0
	for v in a: m = maxf(m, v)
	return m

func componente_maior(pd) -> float:
	# fração das células andáveis que estão na maior componente conexa (4 vizinhos)
	var n: int = pd.n
	var comp := PackedInt32Array()
	comp.resize(n * n)
	var total := 0
	var maior := 0
	var id := 0
	for i0 in n * n:
		if comp[i0] != 0: continue
		if not pd.anda(Vector2i(i0 % n, i0 / n)): continue
		id += 1
		var pilha := [i0]
		comp[i0] = id
		var tam := 0
		while not pilha.is_empty():
			var i: int = pilha.pop_back()
			tam += 1
			var x := i % n
			var y := i / n
			for v in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
				var xx: int = x + v[0]
				var yy: int = y + v[1]
				if xx < 0 or yy < 0 or xx >= n or yy >= n: continue
				var j := yy * n + xx
				if comp[j] == 0 and pd.anda(Vector2i(xx, yy)):
					comp[j] = id
					pilha.append(j)
		total += tam
		maior = maxi(maior, tam)
	return float(maior) / maxf(1.0, total)

func minf_arr(a: Array) -> float:
	var m := 1e18
	for v in a: m = minf(m, v)
	return m

func tempo_raio3(m, n_raios: int, seed_: int) -> float:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	var pares: Array = []
	var tent := 0
	while pares.size() < n_raios and tent < 100000:
		tent += 1
		var a := Vector2i(r.randi_range(10, m.n - 10), r.randi_range(10, m.n - 10))
		if not m.anda(a): continue
		var ang := r.randf() * TAU
		var d := r.randf_range(20.0, 150.0)
		var b: Vector2 = m.centro(a) + Vector2(cos(ang), sin(ang)) * d
		if b.x < 4 or b.y < 4 or b.x > m.n * 2.0 - 4 or b.y > m.n * 2.0 - 4: continue
		pares.append([m.centro(a), b])
	var t0 := Time.get_ticks_usec()
	var acc := 0.0
	for p in pares: acc += m.raio3(p[0], 1.5, p[1], 1.5)
	var us := (Time.get_ticks_usec() - t0) / float(pares.size())
	return us

func tempo_passo(mundo, passos: int) -> float:
	mundo.gravar_eventos = false
	mundo.medir = false
	mundo.ordem_do_jogador(35)
	var t0 := Time.get_ticks_usec()
	for i in passos:
		mundo.passo()
		mundo.eventos.clear()
	return (Time.get_ticks_usec() - t0) / 1000.0 / passos

func soma_estat(acc: Dictionary, pd) -> void:
	for d in pd.estat_org:
		var st: Dictionary = pd.estat_org[d]
		if not acc.has(d): acc[d] = {"total": 0, "predio": 0, "coberto": 0, "patio": 0, "rua": 0, "rua_ext": 0, "praca": 0, "vazio": 0, "plots": 0, "plots_porta": 0, "recinto": 0}
		for k in acc[d]: acc[d][k] += st.get(k, 0)

func pct_distrito(a: Dictionary) -> Dictionary:
	var t: float = maxf(1.0, a.total)
	return {"celulas": a.total, "construido_pegada_pct": 100.0 * a.predio / t, "coberto_pct": 100.0 * a.coberto / t, "patios_pct": 100.0 * a.patio / t,
		"becos_e_ruas_pct": 100.0 * (a.rua + a.rua_ext) / t, "pracas_pct": 100.0 * a.praca / t, "vazios_pct": 100.0 * a.vazio / t,
		"lotes": a.plots, "lotes_com_porta_pct": 100.0 * a.plots_porta / maxf(1.0, a.plots)}

func assina_pedaco(pd) -> int:
	return hash([hash(pd.tipo), hash(pd.predio), hash(pd.andares_cel), hash(pd.solo), hash(pd.altura_cel), hash(pd.elev), hash(pd.cov_dados), pd.edificios.size()])

func becos_sem_saida(pd) -> int:
	var n: int = pd.n
	var cont := 0
	for y in range(1, n - 1):
		for x in range(1, n - 1):
			var i: int = y * n + x
			if pd.tipo[i] != 1 or pd.macros[(y / 25) * 10 + x / 25] not in [1, 7, 8, 5]: continue
			var viz := 0
			for o in [1, -1, n, -n]:
				if pd.tipo[i + o] == 1 or pd.tipo[i + o] == 4: viz += 1
			if viz <= 1: cont += 1
	return cont

func _init() -> void:
	var rapido := false
	for a in OS.get_cmdline_user_args():
		if a == "rapido=1": rapido = true
	var SEM := 7

	# ---------- 1. resumo ----------
	var m0 := mb()
	var t0 := Time.get_ticks_usec()
	var pais = GP.new(SEM, 48)
	var t_res := ms(t0)
	var mem_res := mb() - m0
	rel["resumo_24km_ms"] = t_res
	rel["resumo_24km_mem_mb"] = mem_res
	var m1 := mb()
	var pais50 = GP.new(SEM, 100)
	rel["resumo_50km_ms"] = pais50.t_resumo_ms
	rel["resumo_50km_mem_mb"] = mb() - m1
	print("RESUMO 24 km: %.0f ms, ~%.1f MB | 50 km: %.0f ms, ~%.1f MB" % [t_res, mem_res, rel.resumo_50km_ms, rel.resumo_50km_mem_mb])
	var c = pais.cidades[0]
	var cb = pais.cidades[1]
	var cc = pais.cidades[2]
	var v = pais.vilas[0]

	# ---------- 2. o país: o que existe ----------
	var pais_info := {"cidades_grandes": 0, "cidades_pequenas": 0, "vilas": pais.vilas.size()}
	for ci in pais.cidades:
		if ci.grande: pais_info.cidades_grandes += 1
		else: pais_info.cidades_pequenas += 1
	var dmin := 1e18
	var dmax_viz := 0.0
	for i in pais.vilas.size():
		var vm := 1e18
		for j in pais.vilas.size():
			if i == j: continue
			var dd: float = Vector2(pais.vilas[i].x - pais.vilas[j].x, pais.vilas[i].y - pais.vilas[j].y).length()
			vm = minf(vm, dd)
		dmin = minf(dmin, vm)
		dmax_viz = maxf(dmax_viz, vm)
	pais_info["vila_a_vila_min_m"] = dmin
	pais_info["vizinha_mais_longe_m"] = dmax_viz
	var dcc := 1e18
	for i in pais.cidades.size():
		for j in range(i + 1, pais.cidades.size()):
			var a1 = pais.cidades[i]
			var b1 = pais.cidades[j]
			dcc = minf(dcc, Vector2(a1.x - b1.x, a1.y - b1.y).length())
	pais_info["cidade_a_cidade_min_m"] = dcc
	# pontes: cruzamentos de estrada com o rio (fora do vau e da barragem contam também)
	var pontes := 0
	var comp_estradas := 0.0
	for e in pais.estradas:
		var pts: PackedFloat64Array = e.pts
		var i := 0
		while i + 3 < pts.size():
			comp_estradas += Vector2(pts[i + 2] - pts[i], pts[i + 3] - pts[i + 1]).length()
			var s0: float = pts[i] - pais.rio_x(pts[i + 1])
			var s1: float = pts[i + 2] - pais.rio_x(pts[i + 3])
			if (s0 < 0.0) != (s1 < 0.0) and e.classe in ["rodovia", "estrada", "barragem"]: pontes += 1
			i += 2
	pais_info["pontes_sobre_o_rio"] = pontes
	pais_info["estradas_km"] = comp_estradas / 1000.0
	pais_info["barragem_crista_m"] = 1520.0
	pais_info["pista_aeroporto_m"] = pais.aero.x1 - pais.aero.x0
	var cont_b := {}
	var urb := 0
	for i in pais.bairro.size():
		var nb: String = GP.NOMES_BAIRRO[pais.bairro[i]]
		cont_b[nb] = cont_b.get(nb, 0) + 1
	pais_info["pedacos_por_bairro_dominante"] = cont_b
	rel["pais"] = pais_info
	print("PAÍS: %s" % str(pais_info))
	# regiões (amostra a cada 250 m), rio até o mar, pontos estratégicos, início de facção e sede do governo
	var regc := [0, 0, 0, 0]
	var ns := 96
	for jj in ns:
		for ii in ns: regc[pais.regiao_em((ii + 0.5) * 250.0, (jj + 0.5) * 250.0)] += 1
	var regs := {}
	for q in 4: regs[GP.NOMES_REGIAO[q]] = 100.0 * regc[q] / float(ns * ns)
	rel["regioes_pct_do_pais"] = regs
	var yfoz: float = pais.tam - 400.0
	var xfoz: float = pais.rio_x(yfoz)
	var y_entra := -1.0
	var yy := 18000.0
	while yy < pais.tam:
		if pais.mar_em(pais.rio_x(yy), yy): y_entra = yy; break
		yy += 20.0
	rel["rio_chega_ao_mar"] = {"sim": y_entra > 0.0, "foz_x_m": pais.rio_x(y_entra), "foz_y_m": y_entra, "largura_na_foz_m": pais.rio_meia(y_entra) * 2.0}
	var tipos_pt := {}
	for p in pais.pontos: tipos_pt[p.tipo] = tipos_pt.get(p.tipo, 0) + 1
	rel["pontos_estrategicos"] = {"por_tipo": tipos_pt, "lista": pais.pontos}
	rel["inicios_de_faccao"] = pais.inicios
	rel["sede_do_governo"] = pais.governo
	var dcap: Array = []
	for q in pais.inicios: dcap.append(q.dist_capital_m)
	rel["inicios_dist_capital_km"] = {"min": minf_arr(dcap) / 1000.0, "max": maximo(dcap) / 1000.0}
	print("REGIÕES (%% do país): %s | rio chega ao mar em y=%.0f (foz de %.0f m) | pontos estratégicos %s | inícios de facção %d | governo em %s" % [str(regs), y_entra, pais.rio_meia(y_entra) * 2.0, str(tipos_pt), pais.inicios.size(), pais.governo.cidade])
	# porto: o que há nos pedaços do porto e da refinaria
	var ptc := {}
	var celulas_conteiner := 0
	for pyy in range(GP.ped_de(0.0, pais.porto.y - 700.0).y, GP.ped_de(0.0, pais.porto.y + 700.0).y + 1):
		for pxx in range(GP.ped_de(pais.porto.x - 800.0, 0.0).x, GP.ped_de(pais.porto.x + 800.0, 0.0).x + 1):
			var ppd = Pedaco.new(pais, Vector2i(pxx, pyy))
			for t in ppd.contagem_tipo: ptc[t] = ptc.get(t, 0) + ppd.contagem_tipo[t]
			for tt in ppd.tipo:
				if tt == 7: celulas_conteiner += 1
			for ed in ppd.edificios:
				if ed.tipo_ed == "quebra-mar": ptc["quebra-mar (trechos)"] = ptc.get("quebra-mar (trechos)", 0) + 1
	var rfc := {}
	for pyy in range(GP.ped_de(0.0, pais.porto.ref.y0).y, GP.ped_de(0.0, pais.porto.ref.y1).y + 1):
		for pxx in range(GP.ped_de(pais.porto.ref.x0, 0.0).x, GP.ped_de(pais.porto.ref.x1, 0.0).x + 1):
			var rpd = Pedaco.new(pais, Vector2i(pxx, pyy))
			for t in rpd.contagem_tipo: rfc[t] = rfc.get(t, 0) + rpd.contagem_tipo[t]
	rel["porto"] = {"edificios_por_tipo": ptc, "celulas_de_conteiner": celulas_conteiner}
	rel["refinaria"] = {"edificios_por_tipo": rfc}
	print("PORTO: %s, %d células de contêiner | REFINARIA: %s" % [str(ptc), celulas_conteiner, str(rfc)])

	# ---------- 3. determinismo ----------
	var pais_b = GP.new(SEM, 48)
	var det_resumo: bool = pais.assinatura() == pais_b.assinatura()
	var pc: Vector2i = GP.ped_de(c.x, c.y)
	var p1 = Pedaco.new(pais, pc)
	var outro = Pedaco.new(pais_b, pc + Vector2i(1, 0))      # outro pedaço ANTES do segundo (ordem diferente)
	var p2 = Pedaco.new(pais_b, pc)
	var det_ped: bool = assina_pedaco(p1) == assina_pedaco(p2)
	var dif_sem: bool = assina_pedaco(Pedaco.new(GP.new(SEM + 1, 48), pc)) != assina_pedaco(p1)
	# em threads, em ordem inversa
	var lista: Array = [pc, pc + Vector2i(-1, 0), GP.ped_de(cc.x, cc.y), GP.ped_de(cb.x, cb.y), GP.ped_de(v.x, v.y), GP.ped_de(pais.cidades[4].x, pais.cidades[4].y), GP.ped_de(pais.aero.x0 + 1200.0, pais.aero.y), GP.ped_de(pais.rio_x(pais.rio.y_dam), pais.rio.y_dam), GP.ped_de(pais.porto.x, pais.porto.y - 100.0), GP.ped_de(pais.porto.x, pais.porto.y + 500.0), GP.ped_de(pais.porto.ref.x0 + 400.0, pais.porto.ref.y0 + 300.0), Vector2i(20, 47)]
	var ref := {}
	for p in lista: ref[p] = assina_pedaco(Pedaco.new(pais, p))
	var gt = Gestor.new(GP.new(SEM, 48))
	var rev := lista.duplicate()
	rev.reverse()
	for p in rev: gt.pede(p)
	gt.espera_todos()
	var det_thread := true
	for p in lista:
		if not gt.cache.has(p) or assina_pedaco(gt.cache[p]) != ref[p]: det_thread = false
	rel["determinismo_resumo"] = det_resumo
	rel["determinismo_pedaco"] = det_ped
	rel["determinismo_pedaco_em_threads_ordem_inversa"] = det_thread
	rel["semente_diferente_muda"] = dif_sem
	print("DETERMINISMO resumo: %s | pedaço em outra ordem: %s | %d pedaços em threads, ordem inversa: %s | semente diferente muda o mapa: %s" % [det_resumo, det_ped, lista.size(), det_thread, dif_sem])

	# ---------- 4. tempo por tipo de pedaço ----------
	var tipos := {
		"cidade velha + cidadela": pc,
		"cidade velha (borda)": GP.ped_de(c.x + 450.0, c.y + 250.0),
		"bairro novo (A)": GP.ped_de(c.x - 1000.0, c.y - 300.0),
		"industrial (A, margem leste)": GP.ped_de(c.x + 1400.0, c.y + 100.0),
		"periferia": GP.ped_de(c.x - 300.0, c.y + 1300.0),
		"vila de referência": GP.ped_de(v.x, v.y),
		"cidade B (planalto)": GP.ped_de(cb.x + 100.0, cb.y + 100.0),
		"cidade C (casas-torre)": GP.ped_de(cc.x + 60.0, cc.y + 40.0),
		"aeroporto": GP.ped_de((pais.aero.x0 + pais.aero.x1) * 0.5, pais.aero.y + 50.0),
		"barragem": GP.ped_de(pais.rio_x(pais.rio.y_dam), pais.rio.y_dam),
		"campo/deserto": Vector2i(5, 5),
		"rio": GP.ped_de(pais.rio_x(c.y + 3000.0), c.y + 3000.0)}
	var tabela := {}
	for nome in tipos:
		var ts: Array = []
		var ultimo
		for k in 3:
			ultimo = Pedaco.new(pais, tipos[nome])
			ts.append(ultimo.t_gera_ms)
		var est: Dictionary = ultimo.estatisticas()
		tabela[nome] = {"ped": str(tipos[nome]), "ms_medio": media(ts), "ms_max": maximo(ts), "predios": est.predios, "covers": est.covers, "com_relevo": not ultimo.elev.is_empty()}
		print("PEDAÇO %-30s %s: %.0f ms (max %.0f) | %d prédios, %d coberturas, relevo=%s" % [nome, str(tipos[nome]), media(ts), maximo(ts), est.predios, est.covers, not ultimo.elev.is_empty()])
	rel["pedacos"] = tabela

	# ---------- 5. % construído por distrito ----------
	var distritos := {}
	var raio_c := 4 if not rapido else 2
	var tempos: Array = []
	var conex: Array = []
	var por_tipo := {}
	for dy in range(-raio_c, raio_c + 1):
		for dx in range(-raio_c, raio_c + 1):
			var pd = Pedaco.new(pais, pc + Vector2i(dx, dy))
			tempos.append(pd.t_gera_ms)
			soma_estat(distritos, pd)
			for t in pd.contagem_tipo: por_tipo[t] = por_tipo.get(t, 0) + pd.contagem_tipo[t]
			if conex.size() < 6 and pd.edificios.size() > 60: conex.append(componente_maior(pd))
	var vilas_acc := {}
	for dy in range(-1, 2):
		for dx in range(-1, 2): soma_estat(vilas_acc, Pedaco.new(pais, GP.ped_de(v.x, v.y) + Vector2i(dx, dy)))
	var torres_acc := {}
	for dy in range(-2, 3):
		for dx in range(-2, 3): soma_estat(torres_acc, Pedaco.new(pais, GP.ped_de(cc.x, cc.y) + Vector2i(dx, dy)))
	var res_dist := {}
	for d in distritos: res_dist["%s (cidade A)" % GP.NOMES_BAIRRO[d]] = pct_distrito(distritos[d])
	for d in vilas_acc: res_dist["%s (vila de referência)" % GP.NOMES_BAIRRO[d]] = pct_distrito(vilas_acc[d])
	for d in torres_acc: res_dist["%s (cidade C)" % GP.NOMES_BAIRRO[d]] = pct_distrito(torres_acc[d])
	rel["construido_por_distrito"] = res_dist
	rel["cidade_A_pedacos"] = tempos.size()
	rel["cidade_A_ms_medio"] = media(tempos)
	rel["cidade_A_ms_max"] = maximo(tempos)
	rel["predios_por_tipo"] = por_tipo
	rel["conexao_maior_componente"] = media(conex)
	for k in res_dist: print("CONSTRUÍDO %-34s: %s" % [k, str(res_dist[k])])
	print("CIDADE A %d pedaços: média %.0f ms, max %.0f ms; por tipo %s" % [tempos.size(), media(tempos), maximo(tempos), str(por_tipo)])
	print("CONEXÃO: fração das células andáveis na maior componente (pedaços com prédios): %.3f" % media(conex))
	rel["becos_sem_saida_cidade_velha"] = becos_sem_saida(p1)
	print("BECOS: %d células de rua com no máximo 1 vizinha de rua (pontas de beco) no pedaço da cidade velha" % rel.becos_sem_saida_cidade_velha)

	# ---------- 6. memória por pedaço ----------
	var memo := {}
	var mA := mb()
	var seg: Array = []
	for dy in range(-1, 2):
		for dx in range(-1, 2): seg.append(Pedaco.new(pais, pc + Vector2i(dx, dy)))
	memo["passivo_mb_por_pedaco"] = (mb() - mA) / 9.0
	mA = mb()
	for pd in seg: pd.garante_astar()
	memo["com_grade_astar_mb_por_pedaco"] = memo.passivo_mb_por_pedaco + (mb() - mA) / 9.0
	mA = mb()
	for pd in seg: pd.prepara_combate()
	memo["em_combate_mb_por_pedaco"] = memo.com_grade_astar_mb_por_pedaco + (mb() - mA) / 9.0
	# conta exata dos vetores de um pedaço passivo
	var q = Pedaco.new(pais, pc)
	var bytes: int = q.tipo.size() + q.predio.size() * 4 + q.altura_cel.size() * 4 + q.andares_cel.size() + q.mat_cel.size() + q.res_cel.size() * 4 + q.solo.size() + q.elev.size() * 4 + q.cov_dados.size() * 4
	memo["vetores_de_um_pedaco_mb"] = bytes / 1048576.0
	memo["edificios_do_pedaco"] = q.edificios.size()
	rel["memoria_por_pedaco"] = memo
	print("MEMÓRIA por pedaço (cidade velha): passivo %.1f MB | com grade A* %.1f MB | em combate (Dictionary de coberturas) %.1f MB | vetores brutos %.2f MB" % [memo.passivo_mb_por_pedaco, memo.com_grade_astar_mb_por_pedaco, memo.em_combate_mb_por_pedaco, memo.vetores_de_um_pedaco_mb])
	seg.clear()

	# ---------- 7. relevo da cidadela no tiro ----------
	var pcd: Vector2i = GP.ped_de(c.cid.x, c.cid.y)
	var pdc = Pedaco.new(pais, pcd)
	var rr2 := RandomNumberGenerator.new()
	rr2.seed = 9
	var cd = c.cid
	var gcd := Vector2(cd.x - pcd.x * 500.0, cd.y - pcd.y * 500.0)
	var eixo := Vector2(cos(cd.ang), sin(cd.ang))
	var fpol: float = pais.cid_f(cd, cd.ang)       # a cidadela é um polígono: distância relativa ao contorno na direção da porta
	var ponto_eixo := func(dd: float, lateral: float) -> Vector2:
		return gcd + Vector2(cos(cd.ang) * cd.rx * dd * fpol, sin(cd.ang) * cd.ry * dd * fpol) + Vector2(-eixo.y, eixo.x) * lateral
	var cont := {"t1": [0, 0, 0], "t2": [0, 0, 0], "t3": [0, 0, 0]}
	var lib_alto := 0
	var bloq_morro := 0      # [pares, livres com relevo, livres com chão plano]
	var chao_plano := func(a: Vector2, b: Vector2) -> float:
		var el: PackedFloat32Array = pdc.elev
		pdc.elev = PackedFloat32Array()
		var r: float = pdc.raio3(a, 1.6, b, 1.6)
		pdc.elev = el
		return r
	# T1: do alto (junto da porta) para o pé da rampa; T2: do pé da rampa para o alto
	for k in 300:
		var a: Vector2 = ponto_eixo.call(rr2.randf_range(1.0, 1.03), rr2.randf_range(-2.0, 2.0))        # na crista, junto da porta
		var b: Vector2 = ponto_eixo.call(rr2.randf_range(1.6, 1.95), rr2.randf_range(-2.0, 2.0))
		var a2: Vector2 = ponto_eixo.call(rr2.randf_range(0.8, 0.92), rr2.randf_range(-2.0, 2.0))      # 15 a 40 m atrás da crista
		if pdc.anda(pdc.cel(a)) and pdc.anda(pdc.cel(b)):
			cont.t1[0] += 1
			if pdc.raio3(a, 1.6, b, 1.6) >= 1.0: cont.t1[1] += 1
			if chao_plano.call(a, b) >= 1.0: cont.t1[2] += 1
		if pdc.anda(pdc.cel(a2)) and pdc.anda(pdc.cel(b)):
			cont.t2[0] += 1
			if pdc.raio3(b, 1.6, a2, 1.6) >= 1.0: cont.t2[1] += 1
			if chao_plano.call(b, a2) >= 1.0: cont.t2[2] += 1
	# T3: atirador no alto, junto da porta, contra alvos nas ruas da cidade velha (60 a 200 m, em leque para fora)
	var tent2 := 0
	while cont.t3[0] < 600 and tent2 < 100000:
		tent2 += 1
		var a3: Vector2 = ponto_eixo.call(1.01, 0.0)
		var ang3: float = cd.ang + rr2.randf_range(-1.1, 1.1)
		var b3: Vector2 = a3 + Vector2(cos(ang3), sin(ang3)) * rr2.randf_range(60.0, 200.0)
		if b3.x < 4 or b3.y < 4 or b3.x > 496 or b3.y > 496: continue
		var cb3 := pdc.cel(b3)
		if pdc.macros[(cb3.y / 25) * 10 + cb3.x / 25] != 1: continue      # só alvos dentro da cidade velha (beco, rua, pátio)
		if pdc.tipo[pdc.idx(cb3)] != 1 and pdc.tipo[pdc.idx(cb3)] != 0: continue
		cont.t3[0] += 1
		var com3: float = pdc.raio3(a3, 1.6, b3, 1.6)
		var sem3: float = chao_plano.call(a3, b3)
		if com3 >= 1.0: cont.t3[1] += 1
		if sem3 >= 1.0: cont.t3[2] += 1
		if com3 >= 1.0 and sem3 < 1.0: lib_alto += 1
		if com3 < 1.0 and sem3 >= 1.0: bloq_morro += 1
	rel["cidadela_tiro"] = {"topo_m": pdc.elev_em(pdc.idx(pdc.cel(gcd))),
		"T1_da_crista_para_o_pe_da_rampa": {"pares": cont.t1[0], "livres_com_relevo": cont.t1[1], "livres_chao_plano": cont.t1[2]},
		"T2_do_pe_da_rampa_para_atras_da_crista": {"pares": cont.t2[0], "livres_com_relevo": cont.t2[1], "livres_chao_plano": cont.t2[2]},
		"T3_da_crista_contra_ruas_da_cidade": {"pares": cont.t3[0], "livres_com_relevo": cont.t3[1], "livres_chao_plano": cont.t3[2], "liberados_por_estar_no_alto": lib_alto, "bloqueados_pelo_morro": bloq_morro}}
	# relevo contínuo entre pedaços: raios de céu aberto que saem do pedaço para o vizinho a oeste (o morro do vizinho bloqueia?)
	var xp := {"pares": 0, "livres_saindo_do_pedaco": 0, "bloqueados_dentro_do_pedaco": 0, "bloqueados_pelo_morro_do_vizinho": 0, "pedacos_testados": []}
	var rr3 := RandomNumberGenerator.new()
	rr3.seed = 21
	var alvos_xp: Array = [GP.ped_de(pais.passo_pos.x, pais.passo_pos.y), GP.ped_de(pais.passo_pos.x, pais.passo_pos.y) + Vector2i(0, 1), Vector2i(44, 3), Vector2i(45, 20), Vector2i(10, 12), pcd + Vector2i(1, 0)]
	for pk in alvos_xp:
		var pxk = Pedaco.new(pais, pk)
		xp.pedacos_testados.append("%s (relevo %s, relevo ao redor %s)" % [str(pk), str(not pxk.elev.is_empty()), str(pxk._relevo_vizinho)])
		var feitos2 := 0
		var tent3 := 0
		while feitos2 < 300 and tent3 < 20000:
			tent3 += 1
			var a4 := Vector2(rr3.randf_range(4.0, 160.0), rr3.randf_range(20.0, 480.0))
			if not pxk.anda(pxk.cel(a4)) or pxk.tipo[pxk.idx(pxk.cel(a4))] != 0: continue
			var b4 := a4 + Vector2(rr3.randf_range(-450.0, -60.0), rr3.randf_range(-150.0, 150.0))
			if b4.x >= -10.0: continue
			feitos2 += 1
			xp.pares += 1
			var tb: float = (0.0 - a4.x) / (b4.x - a4.x)          # fração do raio em que ele cruza a borda do pedaço
			var rv: float = pxk.raio3(a4, 1.6, b4, 1.6)
			if rv >= 1.0: xp.livres_saindo_do_pedaco += 1
			elif rv > tb + 0.001: xp.bloqueados_pelo_morro_do_vizinho += 1
			else: xp.bloqueados_dentro_do_pedaco += 1
	rel["relevo_entre_pedacos"] = xp
	print("RELEVO ENTRE PEDAÇOS (tiros de céu aberto para o pedaço vizinho a oeste; antes todo raio que saía era barrado na borda): %s" % str(xp))
	print("CIDADELA no tiro (topo a %.0f m): T1 alto->pé da rampa %s | T2 pé->alto %s | T3 alto->ruas da cidade %s (liberados por estar no alto %d, bloqueados pelo morro %d)  [pares, livres com relevo, livres com chão plano]" % [rel.cidadela_tiro.topo_m, str(cont.t1), str(cont.t2), str(cont.t3), lib_alto, bloq_morro])

	# ---------- 8. caminho longo e curto ----------
	var gest = Gestor.new(pais)
	var ts_l: Array = []
	var res
	for i in 200:
		var t1 := Time.get_ticks_usec()
		res = pais.caminho_longo(v.x, v.y, c.x, c.y)
		ts_l.append(ms(t1))
	var ts_diag: Array = []
	for i in 50:
		var t1 := Time.get_ticks_usec()
		pais.caminho_longo(500.0, 500.0, 22000.0, 19000.0)
		ts_diag.append(ms(t1))
	var ts_50: Array = []
	for i in 20:
		var t1 := Time.get_ticks_usec()
		pais50.caminho_longo(500.0, 500.0, 46000.0, 40000.0)
		ts_50.append(ms(t1))
	var comp_long := 0.0
	for i in range(res.size() - 1):
		comp_long += Vector2(res[i][0] - res[i + 1][0], res[i][1] - res[i + 1][1]).length()
	var rAB = pais.caminho_longo(c.x, c.y, cb.x, cb.y)
	var comp_ab := 0.0
	for i in range(rAB.size() - 1): comp_ab += Vector2(rAB[i][0] - rAB[i + 1][0], rAB[i][1] - rAB[i + 1][1]).length()
	rel["caminho_longo_vila_centro_ms"] = media(ts_l)
	rel["caminho_longo_vila_centro_m"] = comp_long
	rel["caminho_longo_cidadeA_cidadeB_m"] = comp_ab
	rel["caminho_diagonal_24km_ms"] = media(ts_diag)
	rel["caminho_diagonal_50km_ms"] = media(ts_50)
	print("CAMINHO LONGO vila -> centro: %.2f ms (%.0f m) | cidade A -> B: %.0f m | diagonal 24 km: %.2f ms | diagonal 50 km: %.2f ms" % [media(ts_l), comp_long, comp_ab, media(ts_diag), media(ts_50)])
	gest.atualiza([GP.ped_de(v.x, v.y), pc], 0)
	var t2 := Time.get_ticks_usec()
	var cam = gest.caminho(v.x, v.y, c.x, c.y)
	var t_fino := ms(t2)
	var n_fino := 0
	for k in cam.fino: n_fino += cam.fino[k].size()
	rel["caminho_total_ms"] = t_fino
	rel["caminho_total_pontos_finos"] = n_fino
	print("CAMINHO grosso + fino nos pedaços carregados: %.1f ms, %d pontos finos em %d pedaços" % [t_fino, n_fino, cam.fino.size()])
	var pdn = Pedaco.new(pais, GP.ped_de(c.x - 1000.0, c.y - 300.0))
	pdn.garante_astar()
	var rr := RandomNumberGenerator.new()
	rr.seed = 5
	var ts_c: Array = []
	var feitos := 0
	var tent := 0
	while feitos < 60 and tent < 2000:
		tent += 1
		var a := Vector2i(rr.randi_range(20, 230), rr.randi_range(20, 230))
		if not pdn.anda(a): continue
		var ang := rr.randf() * TAU
		var b := Vector2i(a.x + int(cos(ang) * 60), a.y + int(sin(ang) * 60))
		if not pdn.anda(b): continue
		var t1 := Time.get_ticks_usec()
		var cm := pdn.caminho(pdn.centro(a), pdn.centro(b))
		ts_c.append(ms(t1))
		feitos += 1
	rel["caminho_curto_120m_ms"] = media(ts_c)
	print("CAMINHO CURTO (~120 m) no pedaço denso: %.2f ms" % media(ts_c))

	# ---------- 9. raio3 ----------
	var teste = Mapa.new(100)
	var r_teste := tempo_raio3(teste, 20000, 3)
	var r_novo := tempo_raio3(pdn, 20000, 3)
	var r_velha := tempo_raio3(p1, 20000, 3)
	var r_relevo := tempo_raio3(pdc, 20000, 3)
	rel["raio3_us"] = {"bairro_de_teste": r_teste, "bairro_novo": r_novo, "cidade_velha": r_velha, "cidadela_com_relevo": r_relevo}
	print("RAIO3 (µs por raio): bairro de teste %.2f | pedaço bairro novo %.2f | cidade velha %.2f | cidadela com relevo %.2f" % [r_teste, r_novo, r_velha, r_relevo])

	# ---------- 10. combate num pedaço ----------
	var passos := 240 if not rapido else 80
	var ms_teste := tempo_passo(Mundo.new(100, 1003, null, teste), passos)
	var ms_novo := tempo_passo(Mundo.new(100, 1003, null, pdn), passos)
	var ms_velha := tempo_passo(Mundo.new(100, 1003, null, p1), passos)
	var ms_cid := tempo_passo(Mundo.new(100, 1003, null, pdc), passos)
	rel["combate_ms_por_passo"] = {"bairro_de_teste": ms_teste, "bairro_novo": ms_novo, "cidade_velha": ms_velha, "cidadela_com_relevo": ms_cid}
	print("COMBATE (ms por passo, %d passos): bairro de teste %.2f | bairro novo %.2f | cidade velha %.2f | cidadela com relevo %.2f" % [passos, ms_teste, ms_novo, ms_velha, ms_cid])

	# ---------- 11. gestor: 3x3 em segundo plano ----------
	var g2 := Gestor.new(pais)
	var tg := Time.get_ticks_usec()
	g2.atualiza_fundo([pc], 1)
	var t_pedido := ms(tg)
	g2.espera_todos()
	rel["gestor_3x3_pedido_ms"] = t_pedido
	rel["gestor_3x3_total_ms"] = ms(tg)
	print("GESTOR 3x3 em segundo plano: pedir os 9 leva %.2f ms na thread principal; todos prontos em %.0f ms" % [t_pedido, ms(tg)])

	# ---------- 12. precisão ----------
	var x_g := 23999.0
	var passo_f32 := 0.0
	var v32 := Vector2(x_g, 0.0)
	var d := 1.0
	while d > 1e-7:
		if Vector2(x_g + d, 0.0).x != v32.x: passo_f32 = d
		d *= 0.5
	var x_l := GP.local_de(23999.0, 100.0).x
	var passo_loc := 0.0
	d = 1.0
	while d > 1e-7:
		if Vector2(x_l + d, 0.0).x != Vector2(x_l, 0.0).x: passo_loc = d
		d *= 0.5
	rel["precisao_float32_a_24km_m"] = passo_f32
	rel["precisao_float32_local_m"] = passo_loc
	print("PRECISÃO: menor passo de um Vector2 a 24 km da origem = %.5f m; no pedaço = %.7f m" % [passo_f32, passo_loc])

	var f := FileAccess.open("res://testes/relatorios/mapa/medidas.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(rel, "  "))
	f.close()
	quit()
