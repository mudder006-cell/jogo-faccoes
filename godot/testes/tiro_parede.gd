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
	var feridas := 0
	for i in 300:
		alvo.vida = 100.0; alvo.ferido = false; alvo.vivo = true
		atirador.municao = 30
		m.dispara(atirador, alvo, alvo.pos)
		if alvo.vida < 100.0: feridas += 1
	print("TESTE parede entre eles: achou=", achou, " tiros=300 acertos=", feridas, " -> ", "OK" if achou and feridas == 0 else "FALHOU")
	quit()
