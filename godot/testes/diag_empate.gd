extends SceneTree
const Mundo = preload("res://sim/mundo.gd")
func _init() -> void:
	var i := 4
	for a in OS.get_cmdline_user_args():
		if a.begins_with("i="): i = int(a.substr(2))
	var m = Mundo.new(100 + i % 6, 1000 + i, null, null, {"esq_atacante": 4, "esq_defensor": 2, "plano": "lider"})
	m.gravar_eventos = false
	m.ordem_do_jogador(m.objetivo_padrao())
	var prox := 100.0
	while m.fim == "":
		m.passo()
		if m.t >= prox:
			prox += 100.0
			var s := "t=%d fase=%d" % [m.t, m.lider_atac.plano.get("fase", 0)]
			for e in m.esquadroes:
				var vivos := 0; var c := Vector2.ZERO; var mun := 0.0
				for so in e.soldados:
					if so.vivo: vivos += 1; c += so.pos
				if vivos > 0: c /= vivos
				s += "\n   [%d] %s %s vivos=%d f=%.1f pos=(%d,%d) em_pos=%s txt=%s disp=%.0fs" % [e.lado, e.nome, e.papel, vivos, e.forca(), c.x, c.y, e.em_posicao, e.texto, m.t - e.disparou_t]
			print(s)
			if m.t >= 800.0 and m.t < 900.0:
				for e in m.esquadroes:
					for so in e.soldados:
						if so.vivo and not so.ferido: print("     ", e.nome, " s", so.id, so.papel, " pos=", so.pos, " sup=%.2f post=%d acao=%s ordem=%s cam=%d mun=%d/%d cp=%d vistos=%d" % [so.sup, so.postura, so.acao, so.ordem.get("tipo", ""), so.caminho.size(), so.municao, so.pentes, so.cp, so.vistos.size()])
					print("  ", e.nome, " ordem=", e.ordem.get("tipo", ""), " alvo=", e.ordem.get("alvo", null))

	print("FIM ", m.fim, " t=", m.t, " baixas ", m.stats.baixas)
	quit()
