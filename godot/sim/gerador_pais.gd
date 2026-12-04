extends RefCounted
# Gerador do país (etapa 1 do mapa definitivo). Mesma semente = mesmo país.
# Aqui fica só o RESUMO (barato, sempre na memória): terreno, rio, estradas, tipo de bairro por quarteirão
# de 50 m (macro), grafo de pedaços para caminho longo. Os dados completos (prédios, andares, janelas,
# cobertura, grade A*) são gerados por sim/pedaco.gd, um pedaço de 500 m por vez, só onde há tropa/câmera.
#
# ESCOLHA DE PRECISÃO (registrada): posição global = (pedaço inteiro Vector2i, posição local Vector2 em metros
# dentro do pedaço, 0..500). Todo cálculo de combate e de tela usa a posição LOCAL (no máximo 500 m, erro de
# float32 ~0,00003 m). A conta em coordenada global usa float de 64 bits do GDScript (x, y soltos, nunca
# Vector2). Na tela, os nós 3D ficam relativos a uma "origem flutuante" (pedaço mais perto da câmera).
# Tudo é função da semente e de coordenadas inteiras: não depende da ordem em que os pedaços são gerados.
const K = preload("res://sim/constantes.gd")

const PED := 500.0           # metros por pedaço
const PED_CEL := 250         # células de 2 m por lado do pedaço
const MACRO_CEL := 25        # célula de bairro (quarteirão): 25 células = 50 m
const MACRO_M := 50.0
const MACRO_N := 10          # macros por lado do pedaço

const B_NADA := 0
const B_VELHA := 1
const B_NOVO := 2
const B_INDUSTRIAL := 3
const B_PERIFERIA := 4
const B_VILA := 5
const B_RUINA := 6
const NOMES_BAIRRO := ["campo", "cidade velha", "bairro novo", "industrial", "periferia", "vila", "ruínas"]

const T_DESERTO := 0
const T_MORRO := 1
const T_ROCA := 2
const T_MARGEM := 3
const T_AGUA := 4
const T_URBANO := 5
const NOMES_TERRENO := ["deserto", "morro", "roça irrigada", "margem do rio", "rio", "urbano"]

const F_ESTRADA := 1
const F_RIO := 2
const F_ROCA := 4
const F_MORRO := 8

const SOLO_AREIA := 0
const SOLO_TERRA := 1
const SOLO_ROCHA := 2
const SOLO_CAMPO := 3
const SOLO_MARGEM := 4
const SOLO_AGUA := 5
const SOLO_PATIO := 6
const SOLO_LEITO := 7
const SOLO_PRACA := 9
const SOLO_PONTE := 11

var semente := 0
var nc := 48                 # pedaços por lado
var tam := 24000.0           # metros por lado
var cidades: Array = []      # {x, y, raio, mesq: Vector2i (macro global), souk: Vector2i}
var vilas: Array = []        # {x, y, raio}
var morros: Array = []       # {x, y, r, h}
var rio := {}
var uadi := PackedFloat64Array()   # leito seco (polilinha) que desce para o rio, ao lado da vila
var estradas: Array = []     # {pts: PackedFloat64Array, meia: float, classe: String}
var rotatorias: Array = []   # {x, y, r}
var seg_por_ped := {}        # Vector2i -> Array de PackedFloat64Array [x0, y0, x1, y1, meia]
var rot_por_ped := {}        # Vector2i -> Array de {x, y, r}
var bairro := PackedByteArray()    # bairro dominante de cada pedaço
var terreno := PackedByteArray()   # terreno dominante
var flags := PackedByteArray()     # F_*
var macros_cache := {}       # Vector2i -> PackedByteArray(100)
var grafo: AStarGrid2D
var t_resumo_ms := 0.0

func _init(sem: int = 1, tam_ped: int = 48) -> void:
	var t0 := Time.get_ticks_usec()
	semente = sem
	nc = tam_ped
	tam = nc * PED
	_monta_features()
	_monta_estradas()
	_monta_resumo()
	_monta_grafo()
	t_resumo_ms = (Time.get_ticks_usec() - t0) / 1000.0

# ---------- ruído determinístico (inteiros, igual em qualquer máquina) ----------
static func hash3(a: int, b: int, c: int = 0) -> int:
	var h: int = ((a * 73856093) ^ (b * 19349663) ^ (c * 83492791) ^ 0x5bd1e995) & 0x7fffffffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffffffff
	h = h ^ (h >> 16)
	return h & 0x7fffffff

static func alea(a: int, b: int, c: int = 0) -> float:
	return float(hash3(a, b, c) & 0xffffff) / 16777216.0

func ruido(x: float, y: float, s: int) -> float:
	var ix := int(floor(x))
	var iy := int(floor(y))
	var fx := x - ix
	var fy := y - iy
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	var a := alea(ix, iy, s)
	var b := alea(ix + 1, iy, s)
	var c := alea(ix, iy + 1, s)
	var d := alea(ix + 1, iy + 1, s)
	return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fy)

func fbm(x: float, y: float, s: int) -> float:
	return ruido(x, y, s) * 0.55 + ruido(x * 2.1, y * 2.1, s + 1) * 0.3 + ruido(x * 4.3, y * 4.3, s + 2) * 0.15

# ---------- elementos do país ----------
func _monta_features() -> void:
	var cx := tam * 0.5
	var cy := tam * 0.5
	var gmx := int(floor(cx / MACRO_M))
	var gmy := int(floor(cy / MACRO_M))
	cidades = [{"x": cx, "y": cy, "raio": 1650.0, "mesq": Vector2i(gmx - 2, gmy - 2), "souk": Vector2i(gmx - 1, gmy - 2)}]
	vilas = [{"x": cx + 3500.0, "y": cy - 700.0, "raio": 115.0}]
	var c = cidades[0]
	rio = {"x0": c.x + 2250.0, "a1": 200.0, "l1": 1100.0, "f1": 1.3, "a2": 60.0, "l2": 420.0, "f2": 0.4, "meia": 80.0}
	var v = vilas[0]
	# leito seco (wadi): desce dos morros ao nordeste da vila, passa a oeste dela e entra no rio
	var pts := PackedFloat64Array()
	var k := 0
	for p in [[v.x + 500.0, v.y - 1500.0], [v.x + 250.0, v.y - 900.0], [v.x - 120.0, v.y - 450.0], [v.x - 330.0, v.y + 50.0],
			[v.x - 280.0, v.y + 500.0], [v.x - 700.0, v.y + 900.0], [rio_x(v.y + 1100.0), v.y + 1100.0]]:
		pts.append(p[0]); pts.append(p[1]); k += 1
	uadi = pts
	morros = [
		{"x": v.x + 900.0, "y": v.y - 1300.0, "r": 800.0, "h": 150.0},
		{"x": v.x + 2600.0, "y": v.y + 300.0, "r": 1500.0, "h": 210.0},
		{"x": c.x - 3200.0, "y": c.y - 2600.0, "r": 1400.0, "h": 180.0},
		{"x": c.x - 2600.0, "y": c.y + 3400.0, "r": 1700.0, "h": 230.0},
		{"x": c.x + 1000.0, "y": c.y + 4200.0, "r": 1100.0, "h": 120.0},
		{"x": c.x + 1500.0, "y": c.y - 4200.0, "r": 1300.0, "h": 140.0}]

func rio_x(y: float) -> float:
	return rio.x0 + rio.a1 * sin(y / rio.l1 + rio.f1) + rio.a2 * sin(y / rio.l2 + rio.f2)

func rio_meia(y: float) -> float:
	return rio.meia + 12.0 * sin(y / 700.0 + 2.0)

func _dist_seg(px: float, py: float, x0: float, y0: float, x1: float, y1: float) -> float:
	var dx := x1 - x0
	var dy := y1 - y0
	var l2 := dx * dx + dy * dy
	var t := 0.0
	if l2 > 0.0: t = clampf(((px - x0) * dx + (py - y0) * dy) / l2, 0.0, 1.0)
	var qx := x0 + t * dx - px
	var qy := y0 + t * dy - py
	return sqrt(qx * qx + qy * qy)

func dist_polilinha(px: float, py: float, pts: PackedFloat64Array) -> float:
	var d := 1e18
	var i := 0
	while i + 3 < pts.size():
		d = minf(d, _dist_seg(px, py, pts[i], pts[i + 1], pts[i + 2], pts[i + 3]))
		i += 2
	return d

func _monta_estradas() -> void:
	estradas.clear(); rotatorias.clear()
	var c = cidades[0]
	var v = vilas[0]
	# rodovia dupla vila - cidade (28 m; cruza o rio por ponte) e estradas simples de 10 m
	_estrada([[v.x, v.y], [c.x + 1900.0, c.y + 40.0], [c.x, c.y]], 14.0, "rodovia", 80.0, 1)
	_estrada([[v.x, v.y], [tam, v.y + 250.0]], 5.0, "estrada", 80.0, 2)
	_estrada([[c.x, c.y], [c.x + 120.0, 0.0]], 7.0, "estrada", 100.0, 3)
	_estrada([[c.x, c.y], [c.x - 100.0, tam]], 7.0, "estrada", 100.0, 4)
	_estrada([[c.x, c.y], [0.0, c.y - 80.0]], 7.0, "estrada", 100.0, 5)
	# mais duas pontes sobre o rio (2 a 4 por cidade grande, segundo o atlas)
	_estrada([[c.x + 600.0, c.y - 650.0], [c.x + 1700.0, c.y - 1050.0], [tam, c.y - 1250.0]], 5.0, "estrada", 80.0, 7)
	_estrada([[c.x + 600.0, c.y + 650.0], [c.x + 1700.0, c.y + 1000.0], [tam, c.y + 1300.0]], 5.0, "estrada", 80.0, 8)
	# trilha da vila para as roças
	_estrada([[v.x, v.y], [v.x - 100.0, v.y - 500.0]], 3.0, "trilha", 20.0, 6)
	# anel viário em volta da cidade velha
	var anel := PackedFloat64Array()
	for i in 65:
		var a := TAU * float(i % 64) / 64.0
		var rr: float = 1.0 + 0.04 * sin(a * 3.0 + 0.5)
		anel.append(c.x + cos(a) * 735.0 * rr); anel.append(c.y + sin(a) * 555.0 * rr)
	estradas.append({"pts": anel, "meia": 10.0, "classe": "anel"})
	# rotatória no centro e onde o anel cruza as saídas
	rotatorias.append({"x": c.x, "y": c.y, "r": 24.0})
	var radiais := estradas.slice(0, 7)
	for e in radiais:
		_cruza(anel, e.pts)

func _cruza(a: PackedFloat64Array, b: PackedFloat64Array) -> void:
	var i := 0
	while i + 3 < a.size():
		var j := 0
		while j + 3 < b.size():
			var p = _inter(a[i], a[i + 1], a[i + 2], a[i + 3], b[j], b[j + 1], b[j + 2], b[j + 3])
			if p != null: rotatorias.append({"x": p[0], "y": p[1], "r": 22.0})
			j += 2
		i += 2

func _inter(ax: float, ay: float, bx: float, by: float, cx: float, cy: float, dx: float, dy: float):
	var d := (bx - ax) * (dy - cy) - (by - ay) * (dx - cx)
	if absf(d) < 1e-9: return null
	var t := ((cx - ax) * (dy - cy) - (cy - ay) * (dx - cx)) / d
	var u := ((cx - ax) * (by - ay) - (cy - ay) * (bx - ax)) / d
	if t < 0.0 or t > 1.0 or u < 0.0 or u > 1.0: return null
	return [ax + t * (bx - ax), ay + t * (by - ay)]

# polilinha com ondulação suave (só longe da cidade); amp em metros
func _estrada(ptos: Array, meia: float, classe: String, amp: float, sid: int) -> void:
	var c = cidades[0]
	var pts := PackedFloat64Array()
	for k in range(ptos.size() - 1):
		var x0: float = ptos[k][0]
		var y0: float = ptos[k][1]
		var x1: float = ptos[k + 1][0]
		var y1: float = ptos[k + 1][1]
		var l := sqrt((x1 - x0) * (x1 - x0) + (y1 - y0) * (y1 - y0))
		var passos := maxi(1, int(l / 250.0))
		var nx := -(y1 - y0) / maxf(l, 1.0)
		var ny := (x1 - x0) / maxf(l, 1.0)
		for i in passos + (1 if k == ptos.size() - 2 else 0):
			var t := float(i) / passos
			var px := x0 + (x1 - x0) * t
			var py := y0 + (y1 - y0) * t
			var w := 0.0
			if i > 0 and not (k == ptos.size() - 2 and i == passos):
				var dc := sqrt((px - c.x) * (px - c.x) + (py - c.y) * (py - c.y))
				var f := clampf((dc - 1800.0) / 700.0, 0.0, 1.0)
				w = (ruido(px / 700.0, py / 700.0, semente + 40 + sid) - 0.5) * 2.0 * amp * f
			pts.append(px + nx * w); pts.append(py + ny * w)
	estradas.append({"pts": pts, "meia": meia, "classe": classe})

# ---------- bairros ----------
func bairro_macro(gmx: int, gmy: int) -> int:
	var px := (gmx + 0.5) * MACRO_M
	var py := (gmy + 0.5) * MACRO_M
	for v in vilas:
		var dx: float = px - v.x
		var dy: float = py - v.y
		var lim: float = v.raio + (ruido(px / 90.0, py / 90.0, semente + 31) - 0.5) * 50.0
		if dx * dx + dy * dy < lim * lim: return B_VILA
	for c in cidades:
		var dx: float = px - c.x
		var dy: float = py - c.y
		var R: float = c.raio
		if absf(dx) > R * 1.3 or absf(dy) > R * 1.3: continue
		# cidade velha: oval de 1,4 x 1,0 km com borda dura (o anel viário corre por fora dela)
		var ox := dx / 700.0
		var oy := dy / 520.0
		var dov := sqrt(ox * ox + oy * oy) + (ruido(px / 200.0, py / 200.0, semente + 15) - 0.5) * 0.08
		if dov < 1.0:
			if dov < 0.9 and ruido(px / 250.0, py / 250.0, semente + 12) > 0.9: return B_RUINA
			return B_VELHA
		var d := pow(pow(absf(dx), 3.0) + pow(absf(dy), 3.0), 1.0 / 3.0) / R
		d += (ruido(px / 600.0, py / 600.0, semente + 11) - 0.5) * 0.2
		if d > 1.08: continue
		var s := atan2(dy, dx) + (ruido(px / 500.0, py / 500.0, semente + 14) - 0.5) * 0.9
		# industrial na borda, ao longo da rodovia (leste); periferia ao sul e na franja; o resto é bairro novo
		if s > -0.6 and s < 0.9 and d > 0.5: return B_INDUSTRIAL
		if s >= 0.9 and d > 0.75: return B_PERIFERIA
		if d > 0.95:
			if ruido(px / 300.0, py / 300.0, semente + 13) > 0.3: return B_PERIFERIA
			continue
		return B_NOVO
	return B_NADA

func macros_do_pedaco(p: Vector2i) -> PackedByteArray:
	if macros_cache.has(p): return macros_cache[p]
	var m := PackedByteArray()
	m.resize(MACRO_N * MACRO_N)
	for my in MACRO_N:
		for mx in MACRO_N:
			m[my * MACRO_N + mx] = bairro_macro(p.x * MACRO_N + mx, p.y * MACRO_N + my)
	macros_cache[p] = m
	return m

func _perto_de_algo(p: Vector2i) -> bool:
	var cx := (p.x + 0.5) * PED
	var cy := (p.y + 0.5) * PED
	for c in cidades:
		if absf(cx - c.x) < c.raio * 1.3 + PED and absf(cy - c.y) < c.raio * 1.3 + PED: return true
	for v in vilas:
		if absf(cx - v.x) < v.raio + 300.0 + PED and absf(cy - v.y) < v.raio + 300.0 + PED: return true
	return false

# ---------- terreno ----------
func planura(x: float, y: float) -> float:
	var f := 1.0
	for c in cidades:
		f = minf(f, smoothstep(1900.0, 2500.0, sqrt((x - c.x) * (x - c.x) + (y - c.y) * (y - c.y))))
	for v in vilas:
		f = minf(f, smoothstep(300.0, 800.0, sqrt((x - v.x) * (x - v.x) + (y - v.y) * (y - v.y))))
	f = minf(f, smoothstep(450.0, 900.0, absf(x - rio_x(y))))
	return f

func altura(x: float, y: float) -> float:
	var h := fbm(x / 3000.0, y / 3000.0, semente + 5)
	var m := clampf((h - 0.56) * 4.0, 0.0, 1.0)
	var alt := m * m * (3.0 - 2.0 * m) * 200.0 * (0.6 + 0.8 * ruido(x / 700.0, y / 700.0, semente + 6))
	for mo in morros:
		var d: float = sqrt((x - mo.x) * (x - mo.x) + (y - mo.y) * (y - mo.y)) / mo.r
		if d < 1.0:
			var q: float = 1.0 - d * d
			alt = maxf(alt, q * q * mo.h * (0.8 + 0.4 * ruido(x / 300.0, y / 300.0, semente + 7)))
	return alt * planura(x, y)

func agua_em(x: float, y: float) -> bool:
	return absf(x - rio_x(y)) < rio_meia(y)

# tipo de solo (visual e de campo) num ponto; usado por pedaco.gd e pela tela
func solo_em(x: float, y: float, h: float = -1.0) -> int:
	var dx := x - rio_x(y)
	var adx := absf(dx)
	var mw := rio_meia(y)
	if adx < mw: return SOLO_AGUA
	if adx < mw + 250.0: return SOLO_MARGEM
	if dist_polilinha(x, y, uadi) < 7.0: return SOLO_LEITO
	if dist_polilinha(x, y, uadi) < 150.0: return SOLO_CAMPO
	if adx < mw + 420.0 and ruido(x / 200.0, y / 200.0, semente + 21) > 0.25: return SOLO_CAMPO
	for v in vilas:
		var d: float = sqrt((x - v.x) * (x - v.x) + (y - v.y) * (y - v.y))
		if d > v.raio + 20.0 and d < 480.0 and ruido(x / 120.0, y / 120.0, semente + 22) > 0.4: return SOLO_CAMPO
	if h < 0.0: h = altura(x, y)
	return SOLO_ROCHA if h > 35.0 else SOLO_AREIA

# ---------- resumo por pedaço ----------
func _monta_resumo() -> void:
	bairro.resize(nc * nc); bairro.fill(B_NADA)
	terreno.resize(nc * nc); terreno.fill(T_DESERTO)
	flags.resize(nc * nc); flags.fill(0)
	macros_cache.clear(); seg_por_ped.clear(); rot_por_ped.clear()
	for e in estradas:
		var pts: PackedFloat64Array = e.pts
		var i := 0
		while i + 3 < pts.size():
			_registra_seg(PackedFloat64Array([pts[i], pts[i + 1], pts[i + 2], pts[i + 3], e.meia]))
			i += 2
	for r in rotatorias:
		var c0 := _ped_de(r.x - r.r - 10.0, r.y - r.r - 10.0)
		var c1 := _ped_de(r.x + r.r + 10.0, r.y + r.r + 10.0)
		for py in range(c0.y, c1.y + 1):
			for px in range(c0.x, c1.x + 1):
				var k := Vector2i(px, py)
				if not rot_por_ped.has(k): rot_por_ped[k] = []
				rot_por_ped[k].append(r)
	for py in nc:
		for px in nc:
			var p := Vector2i(px, py)
			var i := py * nc + px
			var f := 0
			if seg_por_ped.has(p): f |= F_ESTRADA
			var cx := (px + 0.5) * PED
			var cy := (py + 0.5) * PED
			if absf(cx - rio_x(cy)) < 700.0: f |= F_RIO
			var dom := B_NADA
			if _perto_de_algo(p):
				var m := macros_do_pedaco(p)
				var cont := [0, 0, 0, 0, 0, 0, 0]
				for b in m: cont[b] += 1
				var melhor := 0
				for b in range(1, 7):
					if cont[b] > melhor: melhor = cont[b]; dom = b
				if melhor < 8: dom = B_NADA
			bairro[i] = dom
			var h := altura(cx, cy)
			var t := T_DESERTO
			if dom != B_NADA: t = T_URBANO
			elif absf(cx - rio_x(cy)) < 330.0: t = T_MARGEM
			elif h > 35.0: t = T_MORRO; f |= F_MORRO
			elif solo_em(cx, cy, h) == SOLO_CAMPO or dist_polilinha(cx, cy, uadi) < 320.0: t = T_ROCA; f |= F_ROCA
			terreno[i] = t
			flags[i] = f

func _registra_seg(s: PackedFloat64Array) -> void:
	var l := sqrt((s[2] - s[0]) * (s[2] - s[0]) + (s[3] - s[1]) * (s[3] - s[1]))
	var passos := maxi(1, int(l / 25.0))
	var vistos := {}
	for i in passos + 1:
		var t := float(i) / passos
		var px := s[0] + (s[2] - s[0]) * t
		var py := s[1] + (s[3] - s[1]) * t
		var c0 := _ped_de(px - s[4], py - s[4])
		var c1 := _ped_de(px + s[4], py + s[4])
		for cy in range(c0.y, c1.y + 1):
			for cx in range(c0.x, c1.x + 1):
				var k := Vector2i(cx, cy)
				if vistos.has(k): continue
				vistos[k] = true
				if not seg_por_ped.has(k): seg_por_ped[k] = []
				seg_por_ped[k].append(s)

# ---------- coordenadas ----------
func _ped_de(x: float, y: float) -> Vector2i:
	return Vector2i(clampi(int(floor(x / PED)), 0, nc - 1), clampi(int(floor(y / PED)), 0, nc - 1))

static func ped_de(x: float, y: float) -> Vector2i:
	return Vector2i(int(floor(x / PED)), int(floor(y / PED)))

static func local_de(x: float, y: float) -> Vector2:
	var p := ped_de(x, y)
	return Vector2(x - p.x * PED, y - p.y * PED)

static func global_x(p: Vector2i, loc: Vector2) -> float:
	return p.x * PED + loc.x

static func global_y(p: Vector2i, loc: Vector2) -> float:
	return p.y * PED + loc.y

# posição de um pedaço relativa a uma origem flutuante (para a tela): sempre um número pequeno
static func relativo(p: Vector2i, origem: Vector2i) -> Vector2:
	return Vector2((p.x - origem.x) * PED, (p.y - origem.y) * PED)

func bairro_em_global(x: float, y: float) -> int:
	return bairro_macro(int(floor(x / MACRO_M)), int(floor(y / MACRO_M)))

# ---------- caminho longo: grafo de pedaços ----------
func _monta_grafo() -> void:
	grafo = AStarGrid2D.new()
	grafo.region = Rect2i(0, 0, nc, nc)
	grafo.cell_size = Vector2(PED, PED)
	grafo.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grafo.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	grafo.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	grafo.update()
	for y in nc:
		for x in nc:
			var i := y * nc + x
			var f: int = flags[i]
			var w := 1.0
			match int(terreno[i]):
				T_MORRO: w = 4.0
				T_ROCA: w = 1.3
				T_MARGEM: w = 1.5
				T_URBANO: w = 1.2
			if f & F_ESTRADA: w = 0.35
			elif f & F_RIO:
				# rio sem ponte: pedaço cujo centro está dentro da água não passa
				var cy := (y + 0.5) * PED
				if absf((x + 0.5) * PED - rio_x(cy)) < rio_meia(cy) + 60.0: grafo.set_point_solid(Vector2i(x, y), true)
			grafo.set_point_weight_scale(Vector2i(x, y), w)

# pedaços do caminho (ids no grafo de pedaços)
func caminho_pedacos(ax: float, ay: float, bx: float, by: float) -> Array:
	var a := _ped_de(ax, ay)
	var b := _ped_de(bx, by)
	return grafo.get_id_path(a, b)

# pontos de passagem entre pedaços vizinhos: onde a estrada cruza a divisa, senão o meio da divisa
func portal(p0: Vector2i, p1: Vector2i) -> Array:
	var d := p1 - p0
	var ex := 0.0
	var ey := 0.0
	var vertical := d.x != 0
	var linha := 0.0
	if vertical:
		linha = (p1.x if d.x > 0 else p0.x) * PED
	else:
		linha = (p1.y if d.y > 0 else p0.y) * PED
	for s in seg_por_ped.get(p0, []):
		var q = null
		if vertical: q = _inter(s[0], s[1], s[2], s[3], linha, p0.y * PED, linha, (p0.y + 1) * PED)
		else: q = _inter(s[0], s[1], s[2], s[3], p0.x * PED, linha, (p0.x + 1) * PED, linha)
		if q != null: return [q[0], q[1]]
	if vertical: return [linha, (p0.y + 0.5) * PED]
	return [(p0.x + 0.5) * PED, linha]

# caminho longo como pontos globais [[x, y], ...]: ponta, portais, ponta
func caminho_longo(ax: float, ay: float, bx: float, by: float) -> Array:
	var ids := caminho_pedacos(ax, ay, bx, by)
	var r: Array = [[ax, ay]]
	for i in range(1, ids.size()):
		r.append(portal(ids[i - 1], ids[i]))
	r.append([bx, by])
	return r

# resumo em texto curto para comparar (determinismo)
func assinatura() -> String:
	var soma_b := 0
	var soma_t := 0
	var soma_f := 0
	for i in bairro.size():
		soma_b += bairro[i] * (i % 97 + 1)
		soma_t += terreno[i] * (i % 89 + 1)
		soma_f += flags[i] * (i % 83 + 1)
	var seg := 0
	for k in seg_por_ped: seg += seg_por_ped[k].size()
	return "b=%d t=%d f=%d seg=%d rot=%d est=%d alt=%.3f" % [soma_b, soma_t, soma_f, seg, rotatorias.size(), estradas.size(), altura(9000.0, 7000.0)]
