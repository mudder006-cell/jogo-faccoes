extends RefCounted
# Mapa do bairro: grade de células de 2 m, gerada por semente. Sem nada de tela.
const K = preload("res://sim/constantes.gd")

const CHAO := 0
const RUA := 1
const PAREDE := 2
const PISO := 3
const PORTA := 4
const JANELA := 5
const MURO := 6
const CARRO := 7
const ENTULHO := 8
const ESCOMBRO := 9      # buraco aberto por tiro/explosivo: anda-se por cima, protege só deitado

const MAT_NENHUM := 0
const MAT_MADEIRA := 1   # madeira, porta, chapa: fraco
const MAT_BLOCO := 2     # muro de bloco: médio
const MAT_TIJOLO := 3    # tijolo duplo: forte
const MAT_CONCRETO := 4  # concreto: muito forte
const MAT_LATARIA := 5   # carro: fraco

const CORES := ["amarela", "azul", "verde", "branca", "rosa", "cinza", "laranja", "marrom"]

var n: int = K.N
var tipo := PackedByteArray()
var predio := PackedInt32Array()
var altura_cel := PackedFloat32Array()   # altura visual da célula (m)
var mat_cel := PackedByteArray()          # material da célula sólida
var res_cel := PackedFloat32Array()      # resistência 0..100 (como vida); 0 = buraco
var versao := 0                           # sobe a cada mudança no mapa (a tela redesenha)
var grades: Array = []                    # grades A* extras a manter em dia
var ult_saida := 1.0                      # t (0..1) em que o raio sai da célula que bloqueou
var ult_bloqueio := -1                    # célula onde o último raio3 parou
var andares_cel := PackedByteArray()     # andares do prédio na célula (0 = nenhum)
var edificios: Array = []
var quarteiroes: Array = []     # Rect2i em células (área interna do quarteirão)
var covers: Array = []          # {c:Vector2i, pos:Vector2, dir:Vector2, tipo:String}
var cover_em := {}              # índice da célula -> [índices em covers]
var cover_bucket := {}          # balde de 10 m -> [índices]
var astar: AStarGrid2D
var rng := RandomNumberGenerator.new()
var semente := 0

func _init(sem: int = 1, gera: bool = true) -> void:
	semente = sem
	if gera: gerar(sem)     # gera=false: quem herda (sim/pedaco.gd) monta o próprio mapa

func idx(c: Vector2i) -> int:
	return c.y * n + c.x

func cel(p: Vector2) -> Vector2i:
	return Vector2i(clampi(int(p.x / K.CELULA), 0, n - 1), clampi(int(p.y / K.CELULA), 0, n - 1))

func centro(c: Vector2i) -> Vector2:
	return Vector2(c.x * K.CELULA + K.CELULA * 0.5, c.y * K.CELULA + K.CELULA * 0.5)

func dentro(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < n and c.y < n

func tipo_em(c: Vector2i) -> int:
	return tipo[c.y * n + c.x]

func anda(c: Vector2i) -> bool:
	if not dentro(c): return false
	var t := tipo[c.y * n + c.x]
	return t == CHAO or t == RUA or t == PISO or t == PORTA or t == ESCOMBRO

func _poe(x: int, y: int, t: int) -> void:
	if x >= 0 and y >= 0 and x < n and y < n:
		tipo[y * n + x] = t

func gerar(sem: int) -> void:
	rng.seed = sem
	tipo.resize(n * n); tipo.fill(CHAO)
	predio.resize(n * n); predio.fill(-1)
	altura_cel.resize(n * n); altura_cel.fill(0.0)
	andares_cel.resize(n * n); andares_cel.fill(0)
	mat_cel.resize(n * n); mat_cel.fill(0)
	res_cel.resize(n * n); res_cel.fill(0.0)
	versao = 0
	edificios.clear(); quarteiroes.clear(); covers.clear(); cover_em.clear(); cover_bucket.clear()
	var passo := K.QUARTEIRAO_CEL + K.RUA_CEL
	for y in n:
		for x in n:
			if (x % passo) < K.RUA_CEL or (y % passo) < K.RUA_CEL:
				tipo[y * n + x] = RUA
	var nb := n / passo
	for by in nb:
		for bx in nb:
			var r := Rect2i(bx * passo + K.RUA_CEL, by * passo + K.RUA_CEL, K.QUARTEIRAO_CEL, K.QUARTEIRAO_CEL)
			quarteiroes.append(r)
			_gera_quarteirao(r)
	_gera_carros()
	_gera_entulho()
	_gera_materiais()
	_gera_covers()
	_gera_astar()

func _gera_quarteirao(r: Rect2i) -> void:
	# quatro lotes (2x2); cada um com casa, pátio e muro baixo voltado para a rua
	var meio := r.size.x / 2
	var lotes: Array = [
		Rect2i(r.position.x, r.position.y, meio, meio),
		Rect2i(r.position.x + meio, r.position.y, r.size.x - meio, meio),
		Rect2i(r.position.x, r.position.y + meio, meio, r.size.y - meio),
		Rect2i(r.position.x + meio, r.position.y + meio, r.size.x - meio, r.size.y - meio)]
	var k := 0
	for lote in lotes:
		var lado_rua_x := -1 if (k % 2 == 0) else 1   # lado da rua em x
		var lado_rua_y := -1 if (k < 2) else 1
		_gera_lote(lote, lado_rua_x, lado_rua_y, r)
		k += 1
	# muros internos soltos (cobertura nos pátios)
	for i in 3:
		if rng.randf() < 0.6:
			var x0 := r.position.x + rng.randi_range(3, r.size.x - 8)
			var y0 := r.position.y + rng.randi_range(3, r.size.y - 4)
			var horiz := rng.randf() < 0.5
			var len := rng.randi_range(3, 5)
			for j in len:
				var cx := x0 + (j if horiz else 0)
				var cy := y0 + (0 if horiz else j)
				if cx < n and cy < n and tipo[cy * n + cx] == CHAO:
					tipo[cy * n + cx] = MURO

func _gera_lote(lote: Rect2i, lx: int, ly: int, bloco: Rect2i) -> void:
	# muro baixo no perímetro do quarteirão que toca este lote (lados da rua)
	var com_muro := rng.randf() < 0.75
	var tem_casa := rng.randf() < 0.88
	var hw := rng.randi_range(6, 8)
	var hh := rng.randi_range(5, 6)
	var hx := lote.position.x + rng.randi_range(2, maxi(2, lote.size.x - hw - 2))
	var hy := lote.position.y + rng.randi_range(2, maxi(2, lote.size.y - hh - 2))
	var porta_para_x := rng.randf() < 0.5   # porta virada para a rua em x ou em y
	if com_muro:
		var gx := hx + hw / 2
		var gy := hy + hh / 2
		# lado em y (topo ou base do quarteirão)
		var ylin := bloco.position.y if ly < 0 else bloco.position.y + bloco.size.y - 1
		for x in range(lote.position.x, lote.position.x + lote.size.x):
			if abs(x - gx) > 1 and rng.randf() > 0.1 and tipo[ylin * n + x] == CHAO:
				tipo[ylin * n + x] = MURO
		var xlin := bloco.position.x if lx < 0 else bloco.position.x + bloco.size.x - 1
		for y in range(lote.position.y, lote.position.y + lote.size.y):
			if abs(y - gy) > 1 and rng.randf() > 0.1 and tipo[y * n + xlin] == CHAO:
				tipo[y * n + xlin] = MURO
	if not tem_casa:
		return
	var id := edificios.size()
	var andares: int = [1, 1, 2, 2, 3][rng.randi_range(0, 4)]
	var alt: float = 3.2 * andares
	var rm := rng.randf()
	var mat_ed: int = MAT_MADEIRA if rm < 0.3 else (MAT_TIJOLO if rm < 0.85 else MAT_CONCRETO)
	var ed := {"mat": mat_ed, "id": id, "rect": Rect2i(hx, hy, hw, hh), "andares": andares, "cor": rng.randi_range(0, CORES.size() - 1),
		"portas": [], "janelas": [], "lote": lote}
	for y in range(hy, hy + hh):
		for x in range(hx, hx + hw):
			var borda := (x == hx or y == hy or x == hx + hw - 1 or y == hy + hh - 1)
			tipo[y * n + x] = PAREDE if borda else PISO
			predio[y * n + x] = id
			altura_cel[y * n + x] = alt
			andares_cel[y * n + x] = andares
	# porta voltada para a rua
	var pc := Vector2i()
	if porta_para_x:
		pc = Vector2i(hx if lx < 0 else hx + hw - 1, hy + rng.randi_range(1, hh - 2))
	else:
		pc = Vector2i(hx + rng.randi_range(1, hw - 2), hy if ly < 0 else hy + hh - 1)
	tipo[pc.y * n + pc.x] = PORTA
	ed.portas.append(pc)
	# janelas em células alternadas da borda
	for y in range(hy, hy + hh):
		for x in range(hx, hx + hw):
			var borda := (x == hx or y == hy or x == hx + hw - 1 or y == hy + hh - 1)
			var canto := (x == hx or x == hx + hw - 1) and (y == hy or y == hy + hh - 1)
			if borda and not canto and tipo[y * n + x] == PAREDE and ((x + y) % 2 == 0) and rng.randf() < 0.75:
				if Vector2i(x, y).distance_to(Vector2(pc)) > 1.5:
					tipo[y * n + x] = JANELA
					ed.janelas.append(Vector2i(x, y))
	edificios.append(ed)

func _gera_carros() -> void:
	var passo := K.QUARTEIRAO_CEL + K.RUA_CEL
	var feitos := 0
	var tent := 0
	while feitos < K.N_CARROS and tent < 2000:
		tent += 1
		var x := rng.randi_range(0, n - 3)
		var y := rng.randi_range(0, n - 3)
		var rua_h := (y % passo) < K.RUA_CEL and (x % passo) >= K.RUA_CEL
		var rua_v := (x % passo) < K.RUA_CEL and (y % passo) >= K.RUA_CEL
		if not (rua_h or rua_v): continue
		var c2 := Vector2i(x + 1, y) if rua_h else Vector2i(x, y + 1)
		# deixa pelo menos 2 células livres na seção da rua
		var off := (y % passo) if rua_h else (x % passo)
		if off < 1 or off > K.RUA_CEL - 2: continue
		if tipo[y * n + x] == RUA and tipo[c2.y * n + c2.x] == RUA:
			tipo[y * n + x] = CARRO; tipo[c2.y * n + c2.x] = CARRO
			altura_cel[y * n + x] = 1.4; altura_cel[c2.y * n + c2.x] = 1.4
			feitos += 1

func _gera_entulho() -> void:
	var feitos := 0
	var tent := 0
	var passo := K.QUARTEIRAO_CEL + K.RUA_CEL
	while feitos < K.N_ENTULHO and tent < 3000:
		tent += 1
		var x := rng.randi_range(0, n - 1)
		var y := rng.randi_range(0, n - 1)
		var t := tipo[y * n + x]
		if t == CHAO or (t == RUA and ((x % passo) % (K.RUA_CEL) == 0 or (y % passo) % K.RUA_CEL == 0) and false):
			tipo[y * n + x] = ENTULHO
			altura_cel[y * n + x] = 0.8
			feitos += 1
		elif t == RUA and rng.randf() < 0.25 and ((x % passo) == 0 or (y % passo) == 0 or (x % passo) == K.RUA_CEL - 1 or (y % passo) == K.RUA_CEL - 1):
			tipo[y * n + x] = ENTULHO
			altura_cel[y * n + x] = 0.8
			feitos += 1
	for y in n:
		for x in n:
			var t := tipo[y * n + x]
			if t == MURO: altura_cel[y * n + x] = 1.2

const VIZ := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

func res_inicial(m: int) -> float:
	match m:
		MAT_MADEIRA, MAT_LATARIA: return 30.0
		MAT_BLOCO: return 60.0
	return 100.0

func _gera_materiais() -> void:
	for y in n:
		for x in n:
			var i := y * n + x
			var t := tipo[i]
			var m := MAT_NENHUM
			match t:
				PAREDE, JANELA: m = edificios[predio[i]].mat
				PORTA: m = MAT_MADEIRA
				MURO: m = MAT_MADEIRA if ((x * 7 + y * 3) % 4 == 0) else MAT_BLOCO
				CARRO: m = MAT_LATARIA
				ENTULHO: m = MAT_CONCRETO
			mat_cel[i] = m
			res_cel[i] = res_inicial(m) if m != MAT_NENHUM else 0.0

# gasta resistência da célula; explosivo gasta tudo, bala é amortecida pelo material. Devolve true se abriu buraco.
func desgasta(i: int, quanto: float, explosivo: bool) -> bool:
	var m: int = mat_cel[i]
	if m == MAT_NENHUM: return false
	var eff := quanto
	if not explosivo:
		match m:
			MAT_TIJOLO: eff *= K.ABSORVE_TIJOLO
			MAT_CONCRETO: eff *= K.ABSORVE_CONCRETO
			MAT_BLOCO: eff *= K.ABSORVE_BLOCO
	elif m == MAT_CONCRETO:
		eff *= 0.8
	var antes := res_cel[i]
	res_cel[i] = maxf(0.0, antes - eff)
	if int(antes / 10.0) != int(res_cel[i] / 10.0): versao += 1     # desgaste visível
	if res_cel[i] <= 0.0:
		destroi(i)
		return true
	return false

# chance de a bala atravessar: cresce quando a resistência cai
func pen_chance(i: int, mg: bool) -> float:
	var m: int = mat_cel[i]
	if m == MAT_NENHUM: return 0.0
	var p: float = 1.0 - res_cel[i] / 100.0
	if m == MAT_CONCRETO: p *= 0.6
	return clampf(p + (K.PEN_MG_BONUS if mg else 0.0) * (1.0 if p > 0.0 else 0.0), 0.0, 0.95)

func res_frac_cel(i: int) -> float:
	var m: int = mat_cel[i]
	if m == MAT_NENHUM: return 1.0
	return res_cel[i] / res_inicial(m)

func res_frac_cover(ci: int) -> float:
	var cp: Dictionary = covers[ci]
	var d: Vector2i = cp.c + Vector2i(cp.dir)
	if not dentro(d): return 1.0
	return res_frac_cel(d.y * n + d.x)

func destroi(i: int) -> void:
	var t := tipo[i]
	var c := Vector2i(i % n, i / n)
	if t == CARRO:
		tipo[i] = ENTULHO
		mat_cel[i] = MAT_CONCRETO
		res_cel[i] = 100.0
		altura_cel[i] = 0.8
	else:
		tipo[i] = ESCOMBRO
		mat_cel[i] = MAT_NENHUM
		res_cel[i] = 0.0
		altura_cel[i] = 0.4
	versao += 1
	var livre := anda(c)
	for g in grades:
		g.set_point_solid(c, not livre)
	# coberturas que dependiam desta célula deixam de valer
	for v in VIZ:
		var d: Vector2i = c + v
		if not dentro(d): continue
		var l = cover_em.get(d.y * n + d.x)
		if l == null: continue
		for ci in l:
			var cp: Dictionary = covers[ci]
			if cp.c + Vector2i(cp.dir) == c: cp["valido"] = false

func _gera_covers() -> void:
	for y in n:
		for x in n:
			var c := Vector2i(x, y)
			if not anda(c): continue
			var t0 := tipo[y * n + x]
			var achados: Array = []
			for v in VIZ:
				var d: Vector2i = c + v
				if not dentro(d): continue
				var td := tipo[d.y * n + d.x]
				if t0 == PISO and td == JANELA:
					for k in range(maxi(1, andares_cel[y * n + x])):
						achados.append({"c": c, "pos": centro(c), "dir": Vector2(v), "tipo": "janela", "andar": k})
				elif t0 != PISO and (td == MURO or td == CARRO or td == ENTULHO):
					achados.append({"c": c, "pos": centro(c), "dir": Vector2(v), "tipo": "baixa"})
				elif t0 != PISO and td == PAREDE:
					achados.append({"c": c, "pos": centro(c), "dir": Vector2(v), "tipo": "parede"})
			if achados.is_empty(): continue
			var lista: Array = []
			for a in achados:
				covers.append(a)
				lista.append(covers.size() - 1)
				var b := Vector2i(int(a.pos.x / 10.0), int(a.pos.y / 10.0))
				if not cover_bucket.has(b): cover_bucket[b] = []
				cover_bucket[b].append(covers.size() - 1)
			cover_em[y * n + x] = lista

# coberturas num raio (m) em volta de p
func covers_perto(p: Vector2, raio: float, altos: bool = false) -> Array:
	var r: Array = []
	var b0 := Vector2i(int((p.x - raio) / 10.0), int((p.y - raio) / 10.0))
	var b1 := Vector2i(int((p.x + raio) / 10.0), int((p.y + raio) / 10.0))
	for by in range(b0.y, b1.y + 1):
		for bx in range(b0.x, b1.x + 1):
			var l = cover_bucket.get(Vector2i(bx, by))
			if l == null: continue
			for i in l:
				if covers[i].pos.distance_to(p) <= raio and covers[i].get("valido", true) and (altos or covers[i].get("andar", 0) == 0):
					r.append(i)
	return r

# a cobertura protege de um atirador na direção `d` (vetor unitário, da cobertura para o atirador)?
func protege(cp: Dictionary, d: Vector2) -> bool:
	if not cp.get("valido", true): return false
	var dt: float = cp.dir.dot(d)
	if cp.tipo == "janela":
		return true
	return dt > 0.34

func mult_cobertura(cp: Dictionary) -> float:
	match cp.tipo:
		"janela": return K.MULT_COB_JANELA
		"parede": return K.MULT_COB_PAREDE
	return K.MULT_COB_BAIXA

func _gera_astar() -> void:
	astar = _novo_astar()
	grades = [astar]

func _novo_astar() -> AStarGrid2D:
	var a := AStarGrid2D.new()
	a.region = Rect2i(0, 0, n, n)
	a.cell_size = Vector2(K.CELULA, K.CELULA)
	a.offset = Vector2(K.CELULA * 0.5, K.CELULA * 0.5)
	a.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	a.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	a.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	a.update()
	for y in n:
		for x in n:
			if not anda(Vector2i(x, y)):
				a.set_point_solid(Vector2i(x, y), true)
	return a

# Percorre as células entre a e b (DDA). Devolve [resultado, t_da_parede].
# resultado: 0 = livre, 1 = livre mas passa por obstáculo baixo, 2 = bloqueada por parede
func _raio(a: Vector2, b: Vector2) -> Array:
	var ax := a.x / K.CELULA
	var ay := a.y / K.CELULA
	var bx := b.x / K.CELULA
	var by := b.y / K.CELULA
	var x := clampi(int(ax), 0, n - 1)
	var y := clampi(int(ay), 0, n - 1)
	var ex := clampi(int(bx), 0, n - 1)
	var ey := clampi(int(by), 0, n - 1)
	var dx := bx - ax
	var dy := by - ay
	var sx := 1 if dx > 0.0 else -1
	var sy := 1 if dy > 0.0 else -1
	var tdx := absf(1.0 / dx) if absf(dx) > 0.000001 else 1e30
	var tdy := absf(1.0 / dy) if absf(dy) > 0.000001 else 1e30
	var tmx := (((x + 1) - ax) if sx > 0 else (ax - x)) * tdx
	var tmy := (((y + 1) - ay) if sy > 0 else (ay - y)) * tdy
	var res := 0
	var guarda := 0
	while (x != ex or y != ey) and guarda < 400:
		guarda += 1
		var t_ent := 0.0
		if tmx < tmy:
			t_ent = tmx; tmx += tdx; x += sx
		else:
			t_ent = tmy; tmy += tdy; y += sy
		if x < 0 or y < 0 or x >= n or y >= n: break
		if x == ex and y == ey: break
		var t := tipo[y * n + x]
		if t == PAREDE: return [2, t_ent]
		if t == MURO or t == CARRO or t == ENTULHO: res = 1
	return [res, 1.0]

const PE := 3.2   # pé-direito: altura de um andar (m)

# A faixa de alturas [z0, z1] do raio dentro da célula bate em algo sólido?
func _bloqueia(i: int, t: int, z0: float, z1: float) -> bool:
	match t:
		PAREDE:
			return z0 < andares_cel[i] * PE
		JANELA:
			var h: float = andares_cel[i] * PE
			if z0 >= h: return false
			var k: float = floorf(maxf(z0, 0.0) / PE)
			return not (z0 >= k * PE + 0.9 and z1 <= k * PE + 2.1)   # só passa pelo vão da janela
		PORTA:
			var h2: float = andares_cel[i] * PE
			if z0 >= h2: return false
			return z1 > 2.4
		MURO: return z0 < 1.2
		CARRO: return z0 < 1.5
		ENTULHO: return z0 < 0.8
		ESCOMBRO: return z0 < 0.4
		PISO:
			var na: int = andares_cel[i]
			for k in range(1, na):
				if z1 > PE * k - 0.3 and z0 < PE * k: return true
	return false

# Raio 3D de (a, za) até (b, zb) contra a geometria do mapa (paredes por andar, janelas, portas,
# muros baixos, carros, entulho, lajes). Devolve o parâmetro t (0..1) onde para; 1.0 = livre.
func raio3(a: Vector2, za: float, b: Vector2, zb: float, testa_inicio: bool = false) -> float:
	var ax := a.x / K.CELULA
	var ay := a.y / K.CELULA
	var bx := b.x / K.CELULA
	var by := b.y / K.CELULA
	var x := clampi(int(ax), 0, n - 1)
	var y := clampi(int(ay), 0, n - 1)
	var ex := int(bx)
	var ey := int(by)
	var dx := bx - ax
	var dy := by - ay
	var sx := 1 if dx > 0.0 else -1
	var sy := 1 if dy > 0.0 else -1
	var tdx := absf(1.0 / dx) if absf(dx) > 0.000001 else 1e30
	var tdy := absf(1.0 / dy) if absf(dy) > 0.000001 else 1e30
	var tmx := (((x + 1) - ax) if sx > 0 else (ax - x)) * tdx
	var tmy := (((y + 1) - ay) if sy > 0 else (ay - y)) * tdy
	var dz := zb - za
	if testa_inicio:
		var i0 := y * n + x
		var t0 := tipo[i0]
		if t0 != CHAO and t0 != RUA:
			var t_sai0 := minf(minf(tmx, tmy), 1.0)
			if _bloqueia(i0, t0, minf(za, za + dz * t_sai0), maxf(za, za + dz * t_sai0)):
				ult_bloqueio = i0
				ult_saida = t_sai0
				return 0.0
	var guarda := 0
	while (x != ex or y != ey) and guarda < 500:
		guarda += 1
		var t_ent := 0.0
		if tmx < tmy:
			t_ent = tmx; tmx += tdx; x += sx
		else:
			t_ent = tmy; tmy += tdy; y += sy
		if t_ent >= 1.0: break
		if x < 0 or y < 0 or x >= n or y >= n:
			ult_bloqueio = -1
			return t_ent
		if x == ex and y == ey: break
		var i := y * n + x
		var t := tipo[i]
		if t != CHAO and t != RUA:
			var t_sai := minf(minf(tmx, tmy), 1.0)
			var z_a := za + dz * t_ent
			var z_b := za + dz * t_sai
			if _bloqueia(i, t, minf(z_a, z_b), maxf(z_a, z_b)):
				ult_bloqueio = i
				ult_saida = t_sai
				return t_ent
	return 1.0

func vista(a: Vector2, b: Vector2) -> int:
	return _raio(a, b)[0]

# ponto onde um tiro de a para b bate numa parede (ou b, se livre)
func ponto_de_impacto(a: Vector2, b: Vector2) -> Vector2:
	var r := _raio(a, b)
	if r[0] == 2:
		return a.lerp(b, maxf(0.0, r[1] - 0.02))
	return b

# célula andável mais próxima
func livre_perto(c: Vector2i, raio: int = 8) -> Vector2i:
	if anda(c): return c
	for r in range(1, raio + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(abs(dx), abs(dy)) != r: continue
				var d := Vector2i(c.x + dx, c.y + dy)
				if anda(d): return d
	return c

func caminho(a: Vector2, b: Vector2, grade: AStarGrid2D = null) -> Array:
	var g: AStarGrid2D = grade if grade != null else astar
	var ca := livre_perto(cel(a))
	var cb := livre_perto(cel(b))
	var pts: PackedVector2Array = g.get_point_path(ca, cb)
	var r: Array = []
	for i in pts.size():
		r.append(pts[i])
	return r

func edificio_em(p: Vector2) -> int:
	var c := cel(p)
	return predio[c.y * n + c.x]

func quarteirao_em(p: Vector2) -> int:
	var c := cel(p)
	for i in quarteiroes.size():
		if quarteiroes[i].has_point(c): return i
	return -1

func centro_quarteirao(i: int) -> Vector2:
	var r: Rect2i = quarteiroes[i]
	return Vector2((r.position.x + r.size.x * 0.5) * K.CELULA, (r.position.y + r.size.y * 0.5) * K.CELULA)

func nome_lugar(p: Vector2) -> String:
	var e := edificio_em(p)
	if e >= 0: return "a casa " + CORES[edificios[e].cor]
	# casa mais próxima em até 14 m
	var melhor := -1
	var md := 14.0
	for ed in edificios:
		var r: Rect2i = ed.rect
		var cc := centro(Vector2i(r.position.x + r.size.x / 2, r.position.y + r.size.y / 2))
		var d := cc.distance_to(p)
		if d < md: md = d; melhor = ed.id
	if melhor >= 0: return "a casa " + CORES[edificios[melhor].cor]
	return "o ponto (%d, %d)" % [int(p.x), int(p.y)]
