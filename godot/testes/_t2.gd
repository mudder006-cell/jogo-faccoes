extends SceneTree
func _init():
	var Mundo = preload("res://sim/mundo.gd")
	var m = Mundo.new(5, 1)
	m.gravar_eventos = false
	m.ordem_do_jogador(Mundo.OBJ_PADRAO)
	var t0 = Time.get_ticks_msec()
	var n = 0
	while m.fim == "" and n < 4800:
		m.passo(); n += 1
		if n % 200 == 0:
			var az = m.amigos_vivos(0).size(); var vm = m.amigos_vivos(1).size()
			print("t=", int(m.t), " az=", az, " vm=", vm, " fase=", m.lider_azul.plano.fase)
	print("fim ", m.fim, " t=", m.t, " ms=", Time.get_ticks_msec()-t0, " stats=", m.stats.baixas, " cob=", m.porcentagem_cobertura(0), m.porcentagem_cobertura(1))
	print(m.lider_azul.diario)
	quit()
