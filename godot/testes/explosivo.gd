extends SceneTree
# RPG contra parede: gasta resistência, abre buraco, muda caminho/vista; granada gasta 1/5.
const Mundo = preload("res://sim/mundo.gd")
func _init() -> void:
	var ok := true
	for caso in [["tijolo duplo", 3, true], ["madeira", 1, true], ["concreto", 4, true], ["tijolo duplo, granada", 3, false]]:
		var m = Mundo.new(100, 1)
		m.gravar_eventos = false
		var mp = m.mapa
		var feito := false
		for ed in mp.edificios:
			var r: Rect2i = ed.rect
			var y: int = r.position.y + r.size.y / 2
			var xa: int = r.position.x - 6
			var xb: int = r.position.x + 1
			var cw := Vector2i(r.position.x, y)
			if mp.anda(Vector2i(xa, y)) and mp.anda(Vector2i(xb, y)) and mp.tipo_em(cw) == 2:
				var i: int = cw.y * mp.n + cw.x
				mp.mat_cel[i] = caso[1]; mp.res_cel[i] = mp.res_inicial(caso[1])
				var at = m.soldados[5]; var alvo = m.soldados[20]
				at.pos = mp.centro(Vector2i(xa, y)); alvo.pos = mp.centro(Vector2i(xb, y))
				at.foguetes = 50; at.granadas = 50; at.andar = 0; alvo.andar = 0
				var antes_vista: bool = m.ve(at, alvo)
				var n := 0
				var dano_antes := 0.0
				var tipo_ini: int = mp.tipo[i]
				while mp.tipo[i] != 9 and n < 60:
					alvo.vida = 100.0; alvo.ferido = false; alvo.vivo = true
					m.lanca_explosivo(at, alvo.pos, caso[2])
					if n == 0: dano_antes = 100.0 - alvo.vida
					n += 1
				alvo.vida = 100.0; alvo.vivo = true
				var depois_vista: bool = m.ve(at, alvo)
				var andavel: bool = mp.anda(cw) and not mp.astar.is_point_solid(cw)
				m.lanca_explosivo(at, alvo.pos, caso[2])
				print("TESTE ", caso[0], ": buraco após ", n, " disparos; dano no 1º disparo (parede intacta) ", snappedf(dano_antes, 0.1), "; após o buraco ", snappedf(100.0 - alvo.vida, 0.1), "; vê através? antes ", antes_vista, " depois ", depois_vista, "; célula andável/A* livre: ", andavel, "; versão do mapa ", mp.versao)
				if mp.tipo[i] == 9 and not (depois_vista and andavel): ok = false
				feito = true
				break
		if not feito: ok = false
	print("TESTE explosivo: ", "OK" if ok else "FALHOU")
	quit()
