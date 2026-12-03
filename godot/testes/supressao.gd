extends SceneTree
# Caso: metralhadora atirando às cegas na janela onde há um defensor. Mede supressão do defensor.
const Mundo = preload("res://sim/mundo.gd")
func _init() -> void:
	var m = Mundo.new(100, 1)
	m.gravar_eventos = false
	var mp = m.mapa
	var ok_cp := -1
	for i in mp.covers.size():
		var cp = mp.covers[i]
		if cp.tipo == "janela" and cp.get("andar", 0) == 0 and absf(cp.dir.x) == 1.0:
			var f := Vector2i(cp.c.x + int(cp.dir.x) * 30, cp.c.y)
			if mp.anda(f) and mp.raio3(mp.centro(f), 1.5, cp.pos, 1.0) >= 1.0:
				ok_cp = i; break
	var cp = mp.covers[ok_cp]
	var def = m.soldados[20]; var mg = m.soldados[2]; mg.arma = "metralhadora"
	def.pos = cp.pos; def.andar = 0; def.postura = 1
	mg.pos = mp.centro(Vector2i(cp.c.x + int(cp.dir.x) * 30, cp.c.y)); mg.andar = 0; mg.postura = 1
	for k in m.soldados.size():
		if k != 20 and k != 2: m.soldados[k].vivo = false
	var dist = mg.pos.distance_to(def.pos)
	var acima := 0; var n := 0; var smax := 0.0
	for passo in 240:   # 60 s
		m.t += 0.25
		def.sup = maxf(0.0, def.sup - K_DEC() * 0.25)
		if passo % 1 == 0 and mg.municao > 0 and fmod(m.t, 0.3) < 0.25:
			m.dispara(mg, null, def.pos)
		if mg.municao <= 0: mg.municao = 100
		n += 1
		if def.sup > 0.5: acima += 1
		smax = maxf(smax, def.sup)
	print("SUPRESSAO distância ", snappedf(dist, 0.1), " m: MG às cegas na janela por 60 s mantém sup>0,5 em ", snappedf(100.0 * acima / n, 0.1), "% do tempo; sup máx ", snappedf(smax, 0.01), "; vida do defensor ", def.vida)
	quit()
func K_DEC() -> float:
	return preload("res://sim/constantes.gd").SUP_DECAI
