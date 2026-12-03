extends SceneTree
func _init():
	var Mundo = preload("res://sim/mundo.gd")
	var m = Mundo.new(201, 5010)
	m.gravar_eventos = false
	m.ordem_do_jogador(Mundo.OBJ_PADRAO)
	var n = 0
	while m.fim == "" and n < 1500:
		m.passo(); n += 1
	var e = m.esquadroes[1]
	print("t=", m.t, " ordem ", e.ordem.get("tipo"), " alvo ", e.ordem.get("alvo"))
	for s in e.soldados:
		print(s.nome, " vivo=", s.vivo, " pos=", s.pos, " ordem=", s.ordem.get("tipo"), " pos_ord=", s.ordem.get("pos"), " cam=", s.caminho.size(), " sup=", s.sup, " moral=", s.moral, " ferido=", s.ferido)
	for id in e.conhecidos:
		print("conhecido ", id, e.conhecidos[id], " vivo ", m.soldados[id].vivo)
	quit()
