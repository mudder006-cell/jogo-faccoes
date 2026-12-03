extends RefCounted
# Memória de lições do líder, por lugar (células de ~10 m). Sobrevive entre rodadas no mesmo mapa.
const K = preload("res://sim/constantes.gd")

var m: int = int(K.N * K.CELULA / K.MEM_CEL)
var perigo := PackedFloat32Array()      # onde perdemos gente
var tiro_de := PackedFloat32Array()     # de onde veio o tiro que matou/feriu
var flanco_ok := PackedFloat32Array()   # rota de flanco que deu certo
var flanco_mal := PackedFloat32Array()  # rota de flanco que deu errado
var lembretes: Array = []               # frases em português para o painel

func _init() -> void:
	for a in [perigo, tiro_de, flanco_ok, flanco_mal]:
		a.resize(m * m)
		a.fill(0.0)

func _i(p: Vector2) -> int:
	return clampi(int(p.y / K.MEM_CEL), 0, m - 1) * m + clampi(int(p.x / K.MEM_CEL), 0, m - 1)

func _soma(a: PackedFloat32Array, p: Vector2, v: float, espalha: float = 0.5) -> void:
	var cx := clampi(int(p.x / K.MEM_CEL), 0, m - 1)
	var cy := clampi(int(p.y / K.MEM_CEL), 0, m - 1)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var x := cx + dx
			var y := cy + dy
			if x < 0 or y < 0 or x >= m or y >= m: continue
			a[y * m + x] += v * (1.0 if (dx == 0 and dy == 0) else espalha)

func baixa(onde: Vector2, origem_tiro: Vector2, ferido: bool) -> void:
	var v := 0.35 if ferido else 1.0
	_soma(perigo, onde, v)
	_soma(tiro_de, origem_tiro, v, 0.3)

func flanco(rota: Array, bom: bool) -> void:
	var a := flanco_ok if bom else flanco_mal
	for p in rota:
		_soma(a, p, 1.0, 0.3)

func perigo_em(p: Vector2) -> float:
	return perigo[_i(p)]

func tiro_em(p: Vector2) -> float:
	return tiro_de[_i(p)]

func flanco_ok_em(p: Vector2) -> float:
	return flanco_ok[_i(p)] - flanco_mal[_i(p)]

func tempo_passa() -> void:
	for a in [perigo, tiro_de, flanco_ok, flanco_mal]:
		for i in a.size():
			if a[i] > 0.0: a[i] *= K.MEM_DECAI_SEG

func fim_de_rodada() -> void:
	for a in [perigo, tiro_de, flanco_ok, flanco_mal]:
		for i in a.size():
			a[i] *= K.MEM_DECAI_RODADA

# células mais perigosas (centros em metros), para o painel e para as métricas
func pontos_quentes(quantos: int, minimo: float = 1.0) -> Array:
	var l: Array = []
	for i in perigo.size():
		if perigo[i] >= minimo:
			l.append([perigo[i], i])
	l.sort_custom(func(a, b): return a[0] > b[0])
	var r: Array = []
	for k in mini(quantos, l.size()):
		var i: int = l[k][1]
		r.append(Vector2((i % m + 0.5) * K.MEM_CEL, (i / m + 0.5) * K.MEM_CEL))
	return r

# melhor "tiro_de" perto de um centro (para pressentir onde o inimigo está)
func melhor_origem_perto(c: Vector2, raio: float) -> Dictionary:
	var melhor := 0.0
	var pos := Vector2.ZERO
	for i in tiro_de.size():
		if tiro_de[i] > melhor:
			var p := Vector2((i % m + 0.5) * K.MEM_CEL, (i / m + 0.5) * K.MEM_CEL)
			if p.distance_to(c) <= raio:
				melhor = tiro_de[i]; pos = p
	return {"forca": melhor, "pos": pos}
