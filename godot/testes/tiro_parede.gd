extends SceneTree
# Caso: atirador e alvo com uma parede entre eles. Nenhum tiro pode ferir o alvo.
const Mundo = preload("res://sim/mundo.gd")
func _init() -> void:
	var m = Mundo.new(100, 1)
	m.gravar_eventos = false
	# acha uma parede de casa com chão livre dos dois lados (linha em x)
	var achou := false
	var a_pos := Vector2.ZERO
	var b_pos := Vector2.ZERO
	for ed in m.mapa.edificios:
		var r: Rect2i = ed.rect
		var y: int = r.position.y + r.size.y / 2
		var xa: int = r.position.x - 3
		var xb: int = r.position.x + r.size.x + 2
		if m.mapa.anda(Vector2i(xa, y)) and m.mapa.anda(Vector2i(xb, y)) and m.mapa.tipo_em(Vector2i(r.position.x, y)) == 2 and m.mapa.tipo_em(Vector2i(r.position.x + r.size.x - 1, y)) == 2:
			a_pos = m.mapa.centro(Vector2i(xa, y)); b_pos = m.mapa.centro(Vector2i(xb, y)); achou = true; break
	var atirador = m.soldados[0]
	var alvo = m.soldados[20]
	atirador.pos = a_pos; alvo.pos = b_pos
	alvo.postura = 0
	var cel_a: Vector2i = m.mapa.cel(a_pos)
	var cel_b: Vector2i = m.mapa.cel(b_pos)
	var ok := achou
	for mat in [[4, "concreto"], [3, "tijolo duplo"], [1, "madeira"]]:
		var m2 = Mundo.new(100, 1)
		m2.gravar_eventos = false
		var at = m2.soldados[0]; var al = m2.soldados[20]
		at.pos = a_pos; al.pos = b_pos; al.postura = 0; at.andar = 0; al.andar = 0
		# todas as células de parede entre eles recebem o material
		for x in range(cel_a.x, cel_b.x + 1):
			var i: int = cel_a.y * m2.mapa.n + x
			if m2.mapa.tipo[i] in [2, 5, 4]:
				m2.mapa.mat_cel[i] = mat[0]; m2.mapa.res_cel[i] = m2.mapa.res_inicial(mat[0])
		var feridas := 0
		var primeiros := 0     # acertos nos 30 primeiros tiros (parede ainda inteira)
		var abriu_em := -1
		for k in 300:
			al.vida = 100.0; al.ferido = false; al.vivo = true
			at.municao = 30
			m2.dispara(at, al, al.pos)
			if al.vida < 100.0:
				feridas += 1
				if k < 30: primeiros += 1
			if abriu_em < 0 and m2.mapa.tipo[cel_a.y * m2.mapa.n + cel_a.x + 3] == 9 and false: abriu_em = k
		print("TESTE parede de ", mat[1], ": 300 tiros, acertos ", feridas, " (30 primeiros: ", primeiros, ")")
		# esperado: concreto nenhum em 300; tijolo duplo nenhum nos 30 primeiros e alguns depois de desgastar (cai com ~190 balas); madeira já passa nos 30 primeiros
		if mat[0] == 4 and feridas > 0: ok = false
		if mat[0] == 3 and (primeiros > 0 or feridas == 0): ok = false
		if mat[0] == 1 and primeiros < 8: ok = false
	print("TESTE parede: ", "OK" if ok else "FALHOU")
	quit()
