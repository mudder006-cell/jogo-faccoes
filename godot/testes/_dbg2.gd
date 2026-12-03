extends SceneTree
func _init():
	var Mundo = preload("res://sim/mundo.gd")
	var m = Mundo.new(100, 1000)
	m.ordem_do_jogador(Mundo.OBJ_PADRAO)
	var n = 0
	var vistos = {}
	while m.fim == "" and n < 480:
		m.passo(); n += 1
		for s in m.soldados:
			if not s.vivo and s.lado == 0 and not vistos.has(s.id):
				vistos[s.id] = true
				var k = m.soldados[s.ultimo_agressor]
				print("t=%d morreu %s esq%d ordem=%s mov=%s correndo=%s postura=%d prot=%.2f sup=%.2f | matador %s esq%d d=%.0f postura=%d prot=%.2f cp=%s" % [int(m.t), s.papel, s.esq, s.ordem.get("tipo","?"), s.movendo, s.correndo, s.postura, m.mult_protecao(s, k.pos), s.sup, k.papel, k.esq, s.pos.distance_to(k.pos), k.postura, m.mult_protecao(k, s.pos), k.cp])
		m.eventos.clear()
	quit()
