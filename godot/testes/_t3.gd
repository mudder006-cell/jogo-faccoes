extends SceneTree
func _init():
	var Mundo = preload("res://sim/mundo.gd")
	var m = Mundo.new(5, 1)
	m.ordem_do_jogador(Mundo.OBJ_PADRAO)
	var n = 0
	var acertos=[0,0]; var mortes=0
	while m.fim == "" and n < 4800:
		m.passo(); n += 1
		for ev in m.eventos:
			if ev.t=="acerto": acertos[ev.lado]+=1
		m.eventos.clear()
		if n % 80 == 0:
			var l = "t=%d " % int(m.t)
			for e in m.esquadroes:
				var c = e.centro()
				l += " | %s %d/%d %s (%d,%d) sup%.1f %s" % [e.nome, e.vivos().size(), e.efetivo_inicial, e.ordem.get("tipo","-"), c.x, c.y, e.sob_fogo, "P" if e.em_posicao else ""]
			print(l)
	print("tiros ", m.stats.tiros, " acertos(em lado)", acertos, " baixas ", m.stats.baixas)
	quit()
