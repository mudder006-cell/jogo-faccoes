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
	quit()
func _med(l: Array) -> String:
	if l.is_empty(): return "-"
	var s := 0.0
	for v in l: s += v
	return "%d (n=%d)" % [int(s / l.size()), l.size()]
