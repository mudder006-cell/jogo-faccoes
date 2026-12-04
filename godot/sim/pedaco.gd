extends "res://sim/mapa.gd"
# Um pedaço detalhado do país: 500 x 500 m, 250 x 250 células de 2 m, no MESMO formato do bairro de teste
# (tipo, predio, andares, altura, material, resistência, covers, grade A*, raio3...), porque herda de mapa.gd.
# O combate (sim/mundo.gd) roda num pedaço sem mudança: Mundo.new(sem, sem_combate, null, pedaco).
# Todas as coordenadas aqui são LOCAIS (0..500 m): o pedaço sabe onde fica no país por `ped` (Vector2i).
# Determinístico: depende só de (semente do país, ped). Não depende da ordem em que os pedaços são gerados.
const GP = preload("res://sim/gerador_pais.gd")

const AGUA := 10        # célula de rio: não anda, bala passa (mapa.gd trata o que não conhece como livre para o raio)

const E_CASA := "casa"
const E_PATIO := "casa de pátio"
const E_TORRE := "torre de barro"
const E_PREDIO := "prédio"
const E_GALPAO := "galpão"
const E_SILO := "silo"
const E_MESQUITA := "mesquita"
const E_MINARETE := "minarete"
const E_SOUK := "mercado coberto"
const E_VILA := "casa da vila"
const E_BARRACO := "barraco"

var pais
var ped := Vector2i.ZERO
var gx0 := 0.0               # canto do pedaço em metros globais (só para conta em 64 bits)
var gy0 := 0.0
var solo := PackedByteArray()      # tipo de solo por célula (visual): GP.SOLO_*
var arvores: Array = []            # copas (Vector2i de célula), só visual: não bloqueiam nada
var macros := PackedByteArray()    # bairro de cada quarteirão de 50 m (10 x 10)
var contagem := {}                 # bairro -> prédios
var contagem_tipo := {}            # tipo de edifício -> prédios
var t_gera_ms := 0.0
var _bairro_atual := 0
var _reservado := {}               # macros ocupados por mesquita/souk (índice 0..99)

func _init(p_pais, p_ped: Vector2i) -> void:
	super(p_pais.semente, false)
	pais = p_pais
	ped = p_ped
	n = GP.PED_CEL
	gx0 = ped.x * GP.PED
	gy0 = ped.y * GP.PED
	var t0 := Time.get_ticks_usec()
	_gera_pedaco()
	t_gera_ms = (Time.get_ticks_usec() - t0) / 1000.0

# ---------- utilidades de montagem ----------
func _obs(x: int, y: int, t: int, alt: float) -> bool:
	if x < 0 or y < 0 or x >= n or y >= n: return false
	var i := y * n + x
	if tipo[i] != CHAO: return false
	tipo[i] = t
	altura_cel[i] = alt
	return true

func _livre(r: Rect2i) -> bool:
	if r.position.x < 0 or r.position.y < 0 or r.end.x > n or r.end.y > n: return false
	for y in range(r.position.y, r.end.y):
		var o := y * n
		for x in range(r.position.x, r.end.x):
			if tipo[o + x] != CHAO: return false
	return true

func _ruas(r: Rect2i) -> void:      # CHAO vira RUA
	for y in range(maxi(r.position.y, 0), mini(r.end.y, n)):
		var o := y * n
		for x in range(maxi(r.position.x, 0), mini(r.end.x, n)):
			if tipo[o + x] == CHAO: tipo[o + x] = RUA

func _sorteia_mat(pb: float, pt: float) -> int:     # prob. bloco, tijolo; resto concreto
	var r := rng.randf()
	if r < pb: return MAT_BLOCO
	if r < pb + pt: return MAT_TIJOLO
	return MAT_CONCRETO

func _predio(r: Rect2i, andares: int, mat: int, te: String, jan: float, patio: Rect2i = Rect2i(), portas: int = 1, solido: bool = false) -> int:
	var id := edificios.size()
	var ed := {"mat": mat, "id": id, "rect": r, "andares": andares, "cor": rng.randi_range(0, CORES.size() - 1),
		"portas": [], "janelas": [], "lote": r, "tipo_ed": te, "patio": patio, "bairro": _bairro_atual}
	var alt := PE * andares
	var tem_patio := patio.size.x > 0 and patio.size.y > 0
	var x0 := r.position.x
	var y0 := r.position.y
	var x1 := r.end.x - 1
	var y1 := r.end.y - 1
	for y in range(y0, y1 + 1):
		var o := y * n
		for x in range(x0, x1 + 1):
			var i := o + x
			predio[i] = id
			if tem_patio and patio.has_point(Vector2i(x, y)):
				tipo[i] = CHAO; altura_cel[i] = 0.0; andares_cel[i] = 0; solo[i] = GP.SOLO_PATIO
				continue
			var borda := solido or x == x0 or y == y0 or x == x1 or y == y1
			tipo[i] = PAREDE if borda else PISO
			altura_cel[i] = alt
			andares_cel[i] = andares
			solo[i] = GP.SOLO_TERRA
	edificios.append(ed)
	if not solido:
		for k in portas: _porta(ed)
		# janelas em células alternadas do perímetro
		var per: Array = []
		for x in range(x0 + 1, x1): per.append(Vector2i(x, y0)); per.append(Vector2i(x, y1))
		for y in range(y0 + 1, y1): per.append(Vector2i(x0, y)); per.append(Vector2i(x1, y))
		for c in per:
			var i2: int = c.y * n + c.x
			if tipo[i2] == PAREDE and ((c.x + c.y) % 2 == 0) and rng.randf() < jan:
				var perto := false
				for pc in ed.portas:
					if Vector2(c).distance_to(Vector2(pc)) <= 1.5: perto = true; break
				if not perto:
					tipo[i2] = JANELA
					ed.janelas.append(c)
	var b: int = _bairro_atual
	contagem[b] = contagem.get(b, 0) + 1
	contagem_tipo[te] = contagem_tipo.get(te, 0) + 1
	return id

func _porta(ed: Dictionary) -> void:
	var r: Rect2i = ed.rect
	var x0 := r.position.x
	var y0 := r.position.y
	var x1 := r.end.x - 1
	var y1 := r.end.y - 1
	var lados := [0, 1, 2, 3]
	for i in range(3, 0, -1):
		var j := rng.randi_range(0, i)
		var t = lados[i]; lados[i] = lados[j]; lados[j] = t
	for lado in lados:
		var cands: Array = []
		if lado < 2:
			var y := y0 if lado == 0 else y1
			var fy := y - 1 if lado == 0 else y + 1
			for x in range(x0 + 1, x1):
				if fy >= 0 and fy < n and tipo[fy * n + x] in [CHAO, RUA] and tipo[y * n + x] == PAREDE: cands.append(Vector2i(x, y))
		else:
			var x := x0 if lado == 2 else x1
			var fx := x - 1 if lado == 2 else x + 1
			for y in range(y0 + 1, y1):
				if fx >= 0 and fx < n and tipo[y * n + fx] in [CHAO, RUA] and tipo[y * n + x] == PAREDE: cands.append(Vector2i(x, y))
		if cands.is_empty(): continue
		var pc: Vector2i = cands[rng.randi_range(0, cands.size() - 1)]
		tipo[pc.y * n + pc.x] = PORTA
		ed.portas.append(pc)
		return

func _muro_anel(r: Rect2i, buraco: int, lado_portao: int, prob: float = 1.0) -> void:
	# muro baixo em volta de r, com um portão de `buraco` células num dos lados
	var x0 := r.position.x
	var y0 := r.position.y
	var x1 := r.end.x - 1
	var y1 := r.end.y - 1
	var meio_x := (x0 + x1) / 2
	var meio_y := (y0 + y1) / 2
	for x in range(x0, x1 + 1):
		if rng.randf() > prob: continue
		if not (lado_portao == 0 and absi(x - meio_x) < buraco): _obs(x, y0, MURO, 1.2)
		if not (lado_portao == 1 and absi(x - meio_x) < buraco): _obs(x, y1, MURO, 1.2)
	for y in range(y0 + 1, y1):
		if rng.randf() > prob: continue
		if not (lado_portao == 2 and absi(y - meio_y) < buraco): _obs(x0, y, MURO, 1.2)
		if not (lado_portao == 3 and absi(y - meio_y) < buraco): _obs(x1, y, MURO, 1.2)

# ---------- geração do pedaço ----------
func _gera_pedaco() -> void:
	rng.seed = GP.hash3(pais.semente, ped.x, ped.y)
	var total := n * n
	tipo.resize(total); tipo.fill(CHAO)
	predio.resize(total); predio.fill(-1)
	altura_cel.resize(total); altura_cel.fill(0.0)
	andares_cel.resize(total); andares_cel.fill(0)
	mat_cel.resize(total); mat_cel.fill(0)
	res_cel.resize(total); res_cel.fill(0.0)
	solo.resize(total)
	versao = 0
	edificios.clear(); quarteiroes.clear(); covers.clear(); cover_em.clear(); cover_bucket.clear()
	contagem.clear(); contagem_tipo.clear(); arvores.clear(); _reservado.clear()
	macros = pais.macros_do_pedaco(ped)
	for my in GP.MACRO_N:
		for mx in GP.MACRO_N:
			quarteiroes.append(Rect2i(mx * GP.MACRO_CEL + 4, my * GP.MACRO_CEL + 4, 21, 21))
	var f: int = pais.flags[ped.y * pais.nc + ped.x]
	_solo_base(f)
	_rio()
	_estradas()
	_urbano()
	_rural(f)
	_gera_materiais()
	_gera_covers()
	_gera_astar()

func _solo_base(f: int) -> void:
	var cx := gx0 + GP.PED * 0.5
	var cy := gy0 + GP.PED * 0.5
	var h: float = pais.altura(cx, cy)
	var base: int = GP.SOLO_ROCHA if h > 35.0 else GP.SOLO_AREIA
	if pais.bairro[ped.y * pais.nc + ped.x] != GP.B_NADA: base = GP.SOLO_TERRA
	solo.fill(base)
	if f & (GP.F_ROCA | GP.F_RIO | GP.F_MORRO) or true:
		# amostra a cada 5 células (10 m) só onde há algo a pintar
		var perto: bool = (f & (GP.F_ROCA | GP.F_RIO)) != 0 or pais.dist_polilinha(cx, cy, pais.uadi) < 600.0
		if f & GP.F_MORRO: perto = true
		if perto:
			for by in n / 5:
				for bx in n / 5:
					var s: int = pais.solo_em(gx0 + (bx * 5 + 2.5) * 2.0, gy0 + (by * 5 + 2.5) * 2.0)
					if s == GP.SOLO_AGUA: s = GP.SOLO_MARGEM
					if s != base:
						for yy in 5:
							var o := (by * 5 + yy) * n + bx * 5
							for xx in 5: solo[o + xx] = s

func _rio() -> void:
	if not (pais.flags[ped.y * pais.nc + ped.x] & GP.F_RIO): return
	for y in n:
		var gy := gy0 + (y + 0.5) * 2.0
		var xr: float = pais.rio_x(gy) - gx0
		var mw: float = pais.rio_meia(gy)
		if xr + mw + 260.0 < 0.0 or xr - mw - 260.0 > GP.PED: continue
		var o := y * n
		var xa := maxi(0, int(ceil((xr - mw) / 2.0 - 0.5)))
		var xb := mini(n - 1, int(floor((xr + mw) / 2.0 - 0.5)))
		for x in range(xa, xb + 1):
			tipo[o + x] = AGUA
			solo[o + x] = GP.SOLO_AGUA
		var xm0 := maxi(0, int(ceil((xr - mw - 250.0) / 2.0 - 0.5)))
		var xm1 := mini(n - 1, int(floor((xr + mw + 250.0) / 2.0 - 0.5)))
		for x in range(xm0, xm1 + 1):
			if tipo[o + x] != AGUA: solo[o + x] = GP.SOLO_MARGEM

func _estradas() -> void:
	for s in pais.seg_por_ped.get(ped, []):
		var meia: float = s[4]
		var ax: float = s[0] - gx0
		var ay: float = s[1] - gy0
		var bx: float = s[2] - gx0
		var by: float = s[3] - gy0
		var c0x := maxi(0, int(floor((minf(ax, bx) - meia) / 2.0)))
		var c1x := mini(n - 1, int(ceil((maxf(ax, bx) + meia) / 2.0)))
		var c0y := maxi(0, int(floor((minf(ay, by) - meia) / 2.0)))
		var c1y := mini(n - 1, int(ceil((maxf(ay, by) + meia) / 2.0)))
		var dx := bx - ax
		var dy := by - ay
		var l2 := dx * dx + dy * dy
		for y in range(c0y, c1y + 1):
			for x in range(c0x, c1x + 1):
				var px := x * 2.0 + 1.0
				var py := y * 2.0 + 1.0
				var t := 0.0
				if l2 > 0.0: t = clampf(((px - ax) * dx + (py - ay) * dy) / l2, 0.0, 1.0)
				var qx := ax + t * dx - px
				var qy := ay + t * dy - py
				if qx * qx + qy * qy <= meia * meia:
					var i := y * n + x
					if tipo[i] == AGUA: solo[i] = GP.SOLO_PONTE
					if tipo[i] == CHAO or tipo[i] == AGUA:
						tipo[i] = RUA
	for r in pais.rot_por_ped.get(ped, []):
		var rx: float = r.x - gx0
		var ry: float = r.y - gy0
		var rr: float = r.r
		var c0x := maxi(0, int(floor((rx - rr) / 2.0)))
		var c1x := mini(n - 1, int(ceil((rx + rr) / 2.0)))
		var c0y := maxi(0, int(floor((ry - rr) / 2.0)))
		var c1y := mini(n - 1, int(ceil((ry + rr) / 2.0)))
		for y in range(c0y, c1y + 1):
			for x in range(c0x, c1x + 1):
				var d := sqrt((x * 2.0 + 1.0 - rx) * (x * 2.0 + 1.0 - rx) + (y * 2.0 + 1.0 - ry) * (y * 2.0 + 1.0 - ry))
				var i := y * n + x
				if d < rr - 8.0:
					if tipo[i] == RUA or tipo[i] == CHAO: tipo[i] = CHAO; solo[i] = GP.SOLO_PRACA     # ilha da rotatória
				elif d <= rr:
					if tipo[i] == CHAO or tipo[i] == AGUA: tipo[i] = RUA

# ---------- bairros ----------
func _urbano() -> void:
	var tem_velha := false
	var tem_ind := {}
	for i in 100:
		if macros[i] == GP.B_VELHA or macros[i] == GP.B_RUINA: tem_velha = true
	var c = pais.cidades[0]
	# macros reservados à mesquita e ao mercado coberto (se caem neste pedaço)
	for k in ["mesq", "souk"]:
		var m: Vector2i = c[k] - ped * GP.MACRO_N
		if m.x >= 0 and m.y >= 0 and m.x < 10 and m.y < 10: _reservado[m.y * 10 + m.x] = k
	# ruas das macros que usam grade (bairro novo, industrial em grupo, periferia)
	for my in GP.MACRO_N:
		for mx in GP.MACRO_N:
			var b: int = macros[my * 10 + mx]
			var R := Rect2i(mx * 25, my * 25, 25, 25)
			_bairro_atual = b
			match b:
				GP.B_NOVO: _macro_novo(R, mx, my)
				GP.B_INDUSTRIAL: _macro_industrial(R, mx, my)
				GP.B_PERIFERIA: _macro_periferia(R)
				GP.B_VILA: _macro_vila(R, mx, my)
				GP.B_RUINA: _macro_ruina(R)
	if tem_velha:
		_bairro_atual = GP.B_VELHA
		_reservadas_velha()
		_bsp(Rect2i(2, 2, n - 4, n - 4), 0)
		# vãos que sobraram nas macros da cidade velha viram beco (RUA)
		for my in GP.MACRO_N:
			for mx in GP.MACRO_N:
				if macros[my * 10 + mx] == GP.B_VELHA:
					for y in range(my * 25, my * 25 + 25):
						var o := y * n
						for x in range(mx * 25, mx * 25 + 25):
							if tipo[o + x] == CHAO and predio[o + x] < 0: tipo[o + x] = RUA
	_carros()

func _carros() -> void:
	var cont := 0
	for i in 100:
		var b: int = macros[i]
		if b == GP.B_NOVO or b == GP.B_INDUSTRIAL: cont += 1
	var tent := 0
	var feitos := 0
	var alvo := cont * 2
	while feitos < alvo and tent < 600:
		tent += 1
		var mi := rng.randi_range(0, 99)
		if macros[mi] != GP.B_NOVO and macros[mi] != GP.B_INDUSTRIAL: continue
		var x := (mi % 10) * 25 + rng.randi_range(0, 3)
		var y := (mi / 10) * 25 + rng.randi_range(1, 22)
		if rng.randf() < 0.5:
			x = (mi % 10) * 25 + rng.randi_range(1, 22)
			y = (mi / 10) * 25 + rng.randi_range(0, 3)
		if x < n - 3 and y < n - 3 and tipo[y * n + x] == RUA and tipo[y * n + x + 1] == RUA and tipo[(y + 1) * n + x] == RUA:
			tipo[y * n + x] = CARRO; tipo[y * n + x + 1] = CARRO
			altura_cel[y * n + x] = 1.4; altura_cel[y * n + x + 1] = 1.4
			feitos += 1

func _dentro(r: Rect2i, B: Rect2i) -> Rect2i:
	var q := r.intersection(B)
	return q if q.size.x >= 6 and q.size.y >= 6 else Rect2i()

func _constroi_moderno(r: Rect2i, B: Rect2i, a0: int, a1: int, pb: float, pt: float) -> void:
	var q := _dentro(r, B)
	if q.size.x > 0 and _livre(q): _predio(q, rng.randi_range(a0, a1), _sorteia_mat(pb, pt), E_PREDIO, 0.85)

func _macro_novo(R: Rect2i, mx: int, my: int) -> void:
	# superquadras: a cada 6 quarteirões (300 m) uma avenida de 20 m; ruas locais de 8 m
	var aw := 10 if (ped.x * 10 + mx) % 6 == 0 else 4
	var ah := 10 if (ped.y * 10 + my) % 6 == 0 else 4
	_ruas(Rect2i(R.position.x, R.position.y, 25, ah))
	_ruas(Rect2i(R.position.x, R.position.y, aw, 25))
	var B := Rect2i(R.position.x + aw, R.position.y + ah, 25 - aw, 25 - ah)
	var bx := R.position.x + 4
	var by := R.position.y + 4
	var rr := rng.randf()
	if rr < 0.08:
		for k in 6: _obs(bx + rng.randi_range(1, 19), by + rng.randi_range(1, 19), ENTULHO, 0.8)
		return
	if rr < 0.45:
		for k in 2: _constroi_moderno(Rect2i(bx + 1, by + 1 + k * 11, 19, 9), B, 4, 8, 0.15, 0.25)
	elif rr < 0.72:
		_constroi_moderno(Rect2i(bx + 4, by + 4, 13, 13), B, 6, 8, 0.0, 0.0)
		for k in 4: _obs(bx + rng.randi_range(1, 19), by + (1 if k % 2 == 0 else 19), ENTULHO, 0.8)
	else:
		for k in 4:
			if rng.randf() < 0.2: continue
			_constroi_moderno(Rect2i(bx + (k % 2) * 11 + 1, by + (k / 2) * 11 + 1, 9, 9), B, 3, 6, 0.2, 0.3)

func _macro_industrial(R: Rect2i, mx: int, my: int) -> void:
	var ax := mx - (mx % 2)
	var ay := my - (my % 2)
	var grupo := true
	for dy in 2:
		for dx in 2:
			if macros[(ay + dy) * 10 + ax + dx] != GP.B_INDUSTRIAL: grupo = false
	if grupo:
		if mx != ax or my != ay: return
		var G := Rect2i(ax * 25, ay * 25, 50, 50)
		_ruas(Rect2i(G.position.x, G.position.y, 50, 6))
		_ruas(Rect2i(G.position.x, G.position.y, 6, 50))
		var Y := Rect2i(G.position.x + 7, G.position.y + 7, 42, 42)
		_muro_anel(Y.grow(0), 2, rng.randi_range(0, 3))
		var g1 := Rect2i(Y.position.x + 2, Y.position.y + 2, rng.randi_range(26, 32), rng.randi_range(12, 16))
		if _livre(g1): _predio(g1, 1, MAT_MADEIRA if rng.randf() < 0.6 else MAT_BLOCO, E_GALPAO, 0.25, Rect2i(), 3)
		var g2 := Rect2i(Y.position.x + 2, Y.position.y + 22, rng.randi_range(14, 20), rng.randi_range(10, 14))
		if _livre(g2): _predio(g2, 1, MAT_BLOCO, E_GALPAO, 0.3, Rect2i(), 2)
		var silo := Rect2i(Y.position.x + 33, Y.position.y + 24, 5, 5)
		if _livre(silo): _predio(silo, 4, MAT_CONCRETO, E_SILO, 0.0, Rect2i(), 0, true)
		for k in rng.randi_range(5, 9):          # pilhas de contêineres (lataria) e paletes
			var cx := Y.position.x + rng.randi_range(24, 38)
			var cy := Y.position.y + rng.randi_range(2, 20)
			var horiz := rng.randf() < 0.5
			for j in 3:
				_obs(cx + (j if horiz else 0), cy + (0 if horiz else j), CARRO, 1.4)
		for k in 8: _obs(Y.position.x + rng.randi_range(1, 40), Y.position.y + rng.randi_range(1, 40), ENTULHO, 0.8)
	else:
		_ruas(Rect2i(R.position.x, R.position.y, 25, 4))
		_ruas(Rect2i(R.position.x, R.position.y, 4, 25))
		var g := Rect2i(R.position.x + 5, R.position.y + 6, rng.randi_range(14, 18), rng.randi_range(9, 12))
		if _livre(g): _predio(g, 1, MAT_MADEIRA, E_GALPAO, 0.25, Rect2i(), 2)

func _macro_periferia(R: Rect2i) -> void:
	if rng.randf() < 0.7:
		_ruas(Rect2i(R.position.x, R.position.y, 25, 3))
		_ruas(Rect2i(R.position.x, R.position.y, 3, 25))
	var ncasas: int = [0, 0, 1, 1, 2, 3][rng.randi_range(0, 5)]
	for k in ncasas:
		for t in 6:
			var w := rng.randi_range(5, 8)
			var h := rng.randi_range(4, 6)
			var r := Rect2i(R.position.x + rng.randi_range(4, 24 - w), R.position.y + rng.randi_range(4, 24 - h), w, h)
			if not _livre(r.grow(1)): continue
			var rm := rng.randf()
			_predio(r, 1 if rng.randf() < 0.8 else 2, MAT_BLOCO if rm < 0.5 else (MAT_MADEIRA if rm < 0.8 else MAT_TIJOLO), E_BARRACO if rm >= 0.5 and rm < 0.8 else E_CASA, 0.5)
			if rng.randf() < 0.5: _muro_anel(r.grow(2), 2, rng.randi_range(0, 3), 0.7)
			break
	for k in rng.randi_range(2, 8): _obs(R.position.x + rng.randi_range(3, 24), R.position.y + rng.randi_range(3, 24), ENTULHO, 0.8)

func _macro_ruina(R: Rect2i) -> void:
	for k in 40:
		var x := R.position.x + rng.randi_range(0, 24)
		var y := R.position.y + rng.randi_range(0, 24)
		if _obs(x, y, ENTULHO, 0.8) and rng.randf() < 0.5:
			var horiz := rng.randf() < 0.5
			for j in range(1, rng.randi_range(2, 5)):
				_obs(x + (j if horiz else 0), y + (0 if horiz else j), MURO, 1.2)

func _macro_vila(R: Rect2i, mx: int, my: int) -> void:
	var v = pais.vilas[0]
	var vm := Vector2i(int(floor(v.x / GP.MACRO_M)), int(floor(v.y / GP.MACRO_M))) - ped * GP.MACRO_N
	if mx == vm.x and my == vm.y:
		_mesquita_pequena(R)
		return
	if rng.randf() < 0.12: return           # lote vazio: aglomerado irregular
	var aw := rng.randi_range(16, 21)
	var ah := rng.randi_range(16, 21)
	var anel := Rect2i(R.position.x + rng.randi_range(1, 24 - aw), R.position.y + rng.randi_range(1, 24 - ah), aw, ah)
	_muro_anel(anel, 2, rng.randi_range(0, 3))
	var qs := [0, 1, 2, 3]
	for i in range(3, 0, -1):
		var j := rng.randi_range(0, i)
		var t = qs[i]; qs[i] = qs[j]; qs[j] = t
	var ncasas := rng.randi_range(2, 4)
	for k in ncasas:
		var q: int = qs[k]
		var r := Rect2i(anel.position.x + 2 + (q % 2) * ((aw - 4) / 2), anel.position.y + 2 + (q / 2) * ((ah - 4) / 2), rng.randi_range(5, 7), rng.randi_range(5, 6))
		if not _livre(r): continue
		var andares: int = [1, 1, 2, 2, 3][rng.randi_range(0, 4)]
		var patio := Rect2i()
		if r.size.x >= 7 and r.size.y >= 6 and rng.randf() < 0.4:
			patio = Rect2i(r.position.x + 2, r.position.y + 2, r.size.x - 4, r.size.y - 4)
		_predio(r, andares, MAT_BLOCO if rng.randf() < 0.8 else MAT_TIJOLO, E_TORRE if andares == 3 else E_VILA, 0.45, patio)
	for k in 3: _obs(anel.position.x + rng.randi_range(2, aw - 3), anel.position.y + rng.randi_range(2, ah - 3), ENTULHO, 0.8)
	if rng.randf() < 0.5: arvores.append(Vector2i(R.position.x + rng.randi_range(5, 20), R.position.y + rng.randi_range(5, 20)))

func _mesquita_pequena(R: Rect2i) -> void:
	for y in range(R.position.y, R.position.y + 25):
		for x in range(R.position.x, R.position.x + 25):
			solo[y * n + x] = GP.SOLO_PRACA
	var r := Rect2i(R.position.x + 4, R.position.y + 6, 15, 11)
	_predio(r, 1, MAT_TIJOLO, E_MESQUITA, 0.5, Rect2i(r.position.x + 2, r.position.y + 2, 11, 4))
	_predio(Rect2i(R.position.x + 20, R.position.y + 3, 3, 3), 5, MAT_TIJOLO, E_MINARETE, 0.0, Rect2i(), 0, true)

func _reservadas_velha() -> void:
	for mi in _reservado:
		var mx: int = mi % 10
		var my: int = mi / 10
		var R := Rect2i(mx * 25, my * 25, 25, 25)
		_bairro_atual = GP.B_VELHA
		for y in range(R.position.y, R.position.y + 25):
			for x in range(R.position.x, R.position.x + 25): solo[y * n + x] = GP.SOLO_PRACA
		if _reservado[mi] == "mesq":
			# grande retângulo com pátio (sahn) e sala de oração, minarete no canto
			var r := Rect2i(R.position.x + 1, R.position.y + 3, 20, 21)
			if _livre(r): _predio(r, 1, MAT_TIJOLO, E_MESQUITA, 0.5, Rect2i(r.position.x + 2, r.position.y + 2, 16, 11), 1)
			var mi2 := Rect2i(R.position.x + 21, R.position.y + 1, 3, 3)
			if _livre(mi2): _predio(mi2, 6, MAT_TIJOLO, E_MINARETE, 0.0, Rect2i(), 0, true)
		else:
			var r2 := Rect2i(R.position.x + 1, R.position.y + 9, 19, 7)
			if _livre(r2):
				_predio(r2, 1, MAT_BLOCO, E_SOUK, 0.0, Rect2i(), 4)
				for xx in range(r2.position.x + 2, r2.end.x - 2, 3):      # barracas ao longo do corredor
					_obs(xx, r2.position.y + 2, MURO, 1.2)
					_obs(xx, r2.end.y - 3, MURO, 1.2)

# subdivisão recursiva: cidade velha com tecido contínuo, 1-3 ruas-espinha mais largas, becos de 4 m, alguns sem saída
func _bsp(r: Rect2i, prof: int) -> void:
	var w := r.size.x
	var h := r.size.y
	if w < 5 or h < 5: return
	var alvo := rng.randi_range(7, 12)
	if (w <= alvo and h <= alvo) or prof > 7:
		_folha_velha(r)
		return
	var gap := 2
	# atlas: becos de 1,5-3 m (1 célula = 2 m), ruas internas de 3-8 m, casas coladas (85-90% construído)
	if prof == 0: gap = 3
	elif prof == 1: gap = 2
	elif prof >= 2 and rng.randf() < 0.3: gap = 0      # casas coladas: beco que morre na parede
	else: gap = 1
	var longo := maxi(w, h)
	var corte := int(longo * rng.randf_range(0.38, 0.62))
	if w >= h:
		_bsp(Rect2i(r.position.x, r.position.y, corte, h), prof + 1)
		_bsp(Rect2i(r.position.x + corte + gap, r.position.y, w - corte - gap, h), prof + 1)
	else:
		_bsp(Rect2i(r.position.x, r.position.y, w, corte), prof + 1)
		_bsp(Rect2i(r.position.x, r.position.y + corte + gap, w, h - corte - gap), prof + 1)

func _folha_velha(r: Rect2i) -> void:
	var cx := r.position.x + r.size.x / 2
	var cy := r.position.y + r.size.y / 2
	var mi := (cy / 25) * 10 + (cx / 25)
	if macros[mi] != GP.B_VELHA or _reservado.has(mi): return
	if rng.randf() < 0.05: return           # praça minúscula
	var w := r.size.x
	var h := r.size.y
	if not _livre(r): return
	_bairro_atual = GP.B_VELHA
	# recuos irregulares: becos de largura variável e quinas que não alinham
	var a := 1 if rng.randf() < 0.15 else 0
	var b := 1 if rng.randf() < 0.15 else 0
	var c2 := 0
	var d2 := 0
	if w - a - c2 >= 5 and h - b - d2 >= 5:
		r = Rect2i(r.position.x + a, r.position.y + b, w - a - c2, h - b - d2)
		w = r.size.x; h = r.size.y
	if mini(w, h) <= 7 and rng.randf() < 0.3:
		_predio(r, rng.randi_range(4, 7), MAT_TIJOLO, E_TORRE, 0.6)
		return
	var andares: int = [1, 2, 2, 2, 3, 3][rng.randi_range(0, 5)]
	var rm := rng.randf()
	var mat: int = MAT_BLOCO if rm < 0.5 else (MAT_TIJOLO if rm < 0.9 else MAT_MADEIRA)
	var patio := Rect2i()
	if w >= 7 and h >= 7:
		var pw := rng.randi_range(2, mini(4, w - 4))
		var ph := rng.randi_range(2, mini(4, h - 4))
		patio = Rect2i(r.position.x + 2 + rng.randi_range(0, w - 4 - pw), r.position.y + 2 + rng.randi_range(0, h - 4 - ph), pw, ph)
	_predio(r, andares, mat, E_PATIO if patio.size.x > 0 else E_CASA, 0.35, patio)

# ---------- campo ----------
func _rural(f: int) -> void:
	var morro := (f & GP.F_MORRO) != 0
	# pedras soltas (cobertura) no deserto e, mais, nos morros
	var npedras := 220 if morro else 25
	for k in npedras:
		var x := rng.randi_range(0, n - 3)
		var y := rng.randi_range(0, n - 3)
		if solo[y * n + x] == GP.SOLO_AGUA or solo[y * n + x] == GP.SOLO_CAMPO: continue
		if _obs(x, y, ENTULHO, 0.8) and rng.randf() < 0.5: _obs(x + 1, y, ENTULHO, 0.8)
	# roças: muro baixo de terraço (com vãos), canais e árvores
	if f & GP.F_ROCA:
		for y in n:
			var gcy := ped.y * n + y
			var o := y * n
			for x in n:
				if solo[o + x] != GP.SOLO_CAMPO or tipo[o + x] != CHAO: continue
				var gcx := ped.x * n + x
				if gcy % 11 == 0 and ((gcx / 7 + GP.hash3(gcx / 7, gcy / 11, 5)) % 3) != 0:
					tipo[o + x] = MURO; altura_cel[o + x] = 1.2
		for k in 60:
			var x := rng.randi_range(2, n - 3)
			var y := rng.randi_range(2, n - 3)
			var s := solo[y * n + x]
			if (s == GP.SOLO_MARGEM or s == GP.SOLO_CAMPO) and tipo[y * n + x] == CHAO and predio[y * n + x] < 0:
				arvores.append(Vector2i(x, y))

# gera_materiais do pai usa edificios[predio[i]].mat; nada a sobrescrever. Cobertura, A* e raio3 vêm do pai.

func estatisticas() -> Dictionary:
	return {"predios": edificios.size(), "covers": covers.size(), "por_bairro": contagem, "por_tipo": contagem_tipo}
