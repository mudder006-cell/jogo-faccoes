extends SceneTree
# Altura: de cima se vê atrás de muro baixo; muro alto/prédio bloqueiam; janelas de andares diferentes.
const Mundo = preload("res://sim/mundo.gd")
func _init() -> void:
	var m = Mundo.new(100, 1)
	var mp = m.mapa
	var ok := true
	# achar um trecho de muro baixo em x com chão livre dos dois lados a 3 e 4 células
	var ach := false
	for y in range(10, 190):
		for x in range(10, 190):
			if mp.tipo[y * mp.n + x] == 6 and mp.anda(Vector2i(x - 4, y)) and mp.anda(Vector2i(x + 4, y)) and mp.anda(Vector2i(x - 1, y)) and mp.anda(Vector2i(x + 1, y)) and mp.tipo[y * mp.n + x - 1] != 6:
				var tiro_baixo = mp.raio3(mp.centro(Vector2i(x - 4, y)), 1.5, mp.centro(Vector2i(x + 1, y)), 0.5)
				var tiro_alto = mp.raio3(mp.centro(Vector2i(x - 4, y)), 10.0, mp.centro(Vector2i(x + 1, y)), 0.5)
				var tiro_peito = mp.raio3(mp.centro(Vector2i(x - 4, y)), 1.5, mp.centro(Vector2i(x + 1, y)), 1.6)
				print("TESTE muro baixo (1,2 m): olho 1,5 m -> alvo deitado atrás: t=", snappedf(tiro_baixo, 0.01), " (bloqueado se <1); de uma janela alta (10 m): t=", snappedf(tiro_alto, 0.01), "; alvo de pé (cabeça 1,6): t=", snappedf(tiro_peito, 0.01))
				if not (tiro_baixo < 1.0 and tiro_alto >= 1.0 and tiro_peito >= 1.0): ok = false
				ach = true
				break
		if ach: break
	# prédio alto bloqueia mesmo de cima do térreo; por cima do telhado passa
	for ed in mp.edificios:
		if ed.andares >= 2:
			var r: Rect2i = ed.rect
			var y: int = r.position.y + r.size.y / 2
			var xa: int = r.position.x - 3
			var xb: int = r.position.x + r.size.x + 2
			if mp.anda(Vector2i(xa, y)) and mp.anda(Vector2i(xb, y)) and mp.tipo_em(Vector2i(r.position.x, y)) == 2 and mp.tipo_em(Vector2i(r.position.x + r.size.x - 1, y)) == 2:
				var a = mp.centro(Vector2i(xa, y)); var b = mp.centro(Vector2i(xb, y))
				var t_terreo = mp.raio3(a, 1.5, b, 1.0)
				var t_cima = mp.raio3(a, ed.andares * 3.2 + 6.0, b, ed.andares * 3.2 + 1.0)
				print("TESTE prédio de ", ed.andares, " andares entre eles: do chão t=", snappedf(t_terreo, 0.01), "; de uma posição bem acima t=", snappedf(t_cima, 0.01))
				if not (t_terreo < 1.0): ok = false
				break
	print("TESTE altura: ", "OK" if ok else "FALHOU")
	quit()
