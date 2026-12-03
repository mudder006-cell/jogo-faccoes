extends SceneTree
func _init():
	var Mundo = preload("res://sim/mundo.gd")
	var a = OS.get_cmdline_user_args()
	var m = Mundo.new(int(a[0]), int(a[1]))
	m.gravar_eventos = false
	m.ordem_do_jogador(Mundo.OBJ_PADRAO)
	var n = 0
	var passo = int(a[2]) if a.size() > 2 else 240
	while m.fim == "" and n < 4800:
		m.passo(); n += 1
		if n % passo == 0:
			var l = "t=%d " % int(m.t)
			for e in m.esquadroes:
				var c = e.centro()
				l += "|%s %d %s(%d,%d)%s%s" % [e.nome, e.vivos().size(), e.ordem.get("tipo","-").substr(0,4), c.x, c.y, "P" if e.em_posicao else "", "R" if m.t<e.recuo_ate else ""]
			print(l)
	print("fim ", m.fim, " baixas ", m.stats.baixas)
	for l in m.lider_azul.diario: print(l)
	quit()
