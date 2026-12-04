extends SceneTree
# Roda N combates sem tela e grava métricas em JSON.
# Uso: godot --headless --path godot/ --script res://testes/rodar_testes.gd -- n=12 rodadas=3 saida=/caminho.json
const K = preload("res://sim/constantes.gd")
const Mundo = preload("res://sim/mundo.gd")
const Memoria = preload("res://sim/memoria.gd")

func _args() -> Dictionary:
	var d := {"n": "12", "rodadas": "3", "mapas": "4", "saida": "res://testes/resultado.json", "atacante": "0"}
	for a in OS.get_cmdline_user_args():
		var p = a.split("=")
		if p.size() == 2: d[p[0]] = p[1]
	return d

func roda(sem_mapa: int, sem_combate: int, mem, mapa, rodada: int) -> Dictionary:
	var m = Mundo.new(sem_mapa, sem_combate, mem, mapa, {"atacante": int(_args().atacante)})
	m.gravar_eventos = false
	m.rodada = rodada
	m.ordem_do_jogador(m.objetivo_padrao())
	var t0 := Time.get_ticks_usec()
	while m.fim == "":
		m.passo()
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	# nas métricas, "azul" = lado ATACANTE e "verm" = lado defensor (no cenário espelhado o atacante é o vermelho)
	var at: int = m.atacante
	var fim_rel: String = "azul" if m.fim == m.nome_lado(at) else ("vermelho" if m.fim == m.nome_lado(1 - at) else "empate")
	var r := {
		"mapa": sem_mapa, "combate": sem_combate, "rodada": rodada, "fim": fim_rel, "atacante": m.atacante, "tempo_s": snappedf(m.t, 0.1),
		"baixas_azul": m.stats.baixas[at], "baixas_verm": m.stats.baixas[1 - at],
		"cob_azul": snappedf(m.porcentagem_cobertura(at), 0.1), "cob_verm": snappedf(m.porcentagem_cobertura(1 - at), 0.1),
		"assaltos": m.stats.assaltos, "assaltos_coord": m.stats.assaltos_coord, "replanos": m.stats.replanos,
		"flancos": m.stats.flancos, "ms_total": snappedf(ms, 1.0), "ms_por_passo": snappedf(ms / maxf(1.0, m.stats.ticks), 0.001),
		"razoes": m.stats.razoes, "sync": m.stats.sync, "fumaca": m.stats.fumaca, "salva": m.stats.salva, "ms_planejando": snappedf(m.stats.tempo_planejando_ms, 1.0), "acertos_amigos": m.stats.acertos_amigos,
		"baixas_pos": m.stats.baixas_pos, "granadas": m.stats.granadas, "tiros": m.stats.tiros,
	}
	return r

func _init() -> void:
	var a := _args()
	var n := int(a.n)
	var res := {"combates": [], "rodadas": [], "resumo": {}}
	# 1) N combates independentes (mapas e sementes diferentes), memória zerada
	for i in n:
		var c := roda(100 + i % 6, 1000 + i, null, null, 1)
		res.combates.append(c)
		print("combate %d mapa %d: %s em %ds, baixas A%d V%d, cob A%.0f%% V%.0f%%, assaltos %d/%d" % [i, c.mapa, c.fim, c.tempo_s, c.baixas_azul, c.baixas_verm, c.cob_azul, c.cob_verm, c.assaltos_coord, c.assaltos])
	# 2) rodadas seguidas no mesmo mapa (memória)
	for mp in int(a.mapas):
		var mem = Memoria.new()
		var quentes: Array = []
		for r in int(a.rodadas):
			# cada rodada e cada controle partem de um mapa INTACTO (mesma semente), pois o mapa muda durante a batalha
			var c := roda(200 + mp, 5000 + mp * 10 + r, mem, null, r + 1)
			if r == 0:
				quentes = mem.pontos_quentes(6, 0.7)
				c["quentes"] = quentes.size()
			# baixas dentro de 15 m dos pontos quentes da rodada 1
			var perto := 0
			for b in c.baixas_pos:
				for q in quentes:
					if b.pos.distance_to(q) < 15.0:
						perto += 1; break
			c["baixas_nos_quentes"] = perto
			# controle: mesma semente de combate, mas sem memória (mede o efeito da lição, sem o viés de ter escolhido os pontos na rodada 1)
			if r > 0:
				var ctl := roda(200 + mp, 5000 + mp * 10 + r, null, null, r + 1)
				var perto_c := 0
				for b in ctl.baixas_pos:
					for q in quentes:
						if b.pos.distance_to(q) < 15.0:
							perto_c += 1; break
				c["controle_sem_memoria_baixas_nos_quentes"] = perto_c
				c["controle_sem_memoria_baixas_azul"] = ctl.baixas_azul
				c["controle_sem_memoria_fim"] = ctl.fim
			mem.fim_de_rodada()
			c.erase("baixas_pos")
			res.rodadas.append(c)
			print("mapa %d rodada %d: %s em %ds, baixas A%d V%d, nos pontos quentes: %d" % [200 + mp, r + 1, c.fim, c.tempo_s, c.baixas_azul, c.baixas_verm, perto])
	for c in res.combates: c.erase("baixas_pos")
	res.resumo = _resumo(res)
	print(JSON.stringify(res.resumo, "  "))
	var f := FileAccess.open(a.saida, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(res, "  "))
		f.close()
	quit()

func _media(l: Array) -> float:
	if l.is_empty(): return 0.0
	var s := 0.0
	for v in l: s += v
	return snappedf(s / l.size(), 0.01)

func _resumo(res: Dictionary) -> Dictionary:
	var cs: Array = res.combates
	var vit := 0
	var cob_a: Array = []
	var cob_v: Array = []
	var ass := 0
	var coord := 0
	var dist: Array = []
	var dist_d: Array = []
	var exp: Array = []
	var exp_d: Array = []
	var ms: Array = []
	var bz: Array = []
	var bv: Array = []
	var tem: Array = []
	var empates := 0
	var razoes: Array = []
	var syncs: Array = []
	for c in cs + res.rodadas:
		if c.fim == "azul": vit += 1
		cob_a.append(c.cob_azul); cob_v.append(c.cob_verm)
		ass += c.assaltos; coord += c.assaltos_coord
		for f in c.flancos:
			dist.append(f.dist_media); dist_d.append(f.dist_direta); exp.append(f.exposto); exp_d.append(f.exposto_direta)
		ms.append(c.ms_por_passo); bz.append(c.baixas_azul); bv.append(c.baixas_verm)
		razoes.append_array(c.razoes); syncs.append_array(c.sync)
		if c.fim == "empate": empates += 1
		else: tem.append(c.tempo_s)
	var todos: Array = cs + res.rodadas
	# rodada 2 contra rodada 1
	var por_rodada := {}
	for c in res.rodadas:
		var k := str(c.rodada)
		if not por_rodada.has(k): por_rodada[k] = {"quentes": [], "baixas_azul": [], "vitorias": 0, "controle": [], "controle_baixas": []}
		por_rodada[k].quentes.append(c.baixas_nos_quentes)
		if c.has("controle_sem_memoria_baixas_nos_quentes"):
			por_rodada[k].controle.append(c.controle_sem_memoria_baixas_nos_quentes)
			por_rodada[k].controle_baixas.append(c.controle_sem_memoria_baixas_azul)
		por_rodada[k].baixas_azul.append(c.baixas_azul)
		if c.fim == "azul": por_rodada[k].vitorias += 1
	# memória: diferença pareada (rodada com memória - controle sem memória, mesma semente) por mapa, com desvio-padrão
	var difs := {}
	for c in res.rodadas:
		if c.has("controle_sem_memoria_baixas_nos_quentes"):
			var k2 := str(c.rodada)
			if not difs.has(k2): difs[k2] = []
			difs[k2].append(float(c.baixas_nos_quentes - c.controle_sem_memoria_baixas_nos_quentes))
	var memoria := {}
	for k2 in difs:
		var l: Array = difs[k2]
		var mu := 0.0
		for v in l: mu += v
		mu /= maxf(1.0, l.size())
		var vr := 0.0
		for v in l: vr += (v - mu) * (v - mu)
		var dp := sqrt(vr / maxf(1.0, l.size() - 1.0))
		memoria["rodada " + k2] = {"mapas": l.size(), "dif_media_baixas_nos_pontos_quentes": snappedf(mu, 0.01), "desvio_padrao": snappedf(dp, 0.01), "erro_padrao": snappedf(dp / sqrt(maxf(1.0, l.size())), 0.01)}
	var pr := {}
	for k in por_rodada:
		pr[k] = {"media_baixas_nos_pontos_quentes": _media(por_rodada[k].quentes), "media_baixas_azul": _media(por_rodada[k].baixas_azul), "vitorias_azul": por_rodada[k].vitorias,
			"controle_sem_memoria_baixas_nos_pontos_quentes": _media(por_rodada[k].controle), "controle_sem_memoria_baixas_azul": _media(por_rodada[k].controle_baixas)}
	return {
		"combates_total": todos.size(), "vitorias_azul": vit, "vitorias_azul_%": snappedf(100.0 * vit / maxf(1.0, cs.size() + res.rodadas.size()), 0.1),
		"cobertura_sob_fogo_azul_%": _media(cob_a), "cobertura_sob_fogo_verm_%": _media(cob_v),
		"assaltos": ass, "assaltos_com_prender_e_flanco": coord,
		"assaltos_coordenados_%": snappedf(100.0 * coord / maxf(1.0, ass), 0.1),
		"flanco_dist_media_ao_contato_m": _media(dist), "flanco_dist_media_rota_direta_m": _media(dist_d),
		"flanco_trechos_expostos_frac": _media(exp), "flanco_trechos_expostos_rota_direta_frac": _media(exp_d),
		"n_flancos": dist.size(),
		"baixas_azul_media": _media(bz), "baixas_verm_media": _media(bv), "duracao_media_s_sem_empates": _media(tem), "empates_1200s": empates, "vitorias_vermelho": todos.size() - vit - empates,
		"ms_por_passo_media": _media(ms),
		"rodadas": pr, "memoria_pareada": memoria,
		"razao_local_assalto_media": _media(razoes), "n_assaltos_medidos": razoes.size(), "sincronia_chegada_s": _media(syncs),
	}
