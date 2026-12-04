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
	var v = pais.vilas[0]
	print("cidade em (%.0f, %.0f) m, vila em (%.0f, %.0f) m, distância %.0f m" % [c.x, c.y, v.x, v.y, sqrt((c.x - v.x) * (c.x - v.x) + (c.y - v.y) * (c.y - v.y))])

	# ---------- 2. determinismo ----------
	var pais_b = GP.new(SEM, 48)
	var det_resumo: bool = pais.assinatura() == pais_b.assinatura()
	var pc: Vector2i = GP.ped_de(c.x - 130.0, c.y - 90.0)
	var p1 = Pedaco.new(pais, pc)
	var outro = Pedaco.new(pais_b, pc + Vector2i(1, 0))      # gera outro pedaço ANTES do segundo (ordem diferente)
	var p2 = Pedaco.new(pais_b, pc)
	var det_ped: bool = hash(p1.tipo) == hash(p2.tipo) and hash(p1.predio) == hash(p2.predio) and hash(p1.andares_cel) == hash(p2.andares_cel) and p1.edificios.size() == p2.edificios.size() and p1.covers.size() == p2.covers.size()
	var dif_sem: bool = hash(Pedaco.new(GP.new(SEM + 1, 48), pc).tipo) != hash(p1.tipo)
	rel["determinismo_resumo"] = det_resumo
	rel["determinismo_pedaco"] = det_ped
	rel["semente_diferente_muda"] = dif_sem
	print("DETERMINISMO resumo: %s | pedaço (gerado em outra ordem): %s | semente diferente muda o mapa: %s" % [det_resumo, det_ped, dif_sem])

	# ---------- 3. tempo e memória por tipo de pedaço ----------
	var tipos := {
		"cidade velha": GP.ped_de(c.x - 130.0, c.y - 90.0),
		"cidade velha 2": GP.ped_de(c.x - 600.0, c.y + 400.0),
		"bairro novo": GP.ped_de(c.x - 500.0, c.y - 700.0),
		"industrial": GP.ped_de(c.x + 900.0, c.y + 400.0),
		"periferia": GP.ped_de(c.x - 300.0, c.y + 1300.0),
		"vila": GP.ped_de(v.x, v.y),
		"campo/deserto": Vector2i(5, 5),
		"morro": Vector2i(0, 0),
		"rio": GP.ped_de(pais.rio_x(c.y + 3000.0), c.y + 3000.0),
	}
	# acha um pedaço de morro de verdade
	for y in pais.nc:
		for x in pais.nc:
			if pais.terreno[y * pais.nc + x] == GP.T_MORRO and tipos["morro"] == Vector2i(0, 0): tipos["morro"] = Vector2i(x, y)
	var tabela := {}
	for nome in tipos:
		var ts: Array = []
		var memo := 0.0
		var ultimo
		for k in 3:
			var ma := mb()
			ultimo = Pedaco.new(pais, tipos[nome])
			ts.append(ultimo.t_gera_ms)
			memo = mb() - ma
		var est: Dictionary = ultimo.estatisticas()
		tabela[nome] = {"ped": str(tipos[nome]), "ms_medio": media(ts), "ms_max": maximo(ts), "mem_mb": memo, "predios": est.predios, "covers": est.covers}
		print("PEDAÇO %-15s %s: %.0f ms (max %.0f)| %d prédios, %d coberturas (memória: ver GESTOR)" % [nome, str(tipos[nome]), media(ts), maximo(ts), est.predios, est.covers])
	rel["pedacos"] = tabela

	# ---------- 4. cidade inteira: prédios por bairro ----------
	var por_bairro := {}
	var por_tipo := {}
	var tempos: Array = []
	var cobs := 0
	var raio_c := 3 if not rapido else 1
	var pcc := GP.ped_de(c.x, c.y)
	var conex: Array = []
	for dy in range(-raio_c, raio_c + 1):
		for dx in range(-raio_c, raio_c + 1):
			var pd = Pedaco.new(pais, pcc + Vector2i(dx, dy))
			tempos.append(pd.t_gera_ms)
			cobs += pd.covers.size()
			for b in pd.contagem: por_bairro[b] = por_bairro.get(b, 0) + pd.contagem[b]
			for t in pd.contagem_tipo: por_tipo[t] = por_tipo.get(t, 0) + pd.contagem_tipo[t]
			if conex.size() < 6 and pd.edificios.size() > 60: conex.append(componente_maior(pd))
	var nomes_b := {}
	for b in por_bairro: nomes_b[GP.NOMES_BAIRRO[b]] = por_bairro[b]
	rel["cidade_pedacos"] = tempos.size()
	rel["cidade_ms_medio"] = media(tempos)
	rel["cidade_ms_max"] = maximo(tempos)
	rel["predios_por_bairro"] = nomes_b
	rel["predios_por_tipo"] = por_tipo
	rel["conexao_maior_componente"] = media(conex)
	print("CIDADE %d pedaços (%.1f km²): média %.0f ms, max %.0f ms; prédios por bairro %s; por tipo %s" % [tempos.size(), tempos.size() * 0.25, media(tempos), maximo(tempos), str(nomes_b), str(por_tipo)])
	print("CONEXÃO: fração das células andáveis na maior componente (pedaços com prédios): %.3f" % media(conex))

	# ---------- 5. caminho longo e curto ----------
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
		pais.caminho_longo(100.0, 100.0, pais.tam - 100.0, pais.tam - 100.0)
		ts_diag.append(ms(t1))
	var ts_50: Array = []
	for i in 20:
		var t1 := Time.get_ticks_usec()
		pais50.caminho_longo(100.0, 100.0, pais50.tam - 100.0, pais50.tam - 100.0)
		ts_50.append(ms(t1))
	var comp_long := 0.0
	for i in range(res.size() - 1):
		comp_long += Vector2(res[i][0] - res[i + 1][0], res[i][1] - res[i + 1][1]).length()
	rel["caminho_longo_vila_centro_ms"] = media(ts_l)
	rel["caminho_longo_vila_centro_pedacos"] = res.size()
	rel["caminho_longo_vila_centro_m"] = comp_long
	rel["caminho_diagonal_24km_ms"] = media(ts_diag)
	rel["caminho_diagonal_50km_ms"] = media(ts_50)
	print("CAMINHO LONGO vila -> centro: %.2f ms (%d pontos, %.0f m) | diagonal 24 km: %.2f ms | diagonal 50 km: %.2f ms" % [media(ts_l), res.size(), comp_long, media(ts_diag), media(ts_50)])
	# trecho fino: carrega vila e centro e faz o A* fino dentro dos pedaços
	gest.atualiza([GP.ped_de(v.x, v.y), pcc], 0)
	var t2 := Time.get_ticks_usec()
	var cam = gest.caminho(v.x, v.y, c.x, c.y)
	var t_fino := ms(t2)
	var n_fino := 0
	for k in cam.fino: n_fino += cam.fino[k].size()
	rel["caminho_total_ms"] = t_fino
	rel["caminho_total_pontos_finos"] = n_fino
	print("CAMINHO grosso + fino nos pedaços carregados (vila e centro): %.1f ms, %d pontos finos em %d pedaços" % [t_fino, n_fino, cam.fino.size()])
	# caminho curto (100-150 m) num pedaço denso
	var pdn = Pedaco.new(pais, GP.ped_de(c.x - 500.0, c.y - 700.0))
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
	var ts_m: Array = []
	feitos = 0; tent = 0
	while feitos < 30 and tent < 2000:
		tent += 1
		var a := Vector2i(rr.randi_range(5, 245), rr.randi_range(5, 245))
		var b := Vector2i(rr.randi_range(5, 245), rr.randi_range(5, 245))
		if not pdn.anda(a) or not pdn.anda(b): continue
		var t1 := Time.get_ticks_usec()
		pdn.caminho(pdn.centro(a), pdn.centro(b))
		ts_m.append(ms(t1))
		feitos += 1
	rel["caminho_no_pedaco_todo_ms"] = media(ts_m)
	print("CAMINHO CURTO (~120 m) no pedaço denso: %.2f ms | atravessando o pedaço (~300 m): %.2f ms" % [media(ts_c), media(ts_m)])

	# ---------- 6. raio3 ----------
	var teste = Mapa.new(100)
	var r_teste := tempo_raio3(teste, 20000, 3)
	var r_novo := tempo_raio3(pdn, 20000, 3)
	var r_velha := tempo_raio3(p1, 20000, 3)
	rel["raio3_us"] = {"bairro_de_teste": r_teste, "bairro_novo": r_novo, "cidade_velha": r_velha}
	print("RAIO3 (µs por raio de 20-150 m): bairro de teste %.2f | pedaço bairro novo %.2f | pedaço cidade velha %.2f" % [r_teste, r_novo, r_velha])

	# ---------- 7. combate num pedaço ----------
	var passos := 240 if not rapido else 80
	var ms_teste := tempo_passo(Mundo.new(100, 1003, null, teste), passos)
	var ms_novo := tempo_passo(Mundo.new(100, 1003, null, pdn), passos)
	var ms_velha := tempo_passo(Mundo.new(100, 1003, null, p1), passos)
	rel["combate_ms_por_passo"] = {"bairro_de_teste": ms_teste, "bairro_novo": ms_novo, "cidade_velha": ms_velha}
	print("COMBATE (ms por passo, %d passos): bairro de teste %.2f | pedaço bairro novo %.2f | pedaço cidade velha %.2f" % [passos, ms_teste, ms_novo, ms_velha])

	# ---------- 8. gestor: 3x3 carregados ----------
	var g2 := Gestor.new(pais)
	var mg := mb()
	var tg := Time.get_ticks_usec()
	g2.atualiza([pc], 1)
	rel["gestor_3x3_ms"] = ms(tg)
	rel["gestor_3x3_mem_mb"] = mb() - mg
	print("GESTOR 3x3 pedaços (centro da cidade): %.0f ms, ~%.1f MB" % [ms(tg), mb() - mg])

	# ---------- 9. precisão ----------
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
	print("PRECISÃO: menor passo de um Vector2 a 24 km da origem = %.5f m; no pedaço (local %.1f m) = %.7f m" % [passo_f32, x_l, passo_loc])

	var f := FileAccess.open("res://testes/relatorios/mapa/medidas.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(rel, "  "))
	f.close()
	quit()
