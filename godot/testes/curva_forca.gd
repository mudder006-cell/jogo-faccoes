extends SceneTree
# Curva de força: atacante vence quanto, conforme a razão de efetivos? Mesmas sementes em todas as linhas.
# Uso: godot --headless --path godot/ --script res://testes/curva_forca.gd -- n=20
const Mundo = preload("res://sim/mundo.gd")
const LINHAS := [[3, 2, 0, "18 x 12"], [4, 2, 0, "24 x 12"], [5, 2, 0, "30 x 12"], [6, 2, 0, "36 x 12"], [3, 1, 0, "18 x 6"], [2, 1, 0, "12 x 6"], [3, 2, 1, "18 x 12 (espelho: vermelho ataca)"]]

func _media(l: Array) -> float:
	if l.is_empty(): return 0.0
	var s := 0.0
	for v in l: s += v
	return s / l.size()

func _init() -> void:
	var n := 20
	var so := -1
	var arq := "res://testes/relatorios/curva_forca.json"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("n="): n = int(a.substr(2))
		if a.begins_with("linha="): so = int(a.substr(6))
		if a.begins_with("saida="): arq = a.substr(6)
	var saida := []
	for li in LINHAS.size():
		if so >= 0 and li != so: continue
		var ln = LINHAS[li]
		var vit := 0; var emp := 0
		var b_at: Array = []; var b_df: Array = []; var dur: Array = []; var razoes: Array = []; var ms: Array = []
		var ass := 0; var coord := 0
		for i in n:
			var m = Mundo.new(100 + i % 6, 1000 + i, null, null, {"atacante": ln[2], "esq_atacante": ln[0], "esq_defensor": ln[1]})
			m.gravar_eventos = false
			m.ordem_do_jogador(m.objetivo_padrao())
			var t0 := Time.get_ticks_usec()
			while m.fim == "": m.passo()
			ms.append((Time.get_ticks_usec() - t0) / 1000.0 / maxf(1.0, m.stats.ticks))
			var at: int = m.atacante
			if m.fim == m.nome_lado(at): vit += 1
			elif m.fim == "empate": emp += 1
			else: dur.append(m.t)
			if m.fim == m.nome_lado(at): dur.append(m.t)
			b_at.append(m.stats.baixas[at]); b_df.append(m.stats.baixas[1 - at])
			razoes.append_array(m.stats.razoes)
			ass += m.stats.assaltos; coord += m.stats.assaltos_coord
		# duração: só combates que terminaram (sem empates)
		var l := {"linha": ln[3], "atacantes": ln[0] * 6, "defensores": ln[1] * 6, "atacante_lado": "azul" if ln[2] == 0 else "vermelho", "combates": n,
			"vitoria_atacante_%": snappedf(100.0 * vit / n, 0.1), "vitorias": vit, "empates": emp, "baixas_atacante_media": snappedf(_media(b_at), 0.01), "baixas_defensor_media": snappedf(_media(b_df), 0.01),
			"duracao_media_s_sem_empates": snappedf(_media(dur), 1.0), "assaltos": ass, "assaltos_coordenados_%": snappedf(100.0 * coord / maxf(1.0, ass), 0.1),
			"razao_local_assalto_media": snappedf(_media(razoes), 0.01), "n_assaltos_medidos": razoes.size(), "ms_por_passo": snappedf(_media(ms), 0.01)}
		saida.append(l)
		print("LINHA %s: vitória %.0f%% (%d/%d), empates %d, baixas atac %.1f def %.1f, duração %ds, coord %.0f%% (%d assaltos), razão %.2f, %.2f ms/passo" % [l.linha, l["vitoria_atacante_%"], vit, n, emp, l.baixas_atacante_media, l.baixas_defensor_media, int(l.duracao_media_s_sem_empates), l["assaltos_coordenados_%"], ass, l.razao_local_assalto_media, l.ms_por_passo])
		var f := FileAccess.open(arq, FileAccess.WRITE)
		f.store_string(JSON.stringify({"combates_por_linha": n, "sementes": "mapa 100 + i%6, combate 1000 + i, mesmas em todas as linhas", "linhas": saida}, "  "))
		f.close()
	quit()
