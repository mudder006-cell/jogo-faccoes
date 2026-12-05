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
const B_TORRES := 7
const B_CIDADELA := 8
const B_AERO := 9
const B_PORTO := 10
const B_REFINARIA := 11
const NOMES_BAIRRO := ["campo", "cidade velha", "bairro novo", "industrial", "periferia", "vila", "ruínas", "casas-torre", "cidadela", "aeroporto", "porto", "refinaria"]

const T_DESERTO := 0
const T_MORRO := 1
const T_ROCA := 2
const T_MARGEM := 3
const T_AGUA := 4
const T_URBANO := 5
const T_MAR := 6
const NOMES_TERRENO := ["deserto", "morro", "roça irrigada", "margem do rio", "rio", "urbano", "mar"]

const F_ESTRADA := 1
const F_RIO := 2
const F_ROCA := 4
const F_MORRO := 8
const F_MAR := 16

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
const SOLO_ASFALTO := 12
const SOLO_CAIS := 13
const SOLO_PRAIA := 14

const R_MONTANHA := 0
const R_VALE := 1
const R_DESERTO := 2
const R_MAR := 3
const NOMES_REGIAO := ["montanha do norte", "vale do rio", "deserto do sul", "mar"]
const GRADE_V := 3000.0      # grade espacial das vilas (busca em tempo constante)
const N_BORDA := 256         # amostras da borda de cada cidade orgânica

var semente := 0
var nc := 48                 # pedaços por lado
var tam := 24000.0           # metros por lado
var cidades: Array = []      # {nome, tipo, grande, x, y, raio, velha{...}, cid{...}, reservas{}}
var tells: Array = []        # colinas (cidadela): {x, y, rx, ry, h}
var pracas: Array = []       # praças fixas {x, y, r}
var plato := {}              # planalto da cidade B
var aero := {}               # pista do aeroporto
var entradas: Array = []     # pontos onde as rodovias chegam no anel de cada cidade
var _congelado := false
var vilas: Array = []        # {x, y, raio}
var morros: Array = []       # {x, y, r, h}
var rio := {}
var uadi := PackedFloat64Array()   # leito seco da vila de referência (as outras vilas têm o seu em v.agua)
var estradas: Array = []     # {pts: PackedFloat64Array, meia: float, classe: String}
var rotatorias: Array = []   # {x, y, r}
var seg_por_ped := {}        # Vector2i -> Array de PackedFloat64Array [x0, y0, x1, y1, meia, classe(0 estrada,1 rua/caminho,2 pista/barragem)]
var rot_por_ped := {}        # Vector2i -> Array de {x, y, r}
var bairro := PackedByteArray()    # bairro dominante de cada pedaço
var terreno := PackedByteArray()   # terreno dominante
var flags := PackedByteArray()     # F_*
var porto := {}             # {x, y, hx0, hx1, prof, molhes[], cais[], navios[], ref{x0,y0,x1,y1}}
var pontos: Array = []       # pontos estratégicos: {id, nome, tipo, x, y}
var inicios: Array = []      # pontos de início de facção: {faccao, nome, tipo, x, y}
var governo := {}            # sede do governo (capital)
var vila_viz := {}           # célula da grade -> vilas num raio de ~1 célula
var pontos_por_ped := {}
var passo_pos := Vector2.ZERO    # garganta do passo de montanha no norte (estrada A-C)
var macros_cache := {}       # Vector2i -> PackedByteArray(100)
var grafo: AStarGrid2D
var t_resumo_ms := 0.0

func _init(sem: int = 1, tam_ped: int = 48) -> void:
	var t0 := Time.get_ticks_usec()
	semente = sem
	nc = tam_ped
	tam = nc * PED
	_monta_features()
	uadi = vilas[0].agua
	_monta_estradas()
	_monta_pontos()
	_monta_resumo()
	_monta_grafo()
	_congelado = true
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
# O país tem 3 cidades grandes (uma com cidadela e rio, uma de planalto moderno, uma de vale com casas-torre),
# 3 cidades pequenas (2 encruzilhadas e 1 vau), vilas a 1-3 km uma da outra, rodovias, pontes, uma barragem
# e um aeroporto pequeno (só a forma). Tudo vem de hash da semente: nada aleatório de verdade.
func _monta_features() -> void:
	var ax := tam * 0.5 + 250.0
	var ay := tam * 0.5 + 250.0
	rio = {"a1": 200.0, "l1": 1100.0, "f1": 1.3, "a2": 60.0, "l2": 420.0, "f2": 0.4, "meia": 80.0,
		"y_dam": 2300.0, "lago": 380.0, "x0": 0.0}
	var ref_x := ax + 900.0           # o rio passa 900 m a leste do centro da cidade velha
	rio.x0 = ref_x - (rio.a1 * sin(ay / rio.l1 + rio.f1) + rio.a2 * sin(ay / rio.l2 + rio.f2))
	cidades = []
	tells = []
	pracas = []
	pontos = []
	# porto: a baía fica a leste da foz do rio (o rio chega ao mar ao sul)
	porto = {"x": tam * 0.66, "hx0": 780.0, "prof": 700.0}
	porto["y"] = costa_y(porto.x)
	# --- cidade grande A: velha, com rio e cidadela ---
	var ca := {"nome": "Cidade velha do rio", "tipo": "velha_rio", "grande": true, "x": ax, "y": ay, "raio": 1700.0, "p0": 1900.0, "p1": 2500.0}
	ca["velha"] = _velha(ax, ay, 720.0, 560.0, B_VELHA, true, 61)
	ca["cid"] = _cidadela_forma(ax - 190.0, ay - 130.0, 210.0, 160.0, 30.0, 0.5)
	cidades.append(ca)
	# --- cidade grande B: capital, planalto moderno em grade e anéis, com aeroporto ao sul ---
	var bx := 19500.0
	var by := 5000.0
	cidades.append({"nome": "Cidade do planalto (capital)", "tipo": "planalto", "grande": true, "x": bx, "y": by, "raio": 1800.0, "p0": 2000.0, "p1": 2500.0})
	# --- cidade grande C: vale entre as montanhas do norte, casas-torre ---
	var cx := 4500.0
	var cy := 4400.0
	var cc := {"nome": "Cidade das torres", "tipo": "montanha", "grande": true, "x": cx, "y": cy, "raio": 1500.0, "p0": 750.0, "p1": 1500.0}
	cc["velha"] = _velha(cx, cy, 640.0, 460.0, B_TORRES, false, 62)
	cidades.append(cc)
	# --- cidades pequenas ---
	var s1 := {"nome": "Encruzilhada do noroeste", "tipo": "pequena", "grande": false, "x": 8800.0, "y": 9300.0, "raio": 520.0, "p0": 700.0, "p1": 1100.0}
	s1["velha"] = _velha(8800.0, 9300.0, 170.0, 130.0, B_VELHA, false, 63)
	var s2y := 18900.0
	var s2 := {"nome": "Vau do sul", "tipo": "pequena", "grande": false, "x": 0.0, "y": s2y, "raio": 520.0, "p0": 700.0, "p1": 1100.0}
	s2.x = rio_x(s2y) - 20.0
	s2["velha"] = _velha(s2.x - 230.0, s2y, 170.0, 130.0, B_VELHA, false, 64)
	var s3 := {"nome": "Encruzilhada do leste", "tipo": "pequena", "grande": false, "x": 20500.0, "y": 14500.0, "raio": 520.0, "p0": 700.0, "p1": 1100.0}
	s3["velha"] = _velha(20500.0, 14500.0, 170.0, 130.0, B_VELHA, false, 65)
	cidades.append(s1); cidades.append(s2); cidades.append(s3)
	# cidadela: colina de 30 m (tell) com escarpa, fosso seco e praça no pé da rampa
	var cd = ca.cid
	tells.append({"x": cd.x, "y": cd.y, "rx": cd.rx, "ry": cd.ry, "h": cd.h, "cid": cd})
	var fg: float = cid_f(cd, cd.ang)
	var gx: float = cd.x + 1.88 * fg * cd.rx * cos(cd.ang)
	var gy: float = cd.y + 1.88 * fg * cd.ry * sin(cd.ang)
	pracas.append({"x": gx, "y": gy, "r": 36.0})
	# planalto de 40 m (cidade B) e a pista do aeroporto
	plato = {"x": bx, "y": by, "r0": 2000.0, "r1": 2500.0, "h": 40.0}
	aero = {"x0": 18300.0, "x1": 20700.0, "y": 8300.0, "meia": 22.0}
	# quebra-mares em duas alas com boca de 400 m, quatro cais e dois navios
	var pxp: float = porto.x
	var pw := PackedFloat64Array([pxp - 860.0, costa_y(pxp - 860.0) - 20.0, pxp - 860.0, costa_y(pxp - 860.0) + 330.0, pxp - 200.0, costa_y(pxp - 200.0) + 560.0])
	var pe2 := PackedFloat64Array([pxp + 860.0, costa_y(pxp + 860.0) - 20.0, pxp + 860.0, costa_y(pxp + 860.0) + 330.0, pxp + 200.0, costa_y(pxp + 200.0) + 560.0])
	porto["molhes"] = [pw, pe2]
	var cais: Array = []
	var navios: Array = []
	for k in 4:
		var cxk: float = pxp - 450.0 + 300.0 * k
		var yk: float = costa_y(cxk)
		cais.append([cxk - 14.0, yk - 30.0, cxk + 14.0, yk + 200.0])
		if k == 0 or k == 2: navios.append([cxk + 18.0, yk + 40.0, cxk + 44.0, yk + 160.0])
	porto["cais"] = cais
	porto["navios"] = navios
	# refinaria: perto do porto, no interior (só a forma)
	porto["ref"] = {"x0": porto.x + 1500.0, "x1": porto.x + 2300.0, "y0": porto.y - 1500.0, "y1": porto.y - 900.0}
	# vilas: a primeira é a de referência (nordeste da cidade velha, do outro lado do rio)
	vilas = []
	vilas.append(_vila(ax + 3500.0, ay - 700.0, 115.0, 0))
	var passo := 2400.0
	var nv := int(tam / passo)
	for j in nv:
		for i in nv:
			var py0: float = (j + 0.15 + 0.7 * alea(i, j, 103)) * passo
			var lim := 0.45 if py0 < 14500.0 else 0.28          # deserto do sul: oásis raros
			if alea(i, j, 101) > lim: continue
			var px: float = (i + 0.15 + 0.7 * alea(i, j, 102)) * passo
			var py: float = py0
			if _vila_ok(px, py):
				var vn := _vila(px, py, 80.0 + alea(i, j, 104) * 70.0, vilas.size())
				if py > 14500.0 and absf(px - rio_x(py)) > 2000.0: vn["oasis"] = true
				vilas.append(vn)
	_monta_grade_vilas()
	morros = [
		{"x": ax + 4400.0, "y": ay - 1300.0, "r": 800.0, "h": 150.0},
		{"x": ax + 6100.0, "y": ay + 300.0, "r": 1500.0, "h": 210.0},
		{"x": ax - 3200.0, "y": ay - 2600.0, "r": 1400.0, "h": 180.0},
		{"x": ax - 2600.0, "y": ay + 3400.0, "r": 1700.0, "h": 80.0},
		{"x": ax + 1000.0, "y": ay + 4200.0, "r": 1100.0, "h": 60.0},
		{"x": ax + 1500.0, "y": ay - 4200.0, "r": 1300.0, "h": 140.0},
		# serra do nordeste (25-35% do mapa, segundo o atlas): morros altos longe das cidades
		{"x": 22200.0, "y": 1800.0, "r": 3000.0, "h": 330.0},
		{"x": 22800.0, "y": 9800.0, "r": 2200.0, "h": 260.0},
		{"x": 17000.0, "y": 1600.0, "r": 1500.0, "h": 190.0},
		# garganta da barragem: dois morros ladeando o rio
		{"x": rio_x(2300.0) - 1300.0, "y": 2300.0, "r": 900.0, "h": 150.0},
		{"x": rio_x(2300.0) + 1300.0, "y": 2300.0, "r": 900.0, "h": 150.0},
		# vale da cidade C (norte): quatro montanhas em volta
		{"x": cx - 2300.0, "y": cy - 700.0, "r": 1500.0, "h": 240.0},
		{"x": cx + 2400.0, "y": cy - 400.0, "r": 1500.0, "h": 230.0},
		{"x": cx - 300.0, "y": cy - 2500.0, "r": 1500.0, "h": 260.0},
		{"x": cx + 200.0, "y": cy + 2500.0, "r": 1500.0, "h": 220.0},
		{"x": 1800.0, "y": 11000.0, "r": 2000.0, "h": 200.0},
		{"x": 12000.0, "y": 1500.0, "r": 1700.0, "h": 250.0}]
	# passo de montanha: fileira de morros cruzando a rodovia A-C, com a garganta no meio
	var dirx: float = cx - ax
	var diry: float = cy - ay
	var dl2: float = sqrt(dirx * dirx + diry * diry)
	passo_pos = Vector2(ax + dirx * 0.62, ay + diry * 0.62)
	for kk in [-3, -2, -1, 1, 2, 3]:
		morros.append({"x": passo_pos.x - diry / dl2 * 520.0 * kk, "y": passo_pos.y + dirx / dl2 * 520.0 * kk, "r": 620.0, "h": 280.0 - 30.0 * absi(kk)})
	# no deserto quase não há morro: pouco abrigo
	_monta_bordas()

# ponto da costa (y do litoral) para um x: o mar fica ao sul e o rio desemboca nele
func costa_y(x: float) -> float:
	var c: float = tam - 2800.0 + 450.0 * sin(x / 2400.0 + 0.9) + 220.0 * sin(x / 830.0 + 2.1) + 520.0 * (ruido(x / 1300.0, 3.0, semente + 90) - 0.5)
	if not porto.is_empty() and porto.has("x"):
		var q: float = (x - porto.x) / 900.0
		c -= 330.0 * exp(-q * q)          # baía do porto
	return c

func mar_em(x: float, y: float) -> bool:
	return y > costa_y(x)

# região do país: montanha (norte), vale (centro), deserto (sul), mar
func regiao_em(x: float, y: float) -> int:
	if y > costa_y(x): return R_MAR
	var yy: float = y + (ruido(x / 2500.0, y / 2500.0, semente + 95) - 0.5) * 3200.0
	if yy < 7800.0: return R_MONTANHA
	if yy > 15200.0 and absf(x - rio_x(y)) > 1600.0: return R_DESERTO
	return R_VALE

func _monta_grade_vilas() -> void:
	vila_viz.clear()
	var g := int(ceil(tam / GRADE_V)) + 1
	for j in range(-1, g + 1):
		for i in range(-1, g + 1):
			var l: Array = []
			for v in vilas:
				var vi := int(floor(v.x / GRADE_V))
				var vj := int(floor(v.y / GRADE_V))
				if absi(vi - i) <= 1 and absi(vj - j) <= 1: l.append(v)
			if not l.is_empty(): vila_viz[Vector2i(i, j)] = l

func vilas_perto(x: float, y: float) -> Array:
	return vila_viz.get(Vector2i(int(floor(x / GRADE_V)), int(floor(y / GRADE_V))), [])

func _velha(cx: float, cy: float, rx: float, ry: float, id: int, rio_clip: bool, s: int) -> Dictionary:
	return {"cx": cx, "cy": cy, "rx": rx, "ry": ry, "id": id, "rio": rio_clip, "margem": 110.0,
		"k1": 0.17, "k2": 0.10, "k3": 0.22, "k4": 0.07, "f1": alea(s, 1, 7) * TAU, "f2": alea(s, 2, 7) * TAU, "f3": alea(s, 3, 7) * 50.0,
		"f4": alea(s, 4, 7) * TAU, "sd": s, "lobos": [], "tab": PackedFloat64Array(), "rmax": maxf(rx, ry) * 2.0}

# colina da cidadela com contorno de polígono irregular (7 vértices): tabela de raio relativo por ângulo (64 amostras)
func _cidadela_forma(x: float, y: float, rx: float, ry: float, h: float, ang: float) -> Dictionary:
	var nv := 7
	var pv: Array = []
	for k in nv:
		var a: float = (float(k) + (alea(k, 1, 130) - 0.5) * 0.7) * TAU / nv
		var r: float = 0.80 + 0.42 * alea(k, 2, 130)
		pv.append(Vector2(cos(a), sin(a)) * r)
	var tab := PackedFloat64Array()
	for i in 64:
		var th: float = TAU * float(i) / 64.0
		var d := Vector2(cos(th), sin(th))
		var melhor := 1.0
		for k in nv:
			var A: Vector2 = pv[k]
			var B: Vector2 = pv[(k + 1) % nv]
			var E := B - A
			var den: float = d.x * E.y - d.y * E.x
			if absf(den) < 1e-9: continue
			var r2: float = (A.x * E.y - A.y * E.x) / den
			if r2 <= 0.0: continue
			var P := d * r2
			var u: float = (P - A).dot(E) / E.dot(E)
			if u >= -0.0001 and u <= 1.0001: melhor = r2; break
		tab.append(melhor)
	return {"x": x, "y": y, "rx": rx, "ry": ry, "h": h, "ang": ang, "fv": tab}

# raio relativo (1 = elipse base) do polígono da cidadela na direção th (no espaço normalizado)
func cid_f(cd: Dictionary, th: float) -> float:
	var tab: PackedFloat64Array = cd.fv
	var u: float = fposmod(th, TAU) / TAU * 64.0
	var i := int(u) % 64
	var t: float = u - floorf(u)
	return lerpf(tab[i], tab[(i + 1) % 64], t)

# distância normalizada ao contorno poligonal da cidadela (1 = muralha externa da forma)
func cid_rho(cd: Dictionary, x: float, y: float) -> float:
	var ex: float = (x - cd.x) / cd.rx
	var ey: float = (y - cd.y) / cd.ry
	var d: float = sqrt(ex * ex + ey * ey)
	if d < 0.0001: return 0.0
	return d / cid_f(cd, atan2(ey, ex))

# vila com leito/canal d'água, caminhos tortos e mesquita pequena
func _vila(x: float, y: float, raio: float, k: int) -> Dictionary:
	var v := {"x": x, "y": y, "raio": raio, "k": k}
	# água: canal/uádi que desce da vila rumo ao rio (se perto) ou ao sul
	var alvo_x: float = rio_x(y + 900.0)
	var alvo_y: float = y + 900.0
	if absf(x - alvo_x) > 3200.0:
		alvo_x = x + (alea(k, 1, 110) - 0.5) * 900.0
		alvo_y = y + 1300.0
	var ag := PackedFloat64Array()
	var n := 7
	for i in n:
		var t := float(i) / (n - 1)
		var px: float = lerpf(x + (alea(k, 2, 110) - 0.5) * 500.0, alvo_x, t)
		var py: float = lerpf(y - 1100.0, alvo_y, t)
		if i > 0 and i < n - 1:
			px += (alea(k, i, 111) - 0.5) * 220.0
		ag.append(px); ag.append(py)
	# o uádi passa a oeste da vila (a vila fica na borda seca, acima da roça)
	v["agua"] = ag
	# caminhos tortos que saem do centro
	var cam: Array = []
	var nc2 := 3 + int(alea(k, 3, 112) * 2.0)
	for q in nc2:
		var a0 := alea(k, q, 113) * TAU
		var L := 150.0 + alea(k, q, 114) * 130.0
		var pts := PackedFloat64Array()
		var px2 := x
		var py2 := y
		var ang := a0
		pts.append(px2); pts.append(py2)
		for s in 6:
			ang += (alea(k, q * 7 + s, 115) - 0.5) * 1.1
			px2 += cos(ang) * L / 6.0
			py2 += sin(ang) * L / 6.0
			pts.append(px2); pts.append(py2)
		cam.append(pts)
	v["caminhos"] = cam
	v["mesq"] = Vector2i(int(floor(x / MACRO_M)), int(floor(y / MACRO_M)))
	return v

func _vila_ok(px: float, py: float) -> bool:
	for c in cidades:
		var dx: float = px - c.x
		var dy: float = py - c.y
		if dx * dx + dy * dy < pow(c.raio + 1200.0, 2.0): return false
	if px < 600.0 or py < 600.0 or px > tam - 600.0 or py > tam - 600.0: return false
	if py > costa_y(px) - 900.0: return false                          # litoral
	if absf(px - porto.x) < 3200.0 and py > porto.y - 2400.0: return false       # porto e refinaria
	if absf(px - rio_x(py)) < 750.0 and py < 3600.0: return false      # lago da barragem
	if absf(px - rio_x(py)) < 560.0: return false                      # vila fica na borda seca, acima da água
	if absf(py - aero.y) < 700.0 and px > aero.x0 - 700.0 and px < aero.x1 + 700.0: return false
	for v in vilas:
		var dx2: float = px - v.x
		var dy2: float = py - v.y
		if dx2 * dx2 + dy2 * dy2 < 900.0 * 900.0: return false
	return true

# água do rio
func rio_x(y: float) -> float:
	return rio.x0 + rio.a1 * sin(y / rio.l1 + rio.f1) + rio.a2 * sin(y / rio.l2 + rio.f2)

func rio_meia(y: float) -> float:
	var m: float = rio.meia + 12.0 * sin(y / 700.0 + 2.0)
	if y < rio.y_dam: m += rio.lago * smoothstep(rio.y_dam, rio.y_dam - 700.0, y)       # lago a montante da barragem
	m += 260.0 * smoothstep(tam - 6200.0, tam - 2600.0, y)                                  # foz: o rio se alarga ao chegar no mar
	return m

static func _dist_seg_s(px: float, py: float, x0: float, y0: float, x1: float, y1: float) -> float:
	var dx := x1 - x0
	var dy := y1 - y0
	var l2 := dx * dx + dy * dy
	var t := 0.0
	if l2 > 0.0: t = clampf(((px - x0) * dx + (py - y0) * dy) / l2, 0.0, 1.0)
	var qx := x0 + t * dx - px
	var qy := y0 + t * dy - py
	return sqrt(qx * qx + qy * qy)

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

# ---------- borda irregular da cidade velha ----------
# raio da borda (m) na direção th. Ondulada por senos e ruído; no lado do rio ela encosta na margem verde.
func _rb_cru(v: Dictionary, th: float) -> float:
	var ct := cos(th)
	var st := sin(th)
	var base: float = v.rx * v.ry / sqrt(pow(v.ry * ct, 2.0) + pow(v.rx * st, 2.0))
	var m: float = 1.0 + v.k1 * sin(3.0 * th + v.f1) + v.k2 * sin(5.0 * th + v.f2) + v.k4 * sin(8.0 * th + v.f4) \
		+ v.k3 * (ruido(2.3 * ct + v.f3, 2.3 * st + v.f3, semente + 60) - 0.5) * 2.0
	for lb in v.lobos:                       # a cidade cresce ao longo das vias: línguas na direção das estradas
		var dl: float = absf(wrapf(th - lb[0], -PI, PI)) / lb[2]
		m += lb[1] * exp(-dl * dl)
	return base * m

func rb_velha(v: Dictionary, th: float) -> float:
	var tab: PackedFloat64Array = v.tab
	if tab.is_empty(): return _rb_cru(v, th)
	var u: float = fposmod(th, TAU) / TAU * N_BORDA
	var i := int(u) % N_BORDA
	var t: float = u - floorf(u)
	return lerpf(tab[i], tab[(i + 1) % N_BORDA], t)

func _em_colina(x: float, y: float) -> bool:
	for t in tells:
		if cid_rho(t.cid, x, y) < 1.8: return true
	return false

# tabela da borda de cada cidade orgânica: formas + línguas ao longo das estradas + corte pelo rio e pelo relevo
func _monta_bordas() -> void:
	for ci in cidades.size():
		var c = cidades[ci]
		var alvos: Array = []
		for oi in cidades.size():
			if oi == ci: continue
			var o = cidades[oi]
			if c.grande or o.grande: alvos.append(Vector2(o.x - c.x, o.y - c.y))
		if ci == 0: alvos.append(Vector2(porto.x - c.x, porto.y - c.y))
		if ci == 1: alvos.append(Vector2((aero.x0 + aero.x1) * 0.5 - c.x, aero.y - c.y))
		var lb2: Array = []
		for q in alvos.size():
			var al: Vector2 = alvos[q]
			var amp: float = (0.30 + 0.25 * alea(ci, q, 131)) if c.grande else (0.35 + 0.2 * alea(ci, q, 131))
			lb2.append([atan2(al.y, al.x), amp, 0.16 + 0.12 * alea(ci, q, 132)])
		c["lob2"] = lb2
		var v = c.get("velha")
		if v == null: continue
		v.lobos = lb2
		v.tab = PackedFloat64Array()
		var tab := PackedFloat64Array()
		tab.resize(N_BORDA)
		for i in N_BORDA:
			var th: float = TAU * float(i) / N_BORDA
			var r: float = _rb_cru(v, th)
			var ct := cos(th)
			var st := sin(th)
			if v.rio and ct > 0.02:
				var yy: float = v.cy + r * st
				var lim: float = rio_x(yy) - rio_meia(yy) - v.margem
				if v.cx + r * ct > lim: r = maxf(80.0, (lim - v.cx) / ct)
			# relevo: a cidade não sobe encosta íngreme nem entra no mar
			var rr := 60.0
			while rr < r:
				var px: float = v.cx + ct * rr
				var py: float = v.cy + st * rr
				if (altura(px, py) > 22.0 and not _em_colina(px, py)) or py > costa_y(px) - 200.0:
					r = maxf(70.0, rr - 20.0)
					break
				rr += 40.0
			tab[i] = r
		# suaviza (duas passadas) para a borda não ficar serrilhada, sem recortar o que o rio e o relevo cortaram
		for passe in 2:
			var t2 := tab.duplicate()
			for i in N_BORDA:
				t2[i] = minf(tab[i], 0.25 * tab[(i + N_BORDA - 1) % N_BORDA] + 0.5 * tab[i] + 0.25 * tab[(i + 1) % N_BORDA] + 6.0)
			tab = t2
		v.tab = tab
		var mx := 0.0
		for r in tab: mx = maxf(mx, r)
		v.rmax = mx * 1.03

# distrito orgânico (cidade velha, casas-torre, cidadela) ou 0, num ponto em metros globais
func org_cidade(c: Dictionary, x: float, y: float) -> int:
	var cd = c.get("cid")
	if cd != null:
		var rho: float = cid_rho(cd, x, y)
		if rho < 0.92: return B_CIDADELA            # dentro da muralha (0,92)
		if rho < 1.74: return 0                      # muralha, escarpa, fosso e rua do pé da colina
	var v = c.get("velha")
	if v == null: return 0
	var dx: float = x - v.cx
	var dy: float = y - v.cy
	var rm: float = v.rmax
	if absf(dx) > rm or absf(dy) > rm: return 0
	var r2 := dx * dx + dy * dy
	if r2 > rm * rm: return 0
	if r2 >= pow(rb_velha(v, atan2(dy, dx)), 2.0): return 0
	for p in pracas:
		var qx: float = x - p.x
		var qy: float = y - p.y
		if qx * qx + qy * qy < p.r * p.r: return 0
	return v.id

func _perto_org(x: float, y: float) -> bool:
	for c in cidades:
		if not c.has("velha"): continue
		var rm: float = c.velha.rmax + 90.0
		if absf(x - c.velha.cx) < rm and absf(y - c.velha.cy) < rm: return true
	for v in vilas_perto(x, y):
		var rv: float = v.raio * 2.6 + 90.0
		if absf(x - v.x) < rv and absf(y - v.y) < rv: return true
	return false

# dentro da borda da cidade velha (mais 70 m) ou da colina da cidadela: nenhum bairro moderno entra aqui
func _zona_velha(x: float, y: float) -> bool:
	for c in cidades:
		var v = c.get("velha")
		if v == null: continue
		var dx: float = x - v.cx
		var dy: float = y - v.cy
		if absf(dx) > v.rmax + 80.0 or absf(dy) > v.rmax + 80.0: continue
		if sqrt(dx * dx + dy * dy) < rb_velha(v, atan2(dy, dx)) + 70.0: return true
	return false

func org_em(x: float, y: float) -> int:
	for c in cidades:
		var r: float = c.raio
		if absf(x - c.x) > r or absf(y - c.y) > r: continue
		var o := org_cidade(c, x, y)
		if o != 0: return o
	for v in vilas_perto(x, y):
		if absf(x - v.x) > v.raio * 2.6 or absf(y - v.y) > v.raio * 2.6: continue
		if vila_em(v, x, y): return B_VILA
	return 0

# a vila é um miolo irregular mais faixas de ~40 m ao longo dos caminhos tortos
func vila_em(v: Dictionary, x: float, y: float) -> bool:
	var dx: float = x - v.x
	var dy: float = y - v.y
	var d2 := dx * dx + dy * dy
	var rr: float = v.raio * (0.5 + 0.35 * ruido(x / 60.0, y / 60.0, semente + 31))
	if d2 < rr * rr: return true
	if d2 > pow(v.raio * 2.4, 2.0): return false
	var lim: float = 36.0 + 18.0 * ruido(x / 40.0, y / 40.0, semente + 32)
	for cam in v.caminhos:
		if dist_polilinha(x, y, cam) < lim: return true
	return false

# ---------- estradas ----------
func _grande_perto(x: float, y: float) -> float:
	var d := 1e18
	for c in cidades:
		if not c.grande: continue
		d = minf(d, sqrt((x - c.x) * (x - c.x) + (y - c.y) * (y - c.y)))
	return d

# ponto em que a reta que vem de fora chega no anel viário da cidade com núcleo orgânico
func _corta_anel(c: Dictionary, x0: float, y0: float) -> Array:
	var v = c.velha
	var dx: float = v.cx - x0
	var dy: float = v.cy - y0
	var l := sqrt(dx * dx + dy * dy)
	var passos := int(l / 15.0)
	for i in passos:
		var px: float = x0 + dx * float(i) * 15.0 / l
		var py: float = y0 + dy * float(i) * 15.0 / l
		var rx: float = px - v.cx
		var ry: float = py - v.cy
		if rx * rx + ry * ry < pow(rb_velha(v, atan2(ry, rx)) + 34.0, 2.0): return [px, py]
	return [v.cx, v.cy]

func _ponta(c: Dictionary, ox: float, oy: float) -> Array:
	if c.has("velha") and c.grande:
		var p: Array = _corta_anel(c, ox, oy)
		entradas.append({"cidade": c, "x": p[0], "y": p[1]})
		rotatorias.append({"x": p[0], "y": p[1], "r": 18.0})
		return p
	return [c.x, c.y]

func _liga(a: Dictionary, b: Dictionary, meia: float, classe: String, amp: float, sid: int) -> void:
	var pa: Array = _ponta(a, b.x, b.y)
	var pb: Array = _ponta(b, a.x, a.y)
	_estrada([pa, pb], meia, classe, amp, sid)

func _monta_estradas() -> void:
	estradas.clear(); rotatorias.clear(); entradas = []
	var A = cidades[0]
	var B = cidades[1]
	var C = cidades[2]
	var S1 = cidades[3]
	var S2 = cidades[4]
	var S3 = cidades[5]
	# rodovias duplas entre as cidades grandes; estradas simples para as pequenas
	_liga(A, B, 14.0, "rodovia", 90.0, 1)
	_liga(A, C, 14.0, "rodovia", 90.0, 2)
	_liga(A, S1, 7.0, "estrada", 90.0, 3)
	_liga(A, S2, 7.0, "estrada", 90.0, 4)
	_liga(A, S3, 7.0, "estrada", 90.0, 5)
	_liga(B, S3, 7.0, "estrada", 90.0, 6)
	_liga(B, S1, 7.0, "estrada", 90.0, 7)
	_liga(C, S1, 7.0, "estrada", 90.0, 8)
	_liga(C, S2, 7.0, "estrada", 90.0, 9)
	_liga(S2, S3, 7.0, "estrada", 90.0, 10)
	# barragem: a crista é uma ponte de 1,5 km; estradas das duas margens até ela
	var yd: float = rio.y_dam
	var xd: float = rio_x(yd)
	_estrada([[xd - 760.0, yd], [xd + 760.0, yd]], 7.0, "barragem", 0.0, 11)
	_estrada([[xd - 760.0, yd], [S1.x, S1.y]], 5.0, "estrada", 80.0, 12)
	_estrada([[xd + 760.0, yd], [B.x, B.y]], 5.0, "estrada", 80.0, 13)
	# duas pontes locais da cidade velha para a margem leste (2 a 4 por cidade grande, segundo o atlas)
	var vA = A.velha
	var pt1: Array = _corta_anel(A, A.x + 1900.0, A.y - 560.0)
	var pt2: Array = _corta_anel(A, A.x + 1900.0, A.y + 600.0)
	entradas.append({"cidade": A, "x": pt1[0], "y": pt1[1]}); entradas.append({"cidade": A, "x": pt2[0], "y": pt2[1]})
	rotatorias.append({"x": pt1[0], "y": pt1[1], "r": 18.0}); rotatorias.append({"x": pt2[0], "y": pt2[1], "r": 18.0})
	_estrada([pt1, [A.x + 1900.0, A.y - 560.0]], 5.0, "estrada", 0.0, 14)
	_estrada([pt2, [A.x + 1900.0, A.y + 600.0]], 5.0, "estrada", 0.0, 15)
	# aeroporto: pista, taxiway paralelo e estrada até a cidade B
	_estrada([[aero.x0, aero.y], [aero.x1, aero.y]], aero.meia, "pista", 0.0, 16)
	_estrada([[aero.x0 + 100.0, aero.y + 52.0], [aero.x1 - 100.0, aero.y + 52.0]], 6.0, "pista", 0.0, 17)
	_estrada([[(aero.x0 + aero.x1) * 0.5, aero.y + 52.0], [B.x, B.y]], 7.0, "estrada", 60.0, 18)
	# porto: rodovia da cidade A (cruza o rio por ponte), estradas do vau e do leste, refinaria ligada ao porto
	var pq := [porto.x, porto.y - 70.0]
	_estrada([_ponta(A, porto.x, porto.y), pq], 14.0, "rodovia", 80.0, 30)
	_estrada([[S2.x, S2.y], pq], 7.0, "estrada", 80.0, 31)
	_estrada([[S3.x, S3.y], [porto.ref.x1, porto.ref.y0 + 100.0]], 7.0, "estrada", 80.0, 32)
	_estrada([[(porto.ref.x0 + porto.ref.x1) * 0.5, (porto.ref.y0 + porto.ref.y1) * 0.5], [porto.x + 300.0, porto.y - 650.0]], 6.0, "estrada", 40.0, 33)
	# vilas: cada uma liga à cidade/vila mais próxima do MESMO lado do rio (sem ponte nova)
	var nos: Array = []
	for c in cidades: nos.append({"x": c.x, "y": c.y})
	for k in vilas.size():
		var v = vilas[k]
		var lado: float = signf(v.x - rio_x(v.y))
		var melhor := -1
		var md := 1e18
		for i in nos.size():
			var no = nos[i]
			if signf(no.x - rio_x(no.y)) != lado and absf(no.x - rio_x(no.y)) > 200.0: continue
			var d: float = (no.x - v.x) * (no.x - v.x) + (no.y - v.y) * (no.y - v.y)
			if d < md: md = d; melhor = i
		if melhor >= 0:
			var no2 = nos[melhor]
			var pp: Array = [no2.x, no2.y]
			for c in cidades:               # termina na borda da cidade, não no centro
				if c.x == no2.x and c.y == no2.y and c.has("velha") and c.grande: pp = _corta_anel(c, v.x, v.y)
			_estrada([[v.x, v.y], pp], 5.0, "estrada", 70.0, 20 + k)
		nos.append({"x": v.x, "y": v.y})
		# caminhos tortos da vila (ruas de aldeia de 2-4 m)
		for cam in v.caminhos:
			estradas.append({"pts": cam, "meia": 2.0, "classe": "caminho"})
	# anel viário em volta de cada cidade com núcleo orgânico e eixos sinuosos de mercado
	for c in cidades:
		if c.has("velha") and c.grande: _interior_organico(c)
	# cidade B: anel e avenidas (planejada)
	_anel_moderno(B, 1000.0, 800.0)
	rotatorias.append({"x": B.x, "y": B.y, "r": 26.0})
	_reservas()

func _ponto(id: String, nome: String, tipo: String, x: float, y: float, extra: Dictionary = {}) -> void:
	var p := {"id": id, "nome": nome, "tipo": tipo, "x": x, "y": y}
	for k in extra: p[k] = extra[k]
	pontos.append(p)
	var k2 := _ped_de(x, y)
	if not pontos_por_ped.has(k2): pontos_por_ped[k2] = []
	pontos_por_ped[k2].append(p)

# pontos estratégicos (alvos de ataque/defesa), sede do governo e inícios de facção
func _monta_pontos() -> void:
	pontos.clear(); inicios.clear(); pontos_por_ped.clear()
	var B = cidades[1]
	var A = cidades[0]
	governo = {"nome": "Sede do governo (capital)", "cidade": B.nome, "x": B.x, "y": B.y}
	_ponto("governo", "Palácio do governo", "governo", B.x, B.y)
	_ponto("represa", "Represa de Hajar", "represa", rio_x(rio.y_dam), rio.y_dam, {"extensao_m": 1520.0})
	_ponto("porto", "Porto de Samara", "porto", porto.x, porto.y - 80.0)
	_ponto("refinaria", "Refinaria de Qadar", "refinaria", (porto.ref.x0 + porto.ref.x1) * 0.5, (porto.ref.y0 + porto.ref.y1) * 0.5)
	_ponto("aeroporto", "Aeroporto de Nuwar", "aeroporto", (aero.x0 + aero.x1) * 0.5, aero.y)
	_ponto("passo", "Passo de Zahra", "passo", passo_pos.x, passo_pos.y)
	_ponto("cidadela", "Cidadela do rio", "cidadela", A.cid.x, A.cid.y)
	# pontes: onde uma estrada ou rodovia atravessa o rio
	var nomes := ["Ponte de Qasr", "Ponte Velha", "Ponte do Vau", "Ponte do Leste", "Ponte da Foz", "Ponte de Dar", "Ponte do Moinho", "Ponte Larga", "Ponte de Ferro", "Ponte da Aldeia", "Ponte Nova", "Ponte do Sul"]
	var achadas: Array = []
	for e in estradas:
		if not (e.classe == "rodovia" or e.classe == "estrada"): continue
		var pts: PackedFloat64Array = e.pts
		var i := 0
		while i + 3 < pts.size():
			var s0: float = pts[i] - rio_x(pts[i + 1])
			var s1: float = pts[i + 2] - rio_x(pts[i + 3])
			if (s0 < 0.0) != (s1 < 0.0):
				var t: float = absf(s0) / (absf(s0) + absf(s1))
				var px: float = pts[i] + (pts[i + 2] - pts[i]) * t
				var py: float = pts[i + 1] + (pts[i + 3] - pts[i + 1]) * t
				var novo := true
				for q in achadas:
					if absf(q.x - px) < 500.0 and absf(q.y - py) < 500.0: novo = false
				if novo and absf(py - rio.y_dam) > 300.0: achadas.append(Vector2(px, py))
			i += 2
	achadas.sort_custom(func(a, b): return a.y < b.y)
	for q in achadas.size():
		var nm: String = nomes[q % nomes.size()] + ("" if q < nomes.size() else " " + str(q))
		_ponto("ponte_%d" % q, nm, "ponte", achadas[q].x, achadas[q].y)
	# inícios de facção: as cidades pequenas e as vilas mais afastadas entre si (primeiro as que ficam longe das outras)
	var ini: Array = []
	for ci in range(3, cidades.size()): ini.append({"nome": cidades[ci].nome, "tipo": "cidade pequena", "x": cidades[ci].x, "y": cidades[ci].y})
	for rodada in 3:
		var melhor = null
		var md := -1.0
		for v in vilas:
			if v.get("oasis", false) and rodada == 0: pass
			var dmin := 1e18
			for q in ini: dmin = minf(dmin, sqrt((q.x - v.x) * (q.x - v.x) + (q.y - v.y) * (q.y - v.y)))
			dmin = minf(dmin, sqrt((B.x - v.x) * (B.x - v.x) + (B.y - v.y) * (B.y - v.y)))
			if dmin > md: md = dmin; melhor = v
		if melhor != null: ini.append({"nome": "Vila %d%s" % [melhor.k, " (oásis)" if melhor.get("oasis", false) else ""], "tipo": "vila", "x": melhor.x, "y": melhor.y})
	for q in ini.size():
		var it: Dictionary = ini[q]
		var dcap := sqrt((it.x - B.x) * (it.x - B.x) + (it.y - B.y) * (it.y - B.y))
		var dalvo := 1e18
		for p in pontos:
			if p.tipo == "governo": continue
			dalvo = minf(dalvo, sqrt((it.x - p.x) * (it.x - p.x) + (it.y - p.y) * (it.y - p.y)))
		inicios.append({"faccao": q + 1, "nome": it.nome, "tipo": it.tipo, "x": it.x, "y": it.y, "dist_capital_m": dcap, "dist_alvo_mais_perto_m": dalvo, "regiao": regiao_em(it.x, it.y)})

func _interior_organico(c: Dictionary) -> void:
	var v = c.velha
	var cd = c.get("cid")
	# anel viário: segue a borda irregular a 32 m para fora
	var anel := PackedFloat64Array()
	for i in 97:
		var a := TAU * float(i % 96) / 96.0
		var r: float = rb_velha(v, a) + 32.0
		anel.append(v.cx + cos(a) * r); anel.append(v.cy + sin(a) * r)
	estradas.append({"pts": anel, "meia": 9.0, "classe": "anel"})
	var sid := 1 if c.tipo == "velha_rio" else 2
	var th0 := alea(sid, 5, 120) * TAU
	var e1 := _eixo(v, cd, th0, th0 + PI + 0.35, 55.0, sid * 10 + 1)
	var e2 := _eixo(v, cd, th0 + 1.9, th0 + 1.9 + PI - 0.5, 45.0, sid * 10 + 2)
	estradas.append({"pts": e1, "meia": 3.6, "classe": "eixo"})
	estradas.append({"pts": e2, "meia": 3.2, "classe": "eixo"})
	c["eixos"] = [e1, e2]
	# cruzamento dos dois eixos: praça do mercado, mesquita e souk ao lado
	var cruz := _cruzamento(e1, e2)
	c["cruz"] = cruz
	# anel interno ao pé da colina e rampa da cidadela
	if cd != null:
		var pe := PackedFloat64Array()
		for i in 49:
			var a2 := TAU * float(i % 48) / 48.0
			var fa: float = cid_f(cd, a2) * 1.66
			pe.append(cd.x + cos(a2) * cd.rx * fa); pe.append(cd.y + sin(a2) * cd.ry * fa)
		estradas.append({"pts": pe, "meia": 6.0, "classe": "rua"})
		var rp := PackedFloat64Array()
		var fr: float = cid_f(cd, cd.ang)
		for i in 6:
			var d: float = (0.9 + 0.2 * i) * fr
			rp.append(cd.x + cos(cd.ang) * cd.rx * d); rp.append(cd.y + sin(cd.ang) * cd.ry * d)
		estradas.append({"pts": rp, "meia": 4.0, "classe": "rampa"})
	# ruas de entrada: de cada rodovia até o eixo mais próximo, sinuosas
	var k := 0
	for en in entradas:
		if en.cidade != c: continue
		k += 1
		var melhor := Vector2.ZERO
		var md := 1e18
		for e in [e1, e2]:
			var i := 0
			while i < e.size():
				var dd: float = (e[i] - en.x) * (e[i] - en.x) + (e[i + 1] - en.y) * (e[i + 1] - en.y)
				if dd < md: md = dd; melhor = Vector2(e[i], e[i + 1])
				i += 2
		if md < 50.0 * 50.0: continue
		var pts := PackedFloat64Array()
		var n := 6
		var dx: float = melhor.x - en.x
		var dy: float = melhor.y - en.y
		var l := sqrt(dx * dx + dy * dy)
		for i in n + 1:
			var t := float(i) / n
			var off: float = (ruido(t * 4.0 + k, k * 3.1, semente + 75) - 0.5) * 2.0 * 35.0 * sin(PI * t)
			pts.append(en.x + dx * t - dy / l * off); pts.append(en.y + dy * t + dx / l * off)
		estradas.append({"pts": pts, "meia": 2.4, "classe": "rua"})

func _eixo(v: Dictionary, cd, th0: float, th1: float, amp: float, sid: int) -> PackedFloat64Array:
	var r0: float = rb_velha(v, th0) * 0.96
	var r1: float = rb_velha(v, th1) * 0.96
	var p0x: float = v.cx + cos(th0) * r0
	var p0y: float = v.cy + sin(th0) * r0
	var p1x: float = v.cx + cos(th1) * r1
	var p1y: float = v.cy + sin(th1) * r1
	var dx := p1x - p0x
	var dy := p1y - p0y
	var l := sqrt(dx * dx + dy * dy)
	var pts := PackedFloat64Array()
	var n := 22
	for i in n + 1:
		var t := float(i) / n
		var off: float = (fbm(t * 3.4 + sid * 2.7, sid * 1.3, semente + 71) - 0.5) * 2.0 * amp * sin(PI * t) * 1.6
		var px := p0x + dx * t - dy / l * off
		var py := p0y + dy * t + dx / l * off
		if cd != null:
			var d: float = cid_rho(cd, px, py)
			if d < 1.95:
				var f := 1.95 / maxf(d, 0.05)
				px = cd.x + (px - cd.x) * f; py = cd.y + (py - cd.y) * f
		pts.append(px); pts.append(py)
	return pts

func _cruzamento(a: PackedFloat64Array, b: PackedFloat64Array) -> Vector2:
	var i := 0
	while i + 3 < a.size():
		var j := 0
		while j + 3 < b.size():
			var p = _inter(a[i], a[i + 1], a[i + 2], a[i + 3], b[j], b[j + 1], b[j + 2], b[j + 3])
			if p != null: return Vector2(p[0], p[1])
			j += 2
		i += 2
	return Vector2(a[a.size() / 2], a[a.size() / 2 + 1])

func _anel_moderno(c: Dictionary, rx: float, ry: float) -> void:
	var anel := PackedFloat64Array()
	for i in 65:
		var a := TAU * float(i % 64) / 64.0
		anel.append(c.x + cos(a) * rx); anel.append(c.y + sin(a) * ry)
	estradas.append({"pts": anel, "meia": 10.0, "classe": "anel"})
	var radiais := estradas.slice(0, 20)
	for e in radiais:
		if e.classe == "rodovia" or e.classe == "estrada": _cruza(anel, e.pts)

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

# polilinha com ondulação suave (só longe das cidades grandes); amp em metros
func _estrada(ptos: Array, meia: float, classe: String, amp: float, sid: int) -> void:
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
			if i > 0 and not (k == ptos.size() - 2 and i == passos) and amp > 0.0:
				var f := clampf((_grande_perto(px, py) - 1800.0) / 700.0, 0.0, 1.0)
				w = (ruido(px / 700.0, py / 700.0, semente + 40 + sid) - 0.5) * 2.0 * amp * f
			pts.append(px + nx * w); pts.append(py + ny * w)
	estradas.append({"pts": pts, "meia": meia, "classe": classe})

# macros reservados à mesquita, ao mercado coberto, ao palácio e às mesquitas pequenas das vilas
func _reservas() -> void:
	for c in cidades:
		var r := {}
		var mc := Vector2i(int(floor(c.x / MACRO_M)), int(floor(c.y / MACRO_M)))
		if c.has("cruz"):
			var k0 := Vector2i(int(floor(c.cruz.x / MACRO_M)), int(floor(c.cruz.y / MACRO_M)))
			var achou := false
			for off in [Vector2i(0, 0), Vector2i(2, 0), Vector2i(0, 2), Vector2i(-2, 0), Vector2i(0, -2), Vector2i(2, 2), Vector2i(-2, -2), Vector2i(3, 0), Vector2i(0, 3), Vector2i(-3, 0), Vector2i(0, -3)]:
				var k: Vector2i = k0 + off
				if _macro_org(c, k + Vector2i(-1, -1)) and _macro_org(c, k + Vector2i(1, 0)):
					r["mesq"] = k + Vector2i(-1, -1)
					r["souk"] = k + Vector2i(1, 0)
					achou = true
					break
			if not achou: r["mesq"] = k0
		elif c.has("velha"):
			var vv = c.velha
			var kk := Vector2i(int(floor(vv.cx / MACRO_M)), int(floor(vv.cy / MACRO_M)))
			r["mesq"] = kk
		if c.has("cid"):
			var cd = c.cid
			var kc := Vector2i(int(floor(cd.x / MACRO_M)), int(floor(cd.y / MACRO_M)))
			r["palacio"] = kc
			r["mesq_c"] = kc + Vector2i(2, 1)
		c["reservas"] = r
	for v in vilas:
		v["reservas"] = {"mesq_p": v.mesq}

func _macro_org(c: Dictionary, k: Vector2i) -> bool:
	var px: float = (k.x + 0.5) * MACRO_M
	var py: float = (k.y + 0.5) * MACRO_M
	for o in [Vector2(0, 0), Vector2(-22, -22), Vector2(22, -22), Vector2(-22, 22), Vector2(22, 22)]:
		if org_cidade(c, px + o.x, py + o.y) != B_VELHA and org_cidade(c, px + o.x, py + o.y) != B_TORRES: return false
	return true

# reservas que caem num pedaço: índice de macro (0..99) -> tipo
func reservas_do_pedaco(p: Vector2i) -> Dictionary:
	var r := {}
	for c in cidades:
		for k in c.get("reservas", {}):
			var m: Vector2i = c.reservas[k] - p * MACRO_N
			if m.x >= 0 and m.y >= 0 and m.x < MACRO_N and m.y < MACRO_N: r[m.y * MACRO_N + m.x] = k
	for v in vilas:
		var m2: Vector2i = v.mesq - p * MACRO_N
		if m2.x >= 0 and m2.y >= 0 and m2.x < MACRO_N and m2.y < MACRO_N: r[m2.y * MACRO_N + m2.x] = "mesq_p"
	return r

# ---------- bairros ----------
func bairro_macro(gmx: int, gmy: int) -> int:
	var px := (gmx + 0.5) * MACRO_M
	var py := (gmy + 0.5) * MACRO_M
	# aeroporto: pátio e terminal ao sul da pista
	if px > aero.x0 + 500.0 and px < aero.x1 - 500.0 and py > aero.y + 58.0 and py < aero.y + 160.0: return B_AERO
	# porto (cais, pátio de contêineres, armazéns) e refinaria
	if absf(px - porto.x) < porto.hx0 and py > porto.y - porto.prof and py < costa_y(px) - 3.0: return B_PORTO
	var rf = porto.ref
	if px > rf.x0 and px < rf.x1 and py > rf.y0 and py < rf.y1: return B_REFINARIA
	# organico (cidade velha, torres, cidadela, vilas): o centro do quarteirão decide; se só uma ponta toca, é faixa vazia
	var o := 0
	var toca := false
	if _perto_org(px, py):
		o = org_em(px, py)
		if o != 0: return o
	for d in [Vector2(-25, -25), Vector2(25, -25), Vector2(-25, 25), Vector2(25, 25), Vector2(0, -25), Vector2(0, 25), Vector2(-25, 0), Vector2(25, 0)]:
		if not _perto_org(px, py): break
		if org_em(px + d.x, py + d.y) != 0: toca = true; break
	if toca: return B_NADA
	if _zona_velha(px, py): return B_NADA
	if absf(px - rio_x(py)) < rio_meia(py) + 45.0: return B_NADA
	for ci in cidades.size():
		var c = cidades[ci]
		var dx: float = px - c.x
		var dy: float = py - c.y
		var R: float = c.raio
		if absf(dx) > R * 1.6 or absf(dy) > R * 1.6: continue
		var d := pow(pow(absf(dx), 3.0) + pow(absf(dy), 3.0), 1.0 / 3.0) / R
		var th0 := atan2(dy, dx)
		var lf := 1.0
		for lb in c.lob2:                           # a mancha urbana cresce ao longo das estradas
			var dl: float = wrapf(th0 - lb[0], -PI, PI) / lb[2]
			lf += lb[1] * 1.3 * exp(-dl * dl)
		d = d / lf + (ruido(px / 420.0, py / 420.0, semente + 11) - 0.5) * 0.46 + (ruido(px / 140.0, py / 140.0, semente + 17) - 0.5) * 0.14
		if d > 1.08: continue
		var s := atan2(dy, dx) + (ruido(px / 500.0, py / 500.0, semente + 14) - 0.5) * 0.9
		match c.tipo:
			"velha_rio":
				# industrial na margem leste, ao longo da rodovia; periferia ao sul e na franja; o resto é bairro novo
				if s > -0.6 and s < 0.9 and d > 0.5: return B_INDUSTRIAL
				if s >= 0.9 and d > 0.75: return B_PERIFERIA
				if d > 0.95:
					if ruido(px / 300.0, py / 300.0, semente + 13) > 0.3: return B_PERIFERIA
					continue
				return B_NOVO
			"planalto":
				if s > 0.5 and s < 2.3 and d > 0.5: return B_INDUSTRIAL
				if (s > 2.5 or s < -2.4) and d > 0.6: return B_PERIFERIA
				if d > 1.0: continue
				return B_NOVO
			"montanha":
				var dd2: float = sqrt(pow(dx / 1.0, 2.0) + pow(dy / 0.75, 2.0)) / R + (ruido(px / 300.0, py / 300.0, semente + 19) - 0.5) * 0.3
				if dd2 > 1.0 or altura(px, py) > 28.0: continue
				if dd2 > 0.55 or absf(dy) > 330.0: return B_PERIFERIA       # bairros informais sobem as encostas
				return B_NOVO                                                # avenidas no fundo do vale
			_:
				if d < 0.6: return B_NOVO
				if d < 0.95 and ruido(px / 200.0, py / 200.0, semente + 16) > 0.35: return B_PERIFERIA
	return B_NADA

func macros_do_pedaco(p: Vector2i) -> PackedByteArray:
	if macros_cache.has(p): return macros_cache[p]
	var m := PackedByteArray()
	m.resize(MACRO_N * MACRO_N)
	for my in MACRO_N:
		for mx in MACRO_N:
			m[my * MACRO_N + mx] = bairro_macro(p.x * MACRO_N + mx, p.y * MACRO_N + my)
	if not _congelado: macros_cache[p] = m      # depois do resumo o cache não cresce (threads só leem)
	return m

func _perto_de_algo(p: Vector2i) -> bool:
	var cx := (p.x + 0.5) * PED
	var cy := (p.y + 0.5) * PED
	for c in cidades:
		if absf(cx - c.x) < c.raio * 1.6 + PED and absf(cy - c.y) < c.raio * 1.6 + PED: return true
	for v in vilas_perto(cx, cy):
		if absf(cx - v.x) < v.raio * 2.6 + PED and absf(cy - v.y) < v.raio * 2.6 + PED: return true
	if absf(cx - (aero.x0 + aero.x1) * 0.5) < 1300.0 and absf(cy - aero.y - 100.0) < 400.0: return true
	if absf(cx - porto.x) < porto.hx0 + PED and cy > porto.y - 700.0 - PED and cy < porto.y + PED: return true
	var rf = porto.ref
	if cx > rf.x0 - PED and cx < rf.x1 + PED and cy > rf.y0 - PED and cy < rf.y1 + PED: return true
	return false

# ---------- terreno ----------
func planura(x: float, y: float) -> float:
	var f := 1.0
	for c in cidades:
		var dx: float = x - c.x
		var dy: float = y - c.y
		if absf(dx) > c.p1 or absf(dy) > c.p1: continue
		f = minf(f, smoothstep(c.p0, c.p1, sqrt(dx * dx + dy * dy)))
	for v in vilas_perto(x, y):
		if absf(x - v.x) > 800.0 or absf(y - v.y) > 800.0: continue
		f = minf(f, smoothstep(300.0, 800.0, sqrt((x - v.x) * (x - v.x) + (y - v.y) * (y - v.y))))
	f = minf(f, smoothstep(450.0, 900.0, absf(x - rio_x(y))))
	f = minf(f, smoothstep(500.0, 900.0, _dist_seg(x, y, aero.x0, aero.y, aero.x1, aero.y)))
	f = minf(f, smoothstep(0.0, 1500.0, costa_y(x) - y))          # litoral plano
	var rf = porto.ref
	if x > rf.x0 - 900.0 and x < rf.x1 + 900.0 and y > rf.y0 - 900.0 and y < rf.y1 + 900.0:
		f = minf(f, smoothstep(0.0, 800.0, maxf(maxf(rf.x0 - x, x - rf.x1), maxf(rf.y0 - y, y - rf.y1))))
	return f

func altura(x: float, y: float) -> float:
	var h := fbm(x / 3000.0, y / 3000.0, semente + 5)
	var m := clampf((h - 0.56) * 4.0, 0.0, 1.0)
	var reg := 1.0 + 0.45 * smoothstep(9000.0, 4000.0, y) - 0.85 * smoothstep(14000.0, 18500.0, y)       # norte mais alto, sul quase liso
	var alt := m * m * (3.0 - 2.0 * m) * 200.0 * (0.6 + 0.8 * ruido(x / 700.0, y / 700.0, semente + 6)) * reg
	for mo in morros:
		if absf(x - mo.x) > mo.r or absf(y - mo.y) > mo.r: continue
		var d: float = sqrt((x - mo.x) * (x - mo.x) + (y - mo.y) * (y - mo.y)) / mo.r
		if d < 1.0:
			var q: float = 1.0 - d * d
			alt = maxf(alt, q * q * mo.h * (0.8 + 0.4 * ruido(x / 300.0, y / 300.0, semente + 7)))
	alt *= planura(x, y)
	for t in tells:                       # colina da cidadela: topo plano de 30 m e escarpa
		var ex: float = (x - t.x) / t.rx
		var ey: float = (y - t.y) / t.ry
		if absf(ex) < 1.8 and absf(ey) < 1.8:
			alt += t.h * smoothstep(1.35, 1.0, cid_rho(t.cid, x, y))
	if not plato.is_empty():
		var px: float = x - plato.x
		var py: float = y - plato.y
		if absf(px) < plato.r1 and absf(py) < plato.r1:
			alt += plato.h * smoothstep(plato.r1, plato.r0, sqrt(px * px + py * py))
	var dc: float = y - costa_y(x)                  # mar: o fundo desce logo depois da praia
	if dc > -40.0: alt = lerpf(alt, -4.0 - 22.0 * smoothstep(40.0, 700.0, dc), smoothstep(-40.0, 70.0, dc))
	return alt

func agua_em(x: float, y: float) -> bool:
	return absf(x - rio_x(y)) < rio_meia(y) or y > costa_y(x)

# tipo de solo (visual e de campo) num ponto; usado por pedaco.gd e pela tela
func solo_em(x: float, y: float, h: float = -1.0) -> int:
	var dcm: float = y - costa_y(x)
	if dcm > 0.0: return SOLO_AGUA
	if dcm > -26.0: return SOLO_PRAIA
	var dx := x - rio_x(y)
	var adx := absf(dx)
	var mw := rio_meia(y)
	if adx < mw: return SOLO_AGUA
	if adx < mw + 250.0: return SOLO_MARGEM
	if adx < mw + 420.0 and ruido(x / 200.0, y / 200.0, semente + 21) > 0.25: return SOLO_CAMPO
	for v in vilas_perto(x, y):
		if absf(x - v.x) > 1500.0 or absf(y - v.y) > 1500.0: continue
		var da: float = dist_polilinha(x, y, v.agua)
		var d: float = sqrt((x - v.x) * (x - v.x) + (y - v.y) * (y - v.y))
		var fo := 0.4 if v.get("oasis", false) else 1.0                 # oásis: roça pequena
		if da < 7.0: return SOLO_LEITO
		if da < 150.0 * fo and d > v.raio * 1.1: return SOLO_CAMPO      # roça colada à água, nunca em cima da vila
		if d > v.raio + 20.0 and d < 480.0 * fo and ruido(x / 120.0, y / 120.0, semente + 22) > 0.4: return SOLO_CAMPO
	if h < 0.0: h = altura(x, y)
	return SOLO_ROCHA if h > 50.0 else SOLO_AREIA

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
			_registra_seg(PackedFloat64Array([pts[i], pts[i + 1], pts[i + 2], pts[i + 3], e.meia, _classe_cod(e.classe)]))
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
				# o resumo amostra 1 quarteirão em cada 4 (25 de 100): é o que torna o país barato; o pedaço detalhado refaz tudo
				var cont := [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
				for my in range(0, MACRO_N, 2):
					for mx in range(0, MACRO_N, 2):
						cont[bairro_macro(px * MACRO_N + mx, py * MACRO_N + my)] += 1
				var melhor := 0
				for b in range(1, 12):
					if cont[b] > melhor: melhor = cont[b]; dom = b
				if melhor < 2: dom = B_NADA
			bairro[i] = dom
			var cmax := -1e18
			var cmin := 1e18
			for k in 5:
				var cyk := costa_y(px * PED + k * 125.0)
				cmax = maxf(cmax, cyk); cmin = minf(cmin, cyk)
			if cmin < (py + 1) * PED: f |= F_MAR
			var h := altura(cx, cy)
			var t := T_DESERTO
			if py * PED >= cmax: t = T_MAR
			elif dom != B_NADA: t = T_URBANO
			elif absf(cx - rio_x(cy)) < 330.0: t = T_MARGEM
			elif h > 50.0: t = T_MORRO; f |= F_MORRO
			elif solo_em(cx, cy, h) == SOLO_CAMPO or _perto_agua_vila(cx, cy): t = T_ROCA; f |= F_ROCA
			terreno[i] = t
			flags[i] = f

func _perto_agua_vila(x: float, y: float, r: float = 320.0) -> bool:
	for v in vilas_perto(x, y):
		if absf(x - v.x) > 1600.0 + r or absf(y - v.y) > 1600.0 + r: continue
		if dist_polilinha(x, y, v.agua) < r: return true
	return false

# direção (unitária) da água mais perto de um ponto: leito/canal de vila ou o rio. As roças alinham os muros por ela.
func dir_agua(x: float, y: float) -> Vector2:
	var md: float = absf(x - rio_x(y)) - rio_meia(y)
	var dxr: float = rio_x(y + 10.0) - rio_x(y - 10.0)
	var melhor := Vector2(dxr, 20.0).normalized()
	for v in vilas_perto(x, y):
		if absf(x - v.x) > 1600.0 or absf(y - v.y) > 1600.0: continue
		var pts: PackedFloat64Array = v.agua
		var i := 0
		while i + 3 < pts.size():
			var d := _dist_seg(x, y, pts[i], pts[i + 1], pts[i + 2], pts[i + 3])
			if d < md:
				md = d
				melhor = Vector2(pts[i + 2] - pts[i], pts[i + 3] - pts[i + 1]).normalized()
			i += 2
	return melhor

func _classe_cod(cl: String) -> float:
	match cl:
		"rua", "eixo", "rampa", "caminho", "anel_int": return 1.0
		"pista", "barragem": return 2.0
	return 0.0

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
				T_MAR: grafo.set_point_solid(Vector2i(x, y), true)
			if f & F_MAR: w *= 1.4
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
