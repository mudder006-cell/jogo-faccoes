extends SceneTree
func _init():
	var Mundo = preload("res://sim/mundo.gd")
	var cat = {}
	for sm in [100, 101, 102, 103]:
		var m = Mundo.new(sm, 1000 + sm)
		m.gravar_eventos = false
		m.ordem_do_jogador(Mundo.OBJ_PADRAO)
		var n = 0
		while m.fim == "" and n < 4800:
			m.passo(); n += 1
			for s in m.soldados:
				if s.vivo and s.lado == 0 and s.sup > 0.25:
					var c = m.mapa.cel(s.pos)
					var tem = m.mapa.cover_em.has(c.y * m.mapa.n + c.x)
					var prot = m.protegido(s, s.tiro_de) if m.t - s.tiro_de_t < 6.0 else false
					if prot: continue
					var k = ("movendo" if s.movendo else "parado") + ("/celula_cobertura" if tem else "/sem_cobertura") + ("/assalto" if s.ordem.get("assalto", false) else "")
					k += "/ferido" if s.ferido else ""
					cat[k] = cat.get(k, 0) + 1
	print(cat)
	quit()
