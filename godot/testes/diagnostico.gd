extends SceneTree
# Diagnóstico: por que a cobertura caiu, por que os assaltos coordenados caíram. Roda N combates e soma as categorias.
const Mundo = preload("res://sim/mundo.gd")
func _init() -> void:
	var n := 8
	for a in OS.get_cmdline_user_args():
		if a.begins_with("n="): n = int(a.substr(2))
	var cat := [{}, {}]
	var fase_t := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var motivos := {}
	var tc := []; var tp := []; var tf := []; var ta := []
	var fins := {}
	var dur := []
	var tiros := [0, 0]; var acertos := [0, 0]
	var mortes := {}
	var causas := {}
	var por_atirador := {}
	var expl := {"rpg": 0, "granada": 0, "perto": 0, "mortos": 0, "feridos": 0}
	var motivos_e := {}
	var pr := {"t": 0.0, "def_ticks": 0, "def_sup": 0, "ge2": 0, "ticks": 0}
	var expo_l: Array = []
	var dist_prender: Array = []
	var atacante_mortes := 0
	var razoes: Array = []; var syncs: Array = []; var fum := {"lancadas": 0, "cruz_fumaca": 0, "cruz_expostos": 0, "cruz_livres": 0}; var salva := {"disp": 0, "perto": 0}
	var cegas := [0, 0]; var mirados := [0, 0]; var vig := 0; var ps_t := 0; var ps_n := 0
	for i in n:
		var m = Mundo.new(100 + i % 6, 1000 + i)
		m.gravar_eventos = false
		m.ordem_do_jogador(Mundo.OBJ_PADRAO)
		while m.fim == "": m.passo()
		for l in 2:
			for k in m.stats.cat[l]: cat[l][k] = cat[l].get(k, 0.0) + m.stats.cat[l][k]
		for f in 6: fase_t[f] += m.stats.fase_t[f]
		for k in m.stats.motivos: motivos[k] = motivos.get(k, 0) + m.stats.motivos[k]
		if m.stats.t_contato >= 0: tc.append(m.stats.t_contato)
		if m.stats.t_posicao >= 0: tp.append(m.stats.t_posicao)
		if m.stats.t_flanco >= 0: tf.append(m.stats.t_flanco)
		if m.stats.t_assalto >= 0: ta.append(m.stats.t_assalto)
		for mo in m.stats.mortes:
			if mo.lado != 0: continue
			causas[mo.causa] = causas.get(mo.causa, 0) + 1
			por_atirador[mo.atirador_esq] = por_atirador.get(mo.atirador_esq, 0) + 1
			var k := "fase%d %s %s dist%s %s" % [mo.fase, mo.papel, "andando" if mo.movendo else "parado", "<30" if mo.dist < 30 else ("30-80" if mo.dist < 80 else ">80"), "COM cobertura" if mo.cob else "sem cobertura"]
			mortes[k] = mortes.get(k, 0) + 1
		for k in expl: expl[k] += m.stats.expl[k]
		for k in m.stats.expl.motivos: motivos_e[k] = motivos_e.get(k, 0.0) + m.stats.expl.motivos[k]
		for k in pr: pr[k] += m.stats.prender[k]
		expo_l.append_array(m.stats.expo)
		for mo in m.stats.mortes:
			if mo.lado == m.atacante and mo.papel == "prender": dist_prender.append(mo.dist)
		razoes.append_array(m.stats.razoes); syncs.append_array(m.stats.sync)
		for k in fum: fum[k] += m.stats.fumaca[k]
		for k in salva: salva[k] += m.stats.salva[k]
		for l in 2: cegas[l] += m.stats.cegas[l]; mirados[l] += m.stats.mirados[l]
		vig += m.stats.vigia_tiros; ps_t += m.stats.pontos_sup_ticks; ps_n += m.stats.pontos_sup_n
		fins[m.fim] = fins.get(m.fim, 0) + 1
		dur.append(m.t)
		for l in 2: tiros[l] += m.stats.tiros[l]; acertos[l] += m.stats.acertos[l]
	for l in 2:
		var tot := 0.0
		for k in cat[l]: tot += cat[l][k]
		var o := {}
		for k in cat[l]: o[k] = snappedf(100.0 * cat[l][k] / maxf(tot, 1.0), 0.1)
		print("DIAG lado ", ["azul", "vermelho"][l], " tempo sob fogo (%) por categoria: ", o, " total s ", int(tot))
	print("DIAG tempo (s) somado em cada fase do líder [aprox, prender, flanq, assalto, consol, retirada]: ", fase_t)
	print("DIAG motivos de replanejamento: ", motivos)
	print("DIAG t do 1º contato / prender em posição / início do flanco / início do assalto (médias, n): ", _med(tc), _med(tp), _med(tf), _med(ta))
	print("DIAG fins ", fins, " duração média ", _med(dur), " tiros ", tiros, " acertos ", acertos)
	print("DIAG causa das mortes azuis: ", causas, " por esquadrão do atirador: ", por_atirador)
	print("DIAG (a) explosivos do ataque: disparados RPG ", expl.rpg, " granada ", expl.granada, "; caíram a < 4 m de defensor: ", expl.perto, "; defensores mortos por explosivo: ", expl.mortos, " feridos: ", expl.feridos)
	var mk := motivos_e.keys()
	mk.sort_custom(func(a, b): return motivos_e[a] > motivos_e[b])
	for k in mk: print("DIAG (a) não disparou (soldado-segundos com arma pronta): ", k, " = ", int(motivos_e[k]))
	print("DIAG (b) fase prender: defensores com sup>0,5 em ", snappedf(100.0 * pr.def_sup / maxf(1.0, pr.def_ticks), 0.1), "% do tempo (por defensor); >=2 defensores suprimidos ao mesmo tempo em ", snappedf(100.0 * pr.ge2 / maxf(1.0, pr.ticks), 0.1), "% da fase; duração somada ", int(pr.t), " s")
	var obs_s := 0.0; var com_resp := 0; var atrasos: Array = []
	for x in expo_l:
		obs_s += x.obs
		if x.atraso >= 0.0:
			com_resp += 1; atrasos.append(x.atraso)
	print("DIAG (c) levantadas de defensor para atirar: ", expo_l.size(), "; azuis com visão em média: ", snappedf(obs_s / maxf(1.0, expo_l.size()), 0.01), "; algum azul atirou nele em 2 s: ", snappedf(100.0 * com_resp / maxf(1.0, expo_l.size()), 0.1), "%; atraso médio (s) quando houve: ", _med_f(atrasos))
	print("DIAG (e) tiros às cegas [atac, def] ", cegas, " mirados ", mirados, " tiros de vigia ", vig, "; pontos de supressão conhecidos por esquadrão que prende (média por segundo): ", snappedf(float(ps_n) / maxf(1.0, ps_t), 0.01))
	print("DIAG (f) razão local no assalto (atacantes < 60 m / defensores < 25 m do ponto): média ", _med_f(razoes), " n=", razoes.size(), " ; >=2,5 em ", snappedf(100.0 * razoes.filter(func(x): return x >= 2.5).size() / maxf(1.0, razoes.size()), 0.1), "%")
	print("DIAG (g) sincronia de chegada (s, último - primeiro): ", _med_f(syncs), " n=", syncs.size(), " de ", n, " combates")
	print("DIAG (h) fumaça: ", fum, " (cruz_fumaca = lances cruzando área vista com fumaça; cruz_expostos = vistos sem fumaça)")
	print("DIAG (i) salva: ", salva)
	print("DIAG (d) distância das mortes de azuis do esquadrão que prende (m): média ", _med_f(dist_prender), " n=", dist_prender.size())
	var ks := mortes.keys()
	ks.sort_custom(func(a, b): return mortes[a] > mortes[b])
	for k in ks.slice(0, 12): print("DIAG morte azul: ", k, " -> ", mortes[k])
	quit()
func _med(l: Array) -> String:
	if l.is_empty(): return "-"
	var s := 0.0
	for v in l: s += v
	return "%d (n=%d)" % [int(s / l.size()), l.size()]

func _med_f(l: Array) -> String:
	if l.is_empty(): return "-"
	var s := 0.0
	for v in l: s += v
	return str(snappedf(s / l.size(), 0.01))
