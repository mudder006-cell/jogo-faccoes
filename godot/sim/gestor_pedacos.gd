extends RefCounted
# Decide quais pedaços ficam com dados completos (sim/pedaco.gd) e quais só no resumo (sim/gerador_pais.gd).
# Regra: pedaço detalhado = o que tem tropa ou câmera dentro, mais os vizinhos a `raio` pedaços (a bala e a
# visão de 160 m atravessam a divisa). O resto é descartado (cache limitado, o mais antigo sai primeiro).
# Obs.: gerar um pedaço bloqueia ~0,2-0,3 s. Etapa 2: gerar em segundo plano (WorkerThreadPool) e
# aquecer os vizinhos antes de a tropa chegar na divisa.
const GP = preload("res://sim/gerador_pais.gd")
const Pedaco = preload("res://sim/pedaco.gd")

var pais
var cache := {}              # Vector2i -> Pedaco
var uso := {}                # Vector2i -> último passo de uso
var passo_uso := 0
var max_cache := 16
var geradas := 0
var tempos_ms: Array = []

func _init(p_pais) -> void:
	pais = p_pais

func tem(p: Vector2i) -> bool:
	return cache.has(p)

func obtem(p: Vector2i):
	passo_uso += 1
	uso[p] = passo_uso
	if cache.has(p): return cache[p]
	var pd = Pedaco.new(pais, p)
	cache[p] = pd
	geradas += 1
	tempos_ms.append(pd.t_gera_ms)
	_poda(p)
	return pd

func _poda(protegido: Vector2i) -> void:
	while cache.size() > max_cache:
		var pior := Vector2i(-1, -1)
		var pt := 1 << 60
		for k in cache:
			if k == protegido: continue
			if uso[k] < pt: pt = uso[k]; pior = k
		if pior.x < 0: return
		cache.erase(pior)
		uso.erase(pior)

# garante os pedaços a `raio` dos focos (lista de Vector2i); devolve os recém-criados
func atualiza(focos: Array, raio: int = 1) -> Array:
	var novos: Array = []
	for f in focos:
		for dy in range(-raio, raio + 1):
			for dx in range(-raio, raio + 1):
				var p: Vector2i = f + Vector2i(dx, dy)
				if p.x < 0 or p.y < 0 or p.x >= pais.nc or p.y >= pais.nc: continue
				if not cache.has(p): novos.append(p)
				obtem(p)
	return novos

# caminho completo: grosso (grafo de pedaços) + fino (A* da grade do pedaço) onde o pedaço está carregado.
# Devolve {grosso: [[x, y], ...] global, fino: {ped: [Vector2 locais]}, pedacos: [...]}
func caminho(ax: float, ay: float, bx: float, by: float) -> Dictionary:
	var ids: Array = pais.caminho_pedacos(ax, ay, bx, by)
	var pts: Array = [[ax, ay]]
	for i in range(1, ids.size()): pts.append(pais.portal(ids[i - 1], ids[i]))
	pts.append([bx, by])
	var fino := {}
	for i in ids.size():
		var p: Vector2i = ids[i]
		if not cache.has(p): continue
		var a: Array = pts[i]
		var b: Array = pts[i + 1]
		var la := Vector2(clampf(a[0] - p.x * GP.PED, 0.0, GP.PED - 1.0), clampf(a[1] - p.y * GP.PED, 0.0, GP.PED - 1.0))
		var lb := Vector2(clampf(b[0] - p.x * GP.PED, 0.0, GP.PED - 1.0), clampf(b[1] - p.y * GP.PED, 0.0, GP.PED - 1.0))
		fino[p] = cache[p].caminho(la, lb)
	return {"grosso": pts, "fino": fino, "pedacos": ids}
