extends "res://sim/mapa.gd"
# Um pedaço detalhado do país: 500 x 500 m, 250 x 250 células de 2 m, no MESMO formato do bairro de teste
# (tipo, predio, andares, altura, material, resistência, covers, grade A*, raio3...), porque herda de mapa.gd.
# O combate (sim/mundo.gd) roda num pedaço sem mudança: Mundo.new(sem, sem_combate, null, pedaco).
# Todas as coordenadas aqui são LOCAIS (0..500 m): o pedaço sabe onde fica no país por `ped` (Vector2i).
# Determinístico: depende só de (semente do país, ped). Não depende da ordem em que os pedaços são gerados.
const GP = preload("res://sim/gerador_pais.gd")

const DEPURA := false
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
const E_PALACIO := "palácio"
const E_MURALHA := "muralha"
const E_NAVIO := "navio"
const E_GUINDASTE := "guindaste"
const E_TANQUE := "tanque"
const E_CHAMINE := "chaminé"
const E_QUEBRAMAR := "quebra-mar"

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
var _reservado := {}               # macros reservados: índice 0..99 -> "mesq"/"souk"/"palacio"/"mesq_c"/"mesq_p"
var elev := PackedFloat32Array()   # elevação do terreno por célula (m); vazio = chão plano
var elev_base := 0.0               # altura média do pedaço (m), usada pela tela quando elev é vazio
var estat_org := {}                # distrito orgânico -> contagens (medida de % construído)
var cov_dados := PackedInt32Array()  # coberturas COMPACTAS (célula | vizinho<<16 | tipo<<18 | andar<<20); vira Dictionary só no combate
var _combate := false
var _tem_campo := false
var _relevo_vizinho := false       # o chão ao redor do pedaço (a até 250 m) tem relevo: o tiro vê o morro do vizinho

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
	contagem.clear(); contagem_tipo.clear(); arvores.clear(); _reservado.clear(); estat_org.clear()
	macros = pais.macros_do_pedaco(ped)
	for my in GP.MACRO_N:
		for mx in GP.MACRO_N:
			quarteiroes.append(Rect2i(mx * GP.MACRO_CEL + 4, my * GP.MACRO_CEL + 4, 21, 21))
	var f: int = pais.flags[ped.y * pais.nc + ped.x]
	_solo_base(f)
	_rio()
	_mar(f)
	_estradas()
	_urbano()
	_rural(f)
	_gera_materiais()
	_gera_covers()
	_elevacao()
	# a grade A* (a parte mais pesada da memória) só nasce quando alguém pede caminho ou combate

func _solo_base(f: int) -> void:
	var cx := gx0 + GP.PED * 0.5
	var cy := gy0 + GP.PED * 0.5
	var h: float = pais.altura(cx, cy)
	var base: int = GP.SOLO_ROCHA if h > 50.0 else GP.SOLO_AREIA
	solo.fill(base)
	if f & (GP.F_ROCA | GP.F_RIO | GP.F_MORRO) or true:
		# amostra a cada 5 células (10 m) só onde há algo a pintar
		var perto: bool = (f & (GP.F_ROCA | GP.F_RIO | GP.F_MAR)) != 0 or pais._perto_agua_vila(cx, cy, 1000.0)
		if f & GP.F_MORRO: perto = true
		if perto:
			for by in n / 5:
				for bx in n / 5:
					var s: int = pais.solo_em(gx0 + (bx * 5 + 2.5) * 2.0, gy0 + (by * 5 + 2.5) * 2.0)
					if s == GP.SOLO_AGUA: s = GP.SOLO_MARGEM
					if s == GP.SOLO_CAMPO: _tem_campo = true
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
					if tipo[i] == AGUA or (s.size() > 5 and s[5] >= 2.0): solo[i] = GP.SOLO_PONTE
					if tipo[i] == CHAO or tipo[i] == AGUA:
						tipo[i] = RUA
						if s.size() > 5 and s[5] == 1.0: solo[i] = GP.SOLO_TERRA
						elif solo[i] != GP.SOLO_PONTE: solo[i] = GP.SOLO_ASFALTO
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
					if tipo[i] == CHAO or tipo[i] == AGUA:
						tipo[i] = RUA
						solo[i] = GP.SOLO_ASFALTO

# ---------- bairros ----------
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

# Bairro novo: quadras de tamanhos diferentes (ruas que nascem e terminam), avenidas a ~300 m com deslocamento por cidade,
# ruas que dão pequenos desvios, lotes divididos em 1 a 3 parcelas, recuos, prédios retos, em L e com pátio, torres com
# praça, casas baixas com jardim, praças e terrenos vazios.
func _macro_novo(R: Rect2i, mx: int, my: int) -> void:
	var gmx: int = ped.x * 10 + mx
	var gmy: int = ped.y * 10 + my
	var sd: int = pais.semente
	var ox: int = GP.hash3(sd, 7, 41) % 6
	var oy: int = GP.hash3(sd, 8, 41) % 6
	var av_x: bool = (gmx + ox) % 6 == 0
	var av_y: bool = (gmy + oy) % 6 == 0
	# rua vertical na borda esquerda do quarteirão e horizontal na de cima; só existem em trechos de ~3 quarteirões
	var tem_x: bool = av_x or GP.alea(gmx, gmy / 3, 51) < 0.5
	var tem_y: bool = av_y or GP.alea(gmx / 3, gmy, 52) < 0.5
	var aw: int = 10 if av_x else 3 + GP.hash3(gmx, 0, 53) % 3
	var ah: int = 10 if av_y else 3 + GP.hash3(0, gmy, 54) % 3
	var sx: int = int(1.5 + 1.5 * sin(gmy * 0.7 + gmx * 2.3))      # a rua dá pequenos desvios, sem sair do próprio quarteirão
	var sy: int = int(1.5 + 1.5 * sin(gmx * 0.7 + gmy * 1.9))
	if not tem_x: aw = 0; sx = 0
	if not tem_y: ah = 0; sy = 0
	if aw > 0: _ruas(Rect2i(R.position.x + sx, R.position.y, aw, 25))
	if ah > 0: _ruas(Rect2i(R.position.x, R.position.y + sy, 25, ah))
	var B := Rect2i(R.position.x + sx + aw + 1, R.position.y + sy + ah + 1, 24 - sx - aw - 1, 24 - sy - ah - 1)
	if B.size.x < 8 or B.size.y < 8: return
	var kind := rng.randf()
	if kind < 0.05:
		for k in rng.randi_range(4, 10): _obs(B.position.x + rng.randi_range(0, B.size.x - 1), B.position.y + rng.randi_range(0, B.size.y - 1), ENTULHO, 0.8)
		return
	if kind < 0.09:
		_praca(B)
		return
	var grupo: float = GP.alea(gmx / 3, gmy / 3, 55)            # grupos de 3 x 3 quarteirões: centro alto ou bairro baixo
	var mult := 1.0 + (1.2 if grupo > 0.75 else (-0.4 if grupo < 0.25 else 0.0))
	var ns := rng.randi_range(1, 3)
	for P in _parcelas(B, ns): _lote_moderno(P, mult)

func _praca(B: Rect2i) -> void:
	for y in range(B.position.y, B.end.y):
		for x in range(B.position.x, B.end.x):
			if tipo[y * n + x] == CHAO: solo[y * n + x] = GP.SOLO_PRACA
	for k in rng.randi_range(5, 12):
		arvores.append(Vector2i(B.position.x + rng.randi_range(1, B.size.x - 2), B.position.y + rng.randi_range(1, B.size.y - 2)))

func _parcelas(B: Rect2i, ns: int) -> Array:
	var r: Array = [B]
	for k in ns - 1:
		var bi := 0
		var ba := 0
		for i in r.size():
			var q: Rect2i = r[i]
			if q.size.x * q.size.y > ba: ba = q.size.x * q.size.y; bi = i
		var P: Rect2i = r[bi]
		var g := rng.randi_range(0, 2)
		if P.size.x >= P.size.y:
			if P.size.x < 17: break
			var cut := rng.randi_range(7, P.size.x - 7 - g)
			r[bi] = Rect2i(P.position.x, P.position.y, cut, P.size.y)
			r.append(Rect2i(P.position.x + cut + g, P.position.y, P.size.x - cut - g, P.size.y))
		else:
			if P.size.y < 17: break
			var cut2 := rng.randi_range(7, P.size.y - 7 - g)
			r[bi] = Rect2i(P.position.x, P.position.y, P.size.x, cut2)
			r.append(Rect2i(P.position.x, P.position.y + cut2 + g, P.size.x, P.size.y - cut2 - g))
	return r

func _lote_moderno(P: Rect2i, mult: float) -> void:
	var t := rng.randf()
	var s := rng.randi_range(1, 2) if rng.randf() < 0.7 else 3      # recuo
	var Q := Rect2i(P.position.x + s, P.position.y + s, P.size.x - 2 * s, P.size.y - 2 * s)
	if Q.size.x < 5 or Q.size.y < 5: return
	var a := clampi(int(round(rng.randi_range(3, 7) * mult)), 2, 14)
	var mat := _sorteia_mat(0.12, 0.25)
	if t < 0.36:
		if _livre(Q): _predio(Q, a, mat, E_PREDIO, 0.85)
	elif t < 0.48:
		var Q2 := Q.grow(-rng.randi_range(2, 4))                    # torre recuada, com praça em volta
		if Q2.size.x >= 5 and Q2.size.y >= 5 and _livre(Q2):
			for y in range(P.position.y, P.end.y):
				for x in range(P.position.x, P.end.x):
					if tipo[y * n + x] == CHAO: solo[y * n + x] = GP.SOLO_PRACA
			_predio(Q2, clampi(rng.randi_range(8, 14) + int(mult), 8, 16), MAT_CONCRETO, E_PREDIO, 0.9)
	elif t < 0.68:
		var wh := rng.randi_range(4, maxi(4, Q.size.y / 2))         # prédio em L: duas alas
		var wl := rng.randi_range(4, maxi(4, Q.size.x / 2))
		var A1 := Rect2i(Q.position.x, Q.position.y, Q.size.x, wh)
		var A2 := Rect2i(Q.position.x, Q.position.y + wh, wl, Q.size.y - wh)
		if _livre(A1) and A2.size.y >= 4 and _livre(A2):
			_predio(A1, a, mat, E_PREDIO, 0.85)
			_predio(A2, a, mat, E_PREDIO, 0.85)
		elif _livre(Q): _predio(Q, a, mat, E_PREDIO, 0.85)
	elif t < 0.80:
		if Q.size.x >= 12 and Q.size.y >= 12 and _livre(Q):          # prédio com pátio interno
			_predio(Q, a, mat, E_PREDIO, 0.85, Rect2i(Q.position.x + 3, Q.position.y + 3, Q.size.x - 6, Q.size.y - 6), 2)
		elif _livre(Q): _predio(Q, a, mat, E_PREDIO, 0.85)
	elif t < 0.93:
		if _livre(Q):                                                 # casa baixa com jardim
			_predio(Q.grow(-1) if Q.size.x > 7 and Q.size.y > 7 else Q, rng.randi_range(1, 3), mat, E_PREDIO, 0.7)
			for k in 3: arvores.append(Vector2i(P.position.x + rng.randi_range(0, P.size.x - 1), P.position.y + rng.randi_range(0, P.size.y - 1)))
	else:
		for k in rng.randi_range(2, 5): _obs(P.position.x + rng.randi_range(0, P.size.x - 1), P.position.y + rng.randi_range(0, P.size.y - 1), CARRO, 1.4)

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

# ---------- mar, porto e refinaria ----------
func _mar(f: int) -> void:
	if not (f & GP.F_MAR): return
	for x in n:
		var cyl: float = pais.costa_y(gx0 + (x + 0.5) * 2.0) - gy0        # y local da costa
		for y in n:
			var py := (y + 0.5) * 2.0
			var i := y * n + x
			if py > cyl:
				tipo[i] = AGUA
				solo[i] = GP.SOLO_AGUA
			elif py > cyl - 26.0 and tipo[i] == CHAO:
				solo[i] = GP.SOLO_PRAIA

func _edif_estrutura(te: String, bairro: int) -> int:
	var id := edificios.size()
	edificios.append({"mat": MAT_CONCRETO, "id": id, "rect": Rect2i(0, 0, n, n), "andares": 1, "cor": 0, "portas": [], "janelas": [],
		"lote": Rect2i(0, 0, n, n), "tipo_ed": te, "patio": Rect2i(), "bairro": bairro})
	return id

# retângulo global (metros) -> células do pedaço (vazio se fora)
func _cel_rect(x0: float, y0: float, x1: float, y1: float) -> Rect2i:
	var a := Vector2i(int(floor((x0 - gx0) / 2.0)), int(floor((y0 - gy0) / 2.0)))
	var b := Vector2i(int(ceil((x1 - gx0) / 2.0)), int(ceil((y1 - gy0) / 2.0)))
	var r := Rect2i(a, b - a)
	var q := r.intersection(Rect2i(0, 0, n, n))
	return q

# quebra-mares (muralhas dentro d'água), três cais e dois navios do porto
func _porto_obras() -> void:
	var pt: Dictionary = pais.porto
	if pt.is_empty(): return
	if absf(gx0 + 250.0 - pt.x) > pt.hx0 + 800.0 or gy0 < pt.y - 800.0 or gy0 > pt.y + 1400.0: return
	var qm := -1
	var polis: Array = pt.molhes
	for pl in polis:
		var pts: PackedFloat64Array = pl
		var xmin := 1e18; var xmax := -1e18; var ymin := 1e18; var ymax := -1e18
		var k := 0
		while k < pts.size():
			xmin = minf(xmin, pts[k]); xmax = maxf(xmax, pts[k]); ymin = minf(ymin, pts[k + 1]); ymax = maxf(ymax, pts[k + 1]); k += 2
		if xmax + 10.0 < gx0 or xmin - 10.0 > gx0 + GP.PED or ymax + 10.0 < gy0 or ymin - 10.0 > gy0 + GP.PED: continue
		if qm < 0: qm = _edif_estrutura(E_QUEBRAMAR, GP.B_PORTO)
		k = 0
		while k + 3 < pts.size():
			var r := _cel_rect(minf(pts[k], pts[k + 2]) - 8.0, minf(pts[k + 1], pts[k + 3]) - 8.0, maxf(pts[k], pts[k + 2]) + 8.0, maxf(pts[k + 1], pts[k + 3]) + 8.0)
			for y in range(r.position.y, r.end.y):
				for x in range(r.position.x, r.end.x):
					var px := gx0 + (x + 0.5) * 2.0
					var py := gy0 + (y + 0.5) * 2.0
					if GP._dist_seg_s(px, py, pts[k], pts[k + 1], pts[k + 2], pts[k + 3]) <= 5.5:
						var i := y * n + x
						tipo[i] = PAREDE; altura_cel[i] = 4.0; andares_cel[i] = 1; predio[i] = qm; solo[i] = GP.SOLO_CAIS
			k += 2
	for c in pt.cais:
		var r2 := _cel_rect(c[0], c[1], c[2], c[3])
		for y in range(r2.position.y, r2.end.y):
			for x in range(r2.position.x, r2.end.x):
				var i2 := y * n + x
				if tipo[i2] == AGUA or tipo[i2] == CHAO:
					tipo[i2] = RUA; solo[i2] = GP.SOLO_CAIS
	_bairro_atual = GP.B_PORTO
	for nv in pt.navios:
		var r3 := _cel_rect(nv[0], nv[1], nv[2], nv[3])
		if r3.size.x >= 8 and r3.size.y >= 8 and r3.size.x * r3.size.y > 0:
			if r3 == _cel_rect(nv[0], nv[1], nv[2], nv[3]) and Rect2i(r3.position, r3.size).size.x > 0:
				_predio(r3, 3, MAT_LATARIA, E_NAVIO, 0.0, Rect2i(), 0, true)

func _macro_porto(R: Rect2i, mx: int, my: int) -> void:
	var gmx: int = ped.x * 10 + mx
	var gmy: int = ped.y * 10 + my
	var xc: float = (gmx + 0.5) * GP.MACRO_M
	var yc: float = (gmy + 0.5) * GP.MACRO_M
	var gd: float = pais.costa_y(xc) - yc          # metros da costa para dentro da terra
	for y in range(R.position.y, R.end.y):
		for x in range(R.position.x, R.end.x):
			if tipo[y * n + x] == CHAO: solo[y * n + x] = GP.SOLO_CAIS
	if gd < 90.0:
		# faixa do cais: guindaste a cada 150 m e pilhas de contêineres
		if gmx % 3 == 0:
			_predio(Rect2i(R.position.x + 10, R.position.y + 15, 3, 3), 9, MAT_CONCRETO, E_GUINDASTE, 0.0, Rect2i(), 0, true)
			_predio(Rect2i(R.position.x + 6, R.position.y + 4, 11, 2), 8, MAT_LATARIA, E_GUINDASTE, 0.0, Rect2i(), 0, true)
		for k in rng.randi_range(2, 5):
			var cx := R.position.x + rng.randi_range(1, 17)
			var cy := R.position.y + rng.randi_range(8, 20)
			for dy in 2:
				for dx in 5: _obs(cx + dx, cy + dy, CARRO, 2.8)
	elif gd < 300.0:
		# pátio de contêineres: blocos de 10 x 4 m, alguns empilhados, ruas largas entre eles
		for by in range(2, 22, 5):
			for bx in range(1, 23, 8):
				if rng.randf() < 0.18: continue
				var alt := 2.8 if rng.randf() < 0.5 else 5.6
				for dy in 3:
					for dx in 6: _obs(R.position.x + bx + dx, R.position.y + by + dy, CARRO, alt)
	else:
		# armazéns e ruas de serviço
		_ruas(Rect2i(R.position.x, R.position.y, 25, 4))
		_ruas(Rect2i(R.position.x, R.position.y, 4, 25))
		var g := Rect2i(R.position.x + 6, R.position.y + 6, rng.randi_range(16, 18), rng.randi_range(8, 10))
		if _livre(g): _predio(g, 1, MAT_LATARIA, E_GALPAO, 0.15, Rect2i(), 3)
		var g2 := Rect2i(R.position.x + 6, R.position.y + 17, rng.randi_range(14, 18), rng.randi_range(5, 7))
		if _livre(g2): _predio(g2, 1, MAT_LATARIA, E_GALPAO, 0.15, Rect2i(), 2)

func _macro_refinaria(R: Rect2i, mx: int, my: int) -> void:
	var gmx: int = ped.x * 10 + mx
	var gmy: int = ped.y * 10 + my
	var rf: Dictionary = pais.porto.ref
	for y in range(R.position.y, R.end.y):
		for x in range(R.position.x, R.end.x):
			if tipo[y * n + x] == CHAO: solo[y * n + x] = GP.SOLO_CAIS
	_ruas(Rect2i(R.position.x, R.position.y, 25, 3))
	_ruas(Rect2i(R.position.x, R.position.y, 3, 25))
	var kind: int = GP.hash3(gmx, gmy, 140) % 5
	if kind <= 2:
		# parque de tanques: 2 x 2 tanques de 18 m com muretas de contenção em volta
		for k in 4:
			var r := Rect2i(R.position.x + 4 + (k % 2) * 10, R.position.y + 4 + (k / 2) * 10, 8, 8)
			if _livre(r): _predio(r, 3, MAT_CONCRETO, E_TANQUE, 0.0, Rect2i(), 0, true)
		_muro_anel(Rect2i(R.position.x + 3, R.position.y + 3, 20, 20), 1, rng.randi_range(0, 3), 0.9)
	elif kind == 3:
		# unidade de processo: galpão, torres de destilação e tubulações (muretas)
		var g := Rect2i(R.position.x + 4, R.position.y + 14, 17, 8)
		if _livre(g): _predio(g, 1, MAT_BLOCO, E_GALPAO, 0.1, Rect2i(), 2)
		for k in 3:
			var r2 := Rect2i(R.position.x + 5 + k * 6, R.position.y + 5, 3, 3)
			if _livre(r2): _predio(r2, 10 + k, MAT_CONCRETO, E_CHAMINE, 0.0, Rect2i(), 0, true)
		for xx in range(R.position.x + 4, R.position.x + 22): _obs(xx, R.position.y + 10, MURO, 1.2)
	else:
		for k in 6:
			var r3 := Rect2i(R.position.x + 4 + (k % 3) * 7, R.position.y + 5 + (k / 3) * 10, 5, 5)
			if _livre(r3): _predio(r3, 2, MAT_CONCRETO, E_TANQUE, 0.0, Rect2i(), 0, true)
	# cerca no contorno da refinaria
	var gx_m: float = (gmx + 0.5) * GP.MACRO_M
	var gy_m: float = (gmy + 0.5) * GP.MACRO_M
	if gx_m - 50.0 < rf.x0: for yy in range(R.position.y, R.end.y): _obs(R.position.x, yy, MURO, 2.0)
	if gx_m + 50.0 > rf.x1: for yy in range(R.position.y, R.end.y): _obs(R.end.x - 1, yy, MURO, 2.0)
	if gy_m - 50.0 < rf.y0: for xx in range(R.position.x, R.end.x): _obs(xx, R.position.y, MURO, 2.0)
	if gy_m + 50.0 > rf.y1: for xx in range(R.position.x, R.end.x): _obs(xx, R.end.y - 1, MURO, 2.0)

# ---------- bairros ----------
func _urbano() -> void:
	_reservado = pais.reservas_do_pedaco(ped)
	for my in GP.MACRO_N:
		for mx in GP.MACRO_N:
			var b: int = macros[my * 10 + mx]
			var R := Rect2i(mx * 25, my * 25, 25, 25)
			_bairro_atual = b
			match b:
				GP.B_NOVO: _macro_novo(R, mx, my)
				GP.B_INDUSTRIAL: _macro_industrial(R, mx, my)
				GP.B_PERIFERIA: _macro_periferia(R)
				GP.B_AERO: _macro_aero(R, mx, my)
				GP.B_PORTO: _macro_porto(R, mx, my)
				GP.B_REFINARIA: _macro_refinaria(R, mx, my)
	_reservadas()
	_cidadela()
	_organico()
	_porto_obras()
	_carros()

func _macro_aero(R: Rect2i, mx: int, my: int) -> void:
	var gmx: int = ped.x * 10 + mx
	var gmy: int = ped.y * 10 + my
	var mid := int(floor((pais.aero.x0 + pais.aero.x1) * 0.5 / GP.MACRO_M))
	for y in range(R.position.y, R.end.y):
		for x in range(R.position.x, R.end.x):
			if tipo[y * n + x] == CHAO: tipo[y * n + x] = RUA
			solo[y * n + x] = GP.SOLO_PONTE
	if gmy == int(floor((pais.aero.y + 58.0) / GP.MACRO_M)) + 0:
		if gmx == mid - 1 or gmx == mid:
			_predio(Rect2i(R.position.x + 1, R.position.y + 6, 24, 12), 1, MAT_CONCRETO, E_PREDIO, 0.6, Rect2i(), 3)       # terminal (2 quarteirões = 100 m)
		elif gmx == mid - 4 or gmx == mid + 3:
			_predio(Rect2i(R.position.x + 1, R.position.y + 4, 23, 16), 1, MAT_LATARIA, E_GALPAO, 0.0, Rect2i(), 2)         # hangar
	else:
		for k in 3:
			_obs(R.position.x + rng.randi_range(2, 22), R.position.y + rng.randi_range(2, 22), CARRO, 1.4)

func _mesquita_pequena(R: Rect2i) -> void:
	for y in range(R.position.y, R.position.y + 25):
		for x in range(R.position.x, R.position.x + 25):
			solo[y * n + x] = GP.SOLO_PRACA
	var r := Rect2i(R.position.x + 4, R.position.y + 6, 15, 11)
	_predio(r, 1, MAT_TIJOLO, E_MESQUITA, 0.5, Rect2i(r.position.x + 2, r.position.y + 2, 11, 4))
	_predio(Rect2i(R.position.x + 20, R.position.y + 3, 3, 3), 5, MAT_TIJOLO, E_MINARETE, 0.0, Rect2i(), 0, true)

func _reservadas() -> void:
	for mi in _reservado:
		var mx: int = mi % 10
		var my: int = mi / 10
		var R := Rect2i(mx * 25, my * 25, 25, 25)
		var kind: String = _reservado[mi]
		_bairro_atual = macros[mi] if macros[mi] != GP.B_NADA else GP.B_VELHA
		if kind == "mesq_p" or kind == "mesq_c":
			_mesquita_pequena(R)
			continue
		for y in range(R.position.y, R.position.y + 25):
			for x in range(R.position.x, R.position.x + 25): solo[y * n + x] = GP.SOLO_PRACA
		if kind == "mesq":
			# grande retângulo com pátio (sahn) e sala de oração, minarete no canto
			var r := Rect2i(R.position.x + 1, R.position.y + 3, 20, 21)
			if _livre(r): _predio(r, 1, MAT_TIJOLO, E_MESQUITA, 0.5, Rect2i(r.position.x + 2, r.position.y + 2, 16, 11), 1)
			var mi2 := Rect2i(R.position.x + 21, R.position.y + 1, 3, 3)
			if _livre(mi2): _predio(mi2, 6, MAT_TIJOLO, E_MINARETE, 0.0, Rect2i(), 0, true)
		elif kind == "palacio":
			var rp := Rect2i(R.position.x + 1, R.position.y + 1, 23, 23)
			if _livre(rp): _predio(rp, 2, MAT_TIJOLO, E_PALACIO, 0.4, Rect2i(rp.position.x + 5, rp.position.y + 5, 13, 13), 1)
		else:
			var r2 := Rect2i(R.position.x + 1, R.position.y + 9, 19, 7)
			if _livre(r2):
				_predio(r2, 1, MAT_BLOCO, E_SOUK, 0.0, Rect2i(), 4)
				for xx in range(r2.position.x + 2, r2.end.x - 2, 3):      # barracas ao longo do corredor
					_obs(xx, r2.position.y + 2, MURO, 1.2)
					_obs(xx, r2.end.y - 3, MURO, 1.2)

# ---------- cidadela: colina de 30 m, muralha com torres, fosso seco e UMA entrada ----------
func _cidadela() -> void:
	var c = pais.cidades[0]
	var cd = c.cid
	if gx0 + GP.PED < cd.x - cd.rx * 2.4 or gx0 > cd.x + cd.rx * 2.4 or gy0 + GP.PED < cd.y - cd.ry * 2.4 or gy0 > cd.y + cd.ry * 2.4: return
	var id := edificios.size()
	var ed := {"mat": MAT_TIJOLO, "id": id, "rect": Rect2i(0, 0, n, n), "andares": 3, "cor": 0, "portas": [], "janelas": [],
		"lote": Rect2i(0, 0, n, n), "tipo_ed": E_MURALHA, "patio": Rect2i(), "bairro": GP.B_CIDADELA}
	edificios.append(ed)
	var raio_med: float = (cd.rx + cd.ry) * 0.5
	for y in n:
		var py: float = gy0 + y * 2.0 + 1.0
		var ey: float = (py - cd.y) / cd.ry
		if absf(ey) > 2.3: continue
		for x in n:
			var px: float = gx0 + x * 2.0 + 1.0
			var ex: float = (px - cd.x) / cd.rx
			var d2: float = ex * ex + ey * ey
			if d2 > 5.2: continue
			var i := y * n + x
			if tipo[i] == AGUA: continue
			var d: float = sqrt(d2) / pais.cid_f(cd, atan2(ey, ex))
			if d > 1.6: continue
			if d < 0.93:
				if tipo[i] == CHAO: solo[i] = GP.SOLO_TERRA
			elif d < 1.0 + 0.0:
				if tipo[i] != CHAO: continue
				var ang := atan2(ey, ex)
				var s := ang * raio_med                                   # posição ao longo da muralha (m)
				var na := 4 if (fposmod(s, 38.0) < 7.0) else 3            # torre a cada 38 m
				# torres de guarda dos dois lados da porta
				var da: float = absf(wrapf(ang - cd.ang, -PI, PI)) * raio_med
				if da > 6.0 and da < 14.0: na = 5
				tipo[i] = PAREDE
				altura_cel[i] = PE * na
				andares_cel[i] = na
				predio[i] = id
				solo[i] = GP.SOLO_TERRA
			elif d < 1.36:
				if tipo[i] == CHAO: solo[i] = GP.SOLO_ROCHA                  # escarpa
			elif d < 1.52:
				if tipo[i] == CHAO: solo[i] = GP.SOLO_LEITO                  # fosso seco

# ---------- cidade orgânica: lotes irregulares (Voronoi), becos curvos, pátios, praças ----------
func _pm(d: int) -> Dictionary:
	match d:
		GP.B_TORRES:
			return {"S": 5.8, "vivo": 0.94, "junta": 0.10, "beco": 0.10, "larg": 1.05, "patio": 0.0, "and": [4, 5, 5, 6, 6, 7], "pb": 0.25, "pt": 0.65,
				"jan": 0.55, "praca": 0.012, "vazio": 0.0, "te": E_TORRE, "comp": false, "cth": 3.6}
		GP.B_CIDADELA:
			return {"S": 8.0, "vivo": 0.84, "junta": 0.30, "beco": 0.42, "larg": 1.3, "patio": 0.9, "and": [1, 1, 2, 2, 3], "pb": 0.40, "pt": 0.50,
				"jan": 0.30, "praca": 0.05, "vazio": 0.20, "te": E_PATIO, "comp": false, "cth": 3.6}
		GP.B_VILA:
			return {"S": 10.0, "vivo": 0.86, "junta": 0.10, "beco": 0.60, "larg": 2.3, "patio": 0.0, "and": [1, 1, 2, 2, 3], "pb": 0.70, "pt": 0.20,
				"jan": 0.45, "praca": 0.02, "vazio": 0.08, "te": E_VILA, "comp": true, "cth": 3.4}
	return {"S": 7.8, "vivo": 0.90, "junta": 0.26, "beco": 0.12, "larg": 1.05, "patio": 0.80, "and": [1, 2, 2, 2, 3, 3], "pb": 0.50, "pt": 0.40,
		"jan": 0.35, "praca": 0.025, "vazio": 0.0, "te": E_PATIO, "comp": false, "cth": 3.6}

const _DK := [1, -1, 8192, -8192]

func _vivo(i: int, j: int, pm: Dictionary, sd: int) -> bool:
	return GP.alea(i, j, sd + 3) < pm.vivo

func _alvo_junta(i: int, j: int, sd: int) -> Vector2i:
	return Vector2i(i - 1, j) if GP.alea(i, j, sd + 5) < 0.5 else Vector2i(i, j - 1)

func _raw(i: int, j: int, pm: Dictionary, sd: int) -> bool:
	if not _vivo(i, j, pm, sd): return false
	var t := _alvo_junta(i, j, sd)
	return _vivo(t.x, t.y, pm, sd) and GP.alea(i, j, sd + 4) < pm.junta

func _chave(i: int, j: int, pm: Dictionary, sd: int) -> int:
	if not _vivo(i, j, pm, sd): return -1
	if _raw(i, j, pm, sd):
		var t := _alvo_junta(i, j, sd)
		if not _raw(t.x, t.y, pm, sd): return (t.y + 8) * 8192 + (t.x + 8)
	return (j + 8) * 8192 + (i + 8)

func _organico() -> void:
	# precisa? algum quarteirão orgânico ou vizinho de um
	var precisa := false
	for k in 100:
		var b: int = macros[k]
		if b == GP.B_VELHA or b == GP.B_TORRES or b == GP.B_CIDADELA or b == GP.B_VILA: precisa = true; break
		if b == GP.B_NADA and pais._perto_org(gx0 + (k % 10) * 50.0 + 25.0, gy0 + (k / 10) * 50.0 + 25.0): precisa = true; break
	if not precisa: return
	var NP := n + 2
	var mem := PackedByteArray()
	mem.resize(NP * NP)
	var presente := {}
	for yy in range(0, NP, 2):
		var py: float = gy0 + (yy - 1) * 2.0 + 1.0
		for xx in range(0, NP, 2):
			var d: int = pais.org_em(gx0 + (xx - 1) * 2.0 + 1.0, py)
			if d == 0: continue
			presente[d] = true
			for dy in 2:
				if yy + dy >= NP: continue
				for dx in 2:
					if xx + dx < NP: mem[(yy + dy) * NP + xx + dx] = d
	if presente.is_empty(): return
	# quarteirões reservados (mesquita, souk, palácio) ficam de fora
	for mi in _reservado:
		var mx0: int = (mi % 10) * 25 + 1
		var my0: int = (mi / 10) * 25 + 1
		for yy in range(my0, my0 + 25):
			for xx in range(mx0, mx0 + 25): mem[yy * NP + xx] = 0
	var orig := tipo.duplicate()
	for d in presente:
		_org_distrito(d, mem, NP, orig)

func _org_distrito(d: int, mem: PackedByteArray, NP: int, orig: PackedByteArray) -> void:
	var pm := _pm(d)
	var sd: int = d * 64 + pais.semente * 4096
	var S: float = pm.S
	var comp: bool = pm.comp
	var gcx0: int = ped.x * n - 1
	var gcy0: int = ped.y * n - 1
	# limites dos pontos-semente
	var i0 := int(floor(float(gcx0) / S)) - 1
	var i1 := int(floor(float(gcx0 + NP) / S)) + 1
	var j0 := int(floor(float(gcy0) / S)) - 1
	var j1 := int(floor(float(gcy0 + NP) / S)) + 1
	var W := i1 - i0 + 1
	var ppx := PackedFloat64Array()
	var ppy := PackedFloat64Array()
	var pkey := PackedInt32Array()
	ppx.resize(W * (j1 - j0 + 1)); ppy.resize(W * (j1 - j0 + 1)); pkey.resize(W * (j1 - j0 + 1))
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var e := (j - j0) * W + (i - i0)
			ppx[e] = (i + 0.1 + 0.8 * GP.alea(i, j, sd + 1)) * S
			ppy[e] = (j + 0.1 + 0.8 * GP.alea(i, j, sd + 2)) * S
			pkey[e] = _chave(i, j, pm, sd)
	var kid := PackedInt32Array()
	var k2a := PackedInt32Array()
	var mm := PackedFloat32Array()
	kid.resize(NP * NP); k2a.resize(NP * NP); mm.resize(NP * NP)
	kid.fill(-1)
	var cx_ := PackedFloat64Array(); cx_.resize(9)
	var cy_ := PackedFloat64Array(); cy_.resize(9)
	var ck_ := PackedInt32Array(); ck_.resize(9)
	var bi0 := int(floor(float(gcx0) / S))
	var bi1 := int(floor(float(gcx0 + NP - 1) / S))
	var bj0 := int(floor(float(gcy0) / S))
	var bj1 := int(floor(float(gcy0 + NP - 1) / S))
	for bj in range(bj0, bj1 + 1):
		var ya := maxi(int(ceil(bj * S)), gcy0)
		var yb := mini(int(ceil((bj + 1) * S)) - 1, gcy0 + NP - 1)
		for bi in range(bi0, bi1 + 1):
			var xa := maxi(int(ceil(bi * S)), gcx0)
			var xb := mini(int(ceil((bi + 1) * S)) - 1, gcx0 + NP - 1)
			var nc_ := 0
			for dj in range(-1, 2):
				for di in range(-1, 2):
					var e := (bj + dj - j0) * W + (bi + di - i0)
					if pkey[e] < 0: continue
					cx_[nc_] = ppx[e]; cy_[nc_] = ppy[e]; ck_[nc_] = pkey[e]
					nc_ += 1
			if nc_ == 0: continue
			for gy in range(ya, yb + 1):
				var fy: float = gy + 0.5
				var oy := (gy - gcy0) * NP
				for gx in range(xa, xb + 1):
					var pi := oy + gx - gcx0
					if mem[pi] != d: continue
					var fx: float = gx + 0.5
					var d1 := 1e9
					var k1 := -1
					var dd2 := 1e9
					var kk2 := -1
					for q in nc_:
						var ddx := fx - cx_[q]
						var ddy := fy - cy_[q]
						var dq := ddx * ddx + ddy * ddy
						var kq := ck_[q]
						if dq < d1:
							if kq != k1:
								dd2 = d1; kk2 = k1
							d1 = dq; k1 = kq
						elif kq != k1 and dq < dd2:
							dd2 = dq; kk2 = kq
					kid[pi] = k1
					k2a[pi] = kk2
					mm[pi] = sqrt(dd2) - sqrt(d1) if kk2 >= 0 else 9.0
	# classe de cada célula: 0 lote, 1 beco, 2 praça, 3 lote vazio
	var larg: float = pm.larg
	var plots := {}
	var pares := {}
	var cls := PackedByteArray()
	cls.resize(NP * NP)
	for pi in NP * NP:
		if mem[pi] != d: continue
		var k: int = kid[pi]
		if k < 0: continue
		var info = plots.get(k)
		if info == null:
			info = _novo_lote(k, pm, sd, d)
			plots[k] = info
		if info.praca: cls[pi] = 2; continue
		var k2: int = k2a[pi]
		if k2 >= 0:
			var kk := mini(k, k2) * 67108864 + maxi(k, k2)
			var w = pares.get(kk)
			if w == null:
				w = _largura_beco(k, k2, pm, sd)
				pares[kk] = w
			if mm[pi] < w: cls[pi] = 1; continue
		if info.vazio: cls[pi] = 3
	# pass 2: constrói
	var st := {"total": 0, "predio": 0, "coberto": 0, "patio": 0, "rua": 0, "praca": 0, "vazio": 0, "plots": 0, "plots_porta": 0, "recinto": 0, "rua_ext": 0}
	var jan: float = pm.jan
	var ands: Array = pm["and"]
	var cth: float = pm.cth
	var OFF := [1, -1, NP, -NP]
	for y in n:
		var oy2 := (y + 1) * NP + 1
		for x in n:
			var pi := oy2 + x
			if mem[pi] != d: continue
			var i := y * n + x
			if orig[i] != CHAO:
				st.total += 1
				if orig[i] == RUA: st.rua_ext += 1       # eixo, rua de entrada ou anel que passa pelo distrito
				continue
			var k: int = kid[pi]
			if k < 0: continue
			st.total += 1
			var cl: int = cls[pi]
			var info: Dictionary = plots[k]
			if cl == 1:
				tipo[i] = RUA; solo[i] = GP.SOLO_TERRA; st.rua += 1
				continue
			if cl == 2:
				solo[i] = GP.SOLO_PRACA; st.praca += 1
				continue
			if cl == 3:
				solo[i] = GP.SOLO_TERRA; st.vazio += 1
				var hh := GP.hash3(x + ped.x * n, y + ped.y * n, 77) & 255
				var borda := false
				for o in OFF:
					if cls[pi + o] != 3 or kid[pi + o] != k: borda = true
				if borda and hh < 110: tipo[i] = MURO; altura_cel[i] = 1.2
				elif hh < 14: tipo[i] = ENTULHO; altura_cel[i] = 0.8
				continue
			# parede? (vizinho que não é do mesmo lote, ou é beco/praça/vazio/fora, ou rua de fora)
			var parede := false
			var fachada := false
			for o in OFF:
				var q: int = pi + o
				var xx := (q % NP) - 1
				var yy := (q / NP) - 1
				var nb_rua := false
				if xx >= 0 and yy >= 0 and xx < n and yy < n:
					if orig[yy * n + xx] != CHAO: parede = true; nb_rua = orig[yy * n + xx] == RUA
				if mem[q] != d:
					parede = true
					if not nb_rua: nb_rua = true
				elif cls[q] != 0:
					parede = true
					if cls[q] != 3: nb_rua = true
				elif kid[q] != k and k < kid[q]:
					parede = true
				if nb_rua: fachada = true
			# cria o edifício do lote na primeira célula
			if info.ed < 0:
				var id := edificios.size()
				var mat := MAT_MADEIRA
				if info.rm < pm.pb: mat = MAT_BLOCO
				elif info.rm < pm.pb + pm.pt: mat = MAT_TIJOLO
				var ed := {"mat": mat, "id": id, "rect": Rect2i(x, y, 1, 1), "andares": info.andares, "cor": info.cor, "portas": [], "janelas": [],
					"lote": Rect2i(x, y, 1, 1), "tipo_ed": pm.te, "patio": Rect2i(), "bairro": d}
				edificios.append(ed)
				info.ed = id
				st.plots += 1
				contagem[d] = contagem.get(d, 0) + 1
				contagem_tipo[pm.te] = contagem_tipo.get(pm.te, 0) + 1
			var edi: Dictionary = edificios[info.ed]
			var r: Rect2i = edi.rect
			if x < r.position.x or y < r.position.y or x >= r.end.x or y >= r.end.y:
				r = r.expand(Vector2i(x, y)); r = r.expand(Vector2i(x + 1, y + 1))
				edi.rect = r; edi.lote = r
			predio[i] = info.ed
			st.predio += 1
			solo[i] = GP.SOLO_TERRA
			var and_n: int = info.andares
			var gxc: int = ped.x * n + x
			var gyc: int = ped.y * n + y
			if comp:
				# recinto com muro alto de 1 andar; a casa fica no miolo do lote
				if parede:
					tipo[i] = MURO; altura_cel[i] = 2.3; andares_cel[i] = 1; st.recinto += 1       # muro de recinto de 2,3 m
					if fachada:
						var sc := absf(fposmod(gxc + gyc, 2.0)) 
						if sc == 1.0:
							var dd: float = (gxc - info.ax) * (gxc - info.ax) + (gyc - info.ay) * (gyc - info.ay)
							if dd < info.dscore: info.dscore = dd; info.dcell = i
					continue
				var nucleo: bool = mm[pi] > cth
				if nucleo:
					var borda2 := false
					for o in OFF:
						var q2: int = pi + o
						if mem[q2] != d or kid[q2] != k or cls[q2] != 0 or mm[q2] <= cth: borda2 = true; break
					if borda2:
						tipo[i] = PAREDE; altura_cel[i] = PE * and_n; andares_cel[i] = and_n; st.coberto += 1
						if ((gxc + gyc) & 1) == 0 and GP.alea(gxc, gyc, 31) < jan:
							tipo[i] = JANELA; edi.janelas.append(Vector2i(x, y))
						else: info.nucleo_borda.append(i)
					else:
						tipo[i] = PISO; altura_cel[i] = PE * and_n; andares_cel[i] = and_n; st.coberto += 1
				else:
					solo[i] = GP.SOLO_TERRA     # quintal: chão aberto dentro do muro
				continue
			if parede:
				tipo[i] = PAREDE; altura_cel[i] = PE * and_n; andares_cel[i] = and_n; st.coberto += 1
				if fachada:
					if ((gxc + gyc) & 1) == 0:
						if GP.alea(gxc, gyc, 31) < jan:
							tipo[i] = JANELA; edi.janelas.append(Vector2i(x, y))
					else:
						var dd2: float = (gxc - info.ax) * (gxc - info.ax) + (gyc - info.ay) * (gyc - info.ay)
						if dd2 < info.dscore: info.dscore = dd2; info.dcell = i
			elif info.patio and mm[pi] > cth:
				solo[i] = GP.SOLO_PATIO; st.patio += 1       # pátio interno: chão aberto dentro da casa
			else:
				tipo[i] = PISO; altura_cel[i] = PE * and_n; andares_cel[i] = and_n; st.coberto += 1
	# portas: uma por lote, na fachada mais perto do ponto-âncora do lote
	for k in plots:
		var info: Dictionary = plots[k]
		if info.ed < 0: continue
		var edi: Dictionary = edificios[info.ed]
		if info.dcell >= 0:
			tipo[info.dcell] = PORTA
			edi.portas.append(Vector2i(info.dcell % n, info.dcell / n))
			st.plots_porta += 1
			if comp and not info.nucleo_borda.is_empty():
				var melhor := -1
				var md := 1e18
				var gcell := Vector2i(info.dcell % n, info.dcell / n)
				for ci in info.nucleo_borda:
					var dd3 := Vector2(ci % n - gcell.x, ci / n - gcell.y).length_squared()
					if dd3 < md: md = dd3; melhor = ci
				if melhor >= 0:
					tipo[melhor] = PORTA
					edi.portas.append(Vector2i(melhor % n, melhor / n))
	# lotes sem porta na fachada (todos os lados colados em outros lotes): abre uma porta numa parede que dá para o ar livre,
	# senão numa parede dividida com o lote vizinho
	var sem := {}
	for k in plots:
		var info2: Dictionary = plots[k]
		if info2.ed >= 0 and info2.dcell < 0: sem[info2.ed] = true
	if not sem.is_empty():
		for passe in 2:
			for i in n * n:
				var id: int = predio[i]
				if id < 0 or not sem.has(id): continue
				var t0 := tipo[i]
				if t0 != PAREDE and t0 != JANELA and t0 != MURO: continue
				var ok := false
				var x0 := i % n
				var y0 := i / n
				for v in VIZ:
					var xx: int = x0 + v.x
					var yy: int = y0 + v.y
					if xx < 0 or yy < 0 or xx >= n or yy >= n: continue
					var tv := tipo[yy * n + xx]
					if tv == CHAO or tv == RUA: ok = true
					elif passe == 1 and tv == PISO and predio[yy * n + xx] != id: ok = true
				if not ok: continue
				tipo[i] = PORTA
				andares_cel[i] = maxi(1, andares_cel[i])
				edificios[id].portas.append(Vector2i(x0, y0))
				st.plots_porta += 1
				sem.erase(id)
			if sem.is_empty(): break
		if not sem.is_empty():
			# lote totalmente emparedado (sem fachada nem vizinho com piso): vira terreno baldio, nunca uma casa sem porta
			for i in n * n:
				var id2: int = predio[i]
				if id2 < 0 or not sem.has(id2): continue
				tipo[i] = CHAO; altura_cel[i] = 0.0; andares_cel[i] = 0; predio[i] = -1; solo[i] = GP.SOLO_TERRA
				st.predio -= 1
			st.plots -= sem.size()
			for id3 in sem: edificios[id3].rect = Rect2i(); edificios[id3].lote = Rect2i()
	st["bairro"] = d
	estat_org[d] = st

func _novo_lote(k: int, pm: Dictionary, sd: int, d: int) -> Dictionary:
	var ki := (k % 8192) - 8
	var kj := (k / 8192) - 8
	var h1 := GP.alea(ki, kj, sd + 11)
	var h2 := GP.alea(ki, kj, sd + 12)
	var S: float = pm.S
	var ands: Array = pm["and"]
	var ang := GP.alea(ki, kj, sd + 15) * TAU
	return {"ed": -1, "praca": GP.alea(ki, kj, sd + 13) < pm.praca, "vazio": GP.alea(ki, kj, sd + 14) < pm.vazio,
		"andares": ands[int(h1 * ands.size()) % ands.size()], "rm": h2,
		"cor": int(GP.alea(ki, kj, sd + 16) * 8.0) % 8, "patio": GP.alea(ki, kj, sd + 17) < pm.patio,
		"ax": (ki + 0.5) * S + cos(ang) * S * 0.5, "ay": (kj + 0.5) * S + sin(ang) * S * 0.5,
		"dscore": 1e18, "dcell": -1, "nucleo_borda": []}

# largura (em células) do beco entre dois lotes; 0 = parede compartilhada
func _largura_beco(k1: int, k2: int, pm: Dictionary, sd: int) -> float:
	var a := mini(k1, k2)
	var b := maxi(k1, k2)
	var forca := false
	var da: int = int(GP.alea(a % 8192, a / 8192, sd + 18) * 4.0) % 4
	if a + _DK[da] == b: forca = true
	var db: int = int(GP.alea(b % 8192, b / 8192, sd + 18) * 4.0) % 4
	if b + _DK[db] == a: forca = true
	if forca or GP.alea(a, b, sd + 19) < pm.beco:
		return pm.larg * (1.9 if GP.alea(a, b, sd + 20) < 0.08 else 1.0)
	return 0.0

# ---------- elevação do terreno e raio 3D que a respeita ----------
func _elevacao() -> void:
	elev = PackedFloat32Array()
	# amostra a cada 8 m (4 células) e interpola; só guarda se o pedaço tem relevo de verdade (> 1,5 m)
	var M := n / 4 + 2
	var am := PackedFloat32Array()
	am.resize(M * M)
	var mn := 1e9
	var mx := -1e9
	var soma := 0.0
	for j in M:
		for i in M:
			var h: float = pais.altura(gx0 + i * 8.0, gy0 + j * 8.0)
			am[j * M + i] = h
			mn = minf(mn, h); mx = maxf(mx, h); soma += h
	elev_base = soma / (M * M)
	_relevo_vizinho = false
	for o in [Vector2(-250, -250), Vector2(250, -250), Vector2(750, -250), Vector2(-250, 250), Vector2(750, 250), Vector2(-250, 750), Vector2(250, 750), Vector2(750, 750), Vector2(-120, 250), Vector2(620, 250), Vector2(250, -120), Vector2(250, 620)]:
		if absf(pais.altura(gx0 + o.x, gy0 + o.y) - elev_base) > 1.5: _relevo_vizinho = true; break
	if mx - mn < 1.5: return
	elev.resize(n * n)
	for y in n:
		var fy: float = (y + 0.5) / 4.0
		var j := int(fy)
		var ty := fy - j
		for x in n:
			var fx: float = (x + 0.5) / 4.0
			var ii := int(fx)
			var tx := fx - ii
			var a := am[j * M + ii]
			var b := am[j * M + ii + 1]
			var c := am[(j + 1) * M + ii]
			var dd := am[(j + 1) * M + ii + 1]
			elev[y * n + x] = lerpf(lerpf(a, b, tx), lerpf(c, dd, tx), ty)

func elev_em(i: int) -> float:
	return elev[i] if not elev.is_empty() else 0.0

# altura do chão (m) numa célula, dentro ou FORA do pedaço: fora vale a função contínua do país (morro do vizinho)
func _chao_cel(x: int, y: int) -> float:
	if x >= 0 and y >= 0 and x < n and y < n:
		return elev[y * n + x] if not elev.is_empty() else elev_base
	return pais.altura(gx0 + (x + 0.5) * K.CELULA, gy0 + (y + 0.5) * K.CELULA)

# Raio 3D com o terreno: z de a e b é a altura em relação ao chão de cada ponto. O terreno bloqueia a linha de tiro
# (morro entre os dois), e quem está no alto vê e atira por cima do que está embaixo (a altura das paredes é
# relativa ao chão da própria célula). O relevo é contínuo no país: o raio pode sair do pedaço e um morro do
# pedaço vizinho bloqueia o tiro (a altura de fora vem de pais.altura); em chão plano dos dois lados vale a regra
# antiga (a borda do pedaço fecha o raio).
func raio3(a: Vector2, za: float, b: Vector2, zb: float, testa_inicio: bool = false) -> float:
	if elev.is_empty() and not _relevo_vizinho: return super(a, za, b, zb, testa_inicio)
	var ax := a.x / K.CELULA
	var ay := a.y / K.CELULA
	var bx := b.x / K.CELULA
	var by := b.y / K.CELULA
	var x := floori(ax)
	var y := floori(ay)
	var ex := floori(bx)
	var ey := floori(by)
	var dx := bx - ax
	var dy := by - ay
	var sx := 1 if dx > 0.0 else -1
	var sy := 1 if dy > 0.0 else -1
	var tdx := absf(1.0 / dx) if absf(dx) > 0.000001 else 1e30
	var tdy := absf(1.0 / dy) if absf(dy) > 0.000001 else 1e30
	var tmx := (((x + 1) - ax) if sx > 0 else (ax - x)) * tdx
	var tmy := (((y + 1) - ay) if sy > 0 else (ay - y)) * tdy
	var e_a: float = _chao_cel(x, y)
	var e_b: float = _chao_cel(ex, ey)
	var za_abs := e_a + za
	var dz := (e_b + zb) - za_abs
	if testa_inicio and x >= 0 and y >= 0 and x < n and y < n:
		var i0 := y * n + x
		var t0 := tipo[i0]
		if t0 != CHAO and t0 != RUA:
			var t_sai0 := minf(minf(tmx, tmy), 1.0)
			var zr0 := za_abs - _chao_cel(x, y)
			if _bloqueia(i0, t0, minf(zr0, zr0 + dz * t_sai0), maxf(zr0, zr0 + dz * t_sai0)):
				ult_bloqueio = i0
				ult_saida = t_sai0
				return 0.0
	var tem_el := not elev.is_empty()
	var guarda := 0
	while (x != ex or y != ey) and guarda < 600:
		guarda += 1
		var t_ent := 0.0
		if tmx < tmy:
			t_ent = tmx; tmx += tdx; x += sx
		else:
			t_ent = tmy; tmy += tdy; y += sy
		if t_ent >= 1.0: break
		if x == ex and y == ey: break
		var t_sai := minf(minf(tmx, tmy), 1.0)
		var z_a := za_abs + dz * t_ent
		var z_b := za_abs + dz * t_sai
		var dentro := x >= 0 and y >= 0 and x < n and y < n
		var h_terra: float
		if dentro: h_terra = elev[y * n + x] if tem_el else elev_base
		else: h_terra = pais.altura(gx0 + (x + 0.5) * K.CELULA, gy0 + (y + 0.5) * K.CELULA)
		# o terreno (morro/escarpa) corta a linha: o raio entra abaixo do chão da célula
		if minf(z_a, z_b) < h_terra - 0.15:
			ult_bloqueio = -1
			ult_saida = t_sai
			return t_ent
		if dentro:
			var i := y * n + x
			var t := tipo[i]
			if t != CHAO and t != RUA:
				if _bloqueia(i, t, minf(z_a, z_b) - h_terra, maxf(z_a, z_b) - h_terra):
					ult_bloqueio = i
					ult_saida = t_sai
					return t_ent
	return 1.0

# muro com altura própria (muros de recinto de vila têm 2,3 m; o resto 1,2 m)
func _bloqueia(i: int, t: int, z0: float, z1: float) -> bool:
	if t == MURO: return z0 < maxf(altura_cel[i], 1.2)
	return super(i, t, z0, z1)

# ---------- memória: coberturas compactas e grade A* sob demanda ----------
func _gera_covers() -> void:
	# mesma regra de mapa.gd, mas guarda um inteiro por cobertura (em vez de um Dictionary de ~400 bytes)
	cov_dados = PackedInt32Array()
	for y in n:
		for x in n:
			var i := y * n + x
			var t0 := tipo[i]
			if not (t0 == CHAO or t0 == RUA or t0 == PISO or t0 == PORTA or t0 == ESCOMBRO): continue
			for vi in 4:
				var v: Vector2i = VIZ[vi]
				var xx := x + v.x
				var yy := y + v.y
				if xx < 0 or yy < 0 or xx >= n or yy >= n: continue
				var td := tipo[yy * n + xx]
				if t0 == PISO and td == JANELA:
					for k in range(maxi(1, andares_cel[i])):
						cov_dados.append(i | (vi << 16) | (0 << 18) | (mini(k, 7) << 20))
				elif t0 != PISO and (td == MURO or td == CARRO or td == ENTULHO):
					cov_dados.append(i | (vi << 16) | (1 << 18))
				elif t0 != PISO and td == PAREDE:
					cov_dados.append(i | (vi << 16) | (2 << 18))

func n_covers() -> int:
	return covers.size() if _combate else cov_dados.size()

# Antes do combate: transforma as coberturas compactas nos Dictionary que sim/mundo.gd e ia/* usam.
# Para caber em ~8 MB por pedaço, só uma parte das coberturas vira Dictionary (COB_MAX, escolhidas por hash, espalhadas
# por igual); o balde espacial de 10 m também é compacto (CSR), não um Dictionary de Arrays.
const COB_MAX := 2600
var _bk_ini := PackedInt32Array()
var _bk_ind := PackedInt32Array()
const _NB := 50

func prepara_combate() -> void:
	if _combate: return
	_combate = true
	covers.clear(); cover_em.clear(); cover_bucket.clear()
	var nomes := ["janela", "baixa", "parede"]
	var total := cov_dados.size()
	var corte := 1024 if total <= COB_MAX else int(1024.0 * COB_MAX / float(total))
	var bk_de := PackedInt32Array()
	var cont := PackedInt32Array()
	cont.resize(_NB * _NB + 1)
	for v in cov_dados:
		if corte < 1024 and (GP.hash3(v, 3, 9) & 1023) >= corte: continue
		var i: int = v & 0xffff
		var vi: int = (v >> 16) & 3
		var tp: int = (v >> 18) & 3
		var andar: int = (v >> 20) & 7
		var c := Vector2i(i % n, i / n)
		var a := {"c": c, "pos": centro(c), "dir": Vector2(VIZ[vi]), "tipo": nomes[tp]}
		if tp == 0: a["andar"] = andar
		covers.append(a)
		var ci := covers.size() - 1
		if not cover_em.has(i): cover_em[i] = []
		cover_em[i].append(ci)
		var bk: int = clampi(int(a.pos.y / 10.0), 0, _NB - 1) * _NB + clampi(int(a.pos.x / 10.0), 0, _NB - 1)
		bk_de.append(bk)
		cont[bk + 1] += 1
	for k in range(1, cont.size()): cont[k] += cont[k - 1]
	_bk_ini = cont
	_bk_ind.resize(covers.size())
	var pos := cont.duplicate()
	for ci in covers.size():
		var bk2: int = bk_de[ci]
		_bk_ind[pos[bk2]] = ci
		pos[bk2] += 1
	cov_dados = PackedInt32Array()      # já virou Dictionary: libera o compacto
	garante_astar()

func covers_perto(p: Vector2, raio: float, altos: bool = false) -> Array:
	var r: Array = []
	if _bk_ini.is_empty(): return r
	var bx0 := clampi(int((p.x - raio) / 10.0), 0, _NB - 1)
	var bx1 := clampi(int((p.x + raio) / 10.0), 0, _NB - 1)
	var by0 := clampi(int((p.y - raio) / 10.0), 0, _NB - 1)
	var by1 := clampi(int((p.y + raio) / 10.0), 0, _NB - 1)
	for by in range(by0, by1 + 1):
		for bx in range(bx0, bx1 + 1):
			var bk := by * _NB + bx
			for k in range(_bk_ini[bk], _bk_ini[bk + 1]):
				var i: int = _bk_ind[k]
				var cp: Dictionary = covers[i]
				if cp.pos.distance_to(p) <= raio and cp.get("valido", true) and (altos or cp.get("andar", 0) == 0): r.append(i)
	return r

func garante_astar() -> void:
	if astar != null: return
	astar = _novo_astar()
	grades = [astar]

func libera_astar() -> void:
	if _combate: return
	astar = null
	grades = []

func caminho(a: Vector2, b: Vector2, grade: AStarGrid2D = null) -> Array:
	garante_astar()
	return super(a, b, grade)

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
	# roças: muros baixos de terraço que SEGUEM a água (paralelos ao leito/canal/rio mais perto), com vãos, e árvores
	if _tem_campo:
		var dir: Vector2 = pais.dir_agua(gx0 + GP.PED * 0.5, gy0 + GP.PED * 0.5)
		var nrm := Vector2(-dir.y, dir.x)
		for y in n:
			var gcy := ped.y * n + y
			var o := y * n
			for x in n:
				if solo[o + x] != GP.SOLO_CAMPO or tipo[o + x] != CHAO: continue
				var gcx := ped.x * n + x
				var linha := int(floor(gcx * nrm.x + gcy * nrm.y))      # distância (em células) medida de través da água
				if linha % 11 == 0:
					var ao_longo := int(floor(gcx * dir.x + gcy * dir.y))
					if ((ao_longo / 7 + GP.hash3(ao_longo / 7, linha / 11, 5)) % 3) != 0:
						tipo[o + x] = MURO; altura_cel[o + x] = 1.2
		for k in 60:
			var x := rng.randi_range(2, n - 3)
			var y := rng.randi_range(2, n - 3)
			var s := solo[y * n + x]
			if (s == GP.SOLO_MARGEM or s == GP.SOLO_CAMPO) and tipo[y * n + x] == CHAO and predio[y * n + x] < 0:
				arvores.append(Vector2i(x, y))

# gera_materiais do pai usa edificios[predio[i]].mat; nada a sobrescrever. Cobertura, A* e raio3 vêm do pai.

func estatisticas() -> Dictionary:
	return {"predios": edificios.size(), "covers": n_covers(), "por_bairro": contagem, "por_tipo": contagem_tipo, "org": estat_org}
