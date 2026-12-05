extends SceneTree
# Teste principal: as mesmas forças e sementes, com o plano do líder e SEM plano (só avançar direto ao quarteirão).
# Uso: ... --script res://testes/plano_vs_sem.gd -- n=30 at=4 df=2 saida=res://testes/relatorios/plano_vs_sem.json
const Mundo = preload("res://sim/mundo.gd")
func _med(l: Array) -> float:
	if l.is_empty(): return 0.0
	var s := 0.0
	for v in l: s += v
	return s / l.size()
func _init() -> void:
	var n := 30; var at := 4; var df := 2; var ini := 0; var ex := true; var atk := 0
	var saida := "res://testes/relatorios/plano_vs_sem.json"
	var modos := ["lider", "nenhum"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("n="): n = int(a.substr(2))
		if a.begins_with("ini="): ini = int(a.substr(4))
		if a == "ex=0": ex = false
		if a.begins_with("atacante="): atk = int(a.substr(9))      # 1 = espelho: o vermelho ataca
		if a.begins_with("at="): at = int(a.substr(3))
		if a.begins_with("df="): df = int(a.substr(3))
		if a.begins_with("saida="): saida = a.substr(6)
		if a == "modos=lider": modos = ["lider"]
		if a == "modos=nenhum": modos = ["nenhum"]
	var res := {}
	for modo in modos:
		var vit := 0; var emp := 0
		var b_at: Array = []; var b_df: Array = []; var dur: Array = []; var ms: Array = []; var razoes: Array = []
		var ass := 0; var coord := 0; var lista: Array = []
		var fase_t := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]; var entradas := [0, 0, 0, 0, 0, 0]
		var motivos := {}; var flanco := {"iniciados": 0, "chegaram": 0, "baixas": 0, "perdidos": 0}
		var supm := {"cegas": [0, 0], "ticks": [0, 0, 0], "tiros": [0, 0], "acertos": [0, 0]}; var mortes := {}; var mortes_total := 0; var feridos_prender := 0
		for i2 in n:
			var i := ini + i2
			var m = Mundo.new(100 + i % 6, 1000 + i, null, null, {"esq_atacante": at, "esq_defensor": df, "plano": modo, "exercicios": ex, "atacante": atk})
			m.gravar_eventos = false
			m.ordem_do_jogador(m.objetivo_padrao())
			var t0 := Time.get_ticks_usec()
			while m.fim == "": m.passo()
			ms.append((Time.get_ticks_usec() - t0) / 1000.0 / maxf(1.0, m.stats.ticks))
			if m.fim == m.nome_lado(m.atacante): vit += 1; dur.append(m.t)
			elif m.fim == "empate": emp += 1
			else: dur.append(m.t)
			lista.append([1 if m.fim == m.nome_lado(m.atacante) else (2 if m.fim == "empate" else 0), m.stats.baixas[m.atacante], m.stats.baixas[1 - m.atacante], m.stats.assaltos, m.stats.assaltos_coord, snappedf(m.t, 1.0)])
			b_at.append(m.stats.baixas[m.atacante]); b_df.append(m.stats.baixas[1 - m.atacante])
			razoes.append_array(m.stats.razoes)
			ass += m.stats.assaltos; coord += m.stats.assaltos_coord
			for f in 6: fase_t[f] += m.stats.fase_t[f]; entradas[f] += m.stats.entradas[f]
			for k in m.stats.assalto_motivos: motivos[k] = motivos.get(k, 0) + m.stats.assalto_motivos[k]
			for k in flanco: flanco[k] += m.stats.flanco[k]
			for j in 2: supm.cegas[j] += m.stats.supm.cegas[j]
			for j in 3: supm.ticks[j] += m.stats.supm.ticks[j]
			for j in 2:
				supm.tiros[j] += m.stats.supm.tiros[j]
				supm.acertos[j] += m.stats.supm.acertos[j]
			for mo in m.stats.mortes:
				if mo.lado != m.atacante: continue
				mortes_total += 1
				var k2 := "fase %d (%s) %s" % [mo.fase, ["aproximar", "prender", "flanquear", "assaltar", "consolidar", "retirada"][clampi(mo.fase, 0, 5)], mo.papel]
				mortes[k2] = mortes.get(k2, 0) + 1
		res[modo] = {"combates": n, "vitoria_atacante_%": snappedf(100.0 * vit / n, 0.1), "vitorias": vit, "empates": emp, "baixas_atacante_media": snappedf(_med(b_at), 0.01), "baixas_defensor_media": snappedf(_med(b_df), 0.01),
			"duracao_media_s": snappedf(_med(dur), 1.0), "assaltos": ass, "assaltos_coordenados_%": (snappedf(100.0 * coord / maxf(1.0, ass), 0.1) if modo == "lider" else "não se aplica"), "razao_local": snappedf(_med(razoes), 0.01), "ms_por_passo": snappedf(_med(ms), 0.01),
			"tempo_por_fase_s_por_combate": [snappedf(fase_t[0] / n, 1.0), snappedf(fase_t[1] / n, 1.0), snappedf(fase_t[2] / n, 1.0), snappedf(fase_t[3] / n, 1.0), snappedf(fase_t[4] / n, 1.0), snappedf(fase_t[5] / n, 1.0)],
			"entradas_na_fase_por_combate_[prender,flanquear,assaltar,consolidar]": [snappedf(float(entradas[1]) / n, 0.01), snappedf(float(entradas[2]) / n, 0.01), snappedf(float(entradas[3]) / n, 0.01), snappedf(float(entradas[4]) / n, 0.01)],
			"motivos_dos_assaltos": motivos, "flancos": flanco, "mortes_do_atacante_por_fase_e_papel": mortes, "mortes_do_atacante_total": mortes_total, "supressao_no_flanco_e_assalto": supm, "lista_[vit,baixas_at,baixas_df,assaltos,coord,t]": lista}
		print("MODO ", modo, ": vitória ", res[modo]["vitoria_atacante_%"], "% empates ", emp, " baixas ", res[modo].baixas_atacante_media, "/", res[modo].baixas_defensor_media, " dur ", res[modo].duracao_media_s, " coord ", res[modo]["assaltos_coordenados_%"], "% (", ass, ") razão ", res[modo].razao_local, " ms ", res[modo].ms_por_passo)
		if modo == "lider":
			print("  tempo por fase (s/combate): ", res[modo].tempo_por_fase_s_por_combate)
			print("  entradas por combate [prender, flanquear, assaltar, consolidar]: ", res[modo]["entradas_na_fase_por_combate_[prender,flanquear,assaltar,consolidar]"])
			print("  motivos dos assaltos: ", motivos)
			print("  flancos: ", flanco)
			var ks := mortes.keys()
			ks.sort_custom(func(a, b): return mortes[a] > mortes[b])
			for k in ks.slice(0, 8): print("  mortes: ", k, " = ", mortes[k], " (", snappedf(100.0 * mortes[k] / maxf(1.0, mortes_total), 0.1), "%)")
	var f := FileAccess.open(saida, FileAccess.WRITE)
	f.store_string(JSON.stringify(res, "  "))
	f.close()
	quit()
