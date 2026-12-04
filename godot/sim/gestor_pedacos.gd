extends RefCounted
# Decide quais pedaços ficam com dados completos (sim/pedaco.gd) e quais só no resumo (sim/gerador_pais.gd).
# Regra: pedaço detalhado = o que tem tropa ou câmera dentro, mais os vizinhos a `raio` pedaços (a bala e a
# visão de 160 m atravessam a divisa). O resto é descartado (cache limitado, o mais antigo sai primeiro).
# Gerar um pedaço leva ~0,4 s: por isso há `pede()` (WorkerThreadPool) + `recolhe()` por quadro, para aquecer
# os vizinhos antes de a tropa chegar na divisa.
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

# Geração em segundo plano (WorkerThreadPool). O pedaço só depende de (semente, pedaço) e de leituras do país:
# o resultado é igual em qualquer ordem e em qualquer thread (testado em testes/mapa_pais.gd).
var _tarefas := {}           # Vector2i -> id da tarefa
var _prontos := {}           # Vector2i -> Pedaco (escrito pela thread sob _trava)
var _trava := Mutex.new()

func pede(p: Vector2i) -> void:
	if cache.has(p) or _tarefas.has(p): return
	_tarefas[p] = WorkerThreadPool.add_task(_gera_em_thread.bind(p), false, "pedaco")

func _gera_em_thread(p: Vector2i) -> void:
	var pd = Pedaco.new(pais, p)
	_trava.lock()
	_prontos[p] = pd
	_trava.unlock()

# chamado todo quadro na thread principal: recolhe o que ficou pronto. Devolve os pedaços que acabaram de chegar.
func recolhe() -> Array:
	var chegou: Array = []
	for p in _tarefas.keys():
		if WorkerThreadPool.is_task_completed(_tarefas[p]):
			WorkerThreadPool.wait_for_task_completion(_tarefas[p])
			if _coleta(p): chegou.append(p)
	return chegou

func _coleta(p: Vector2i) -> bool:
	_tarefas.erase(p)
	_trava.lock()
	var pd = _prontos.get(p)
	_prontos.erase(p)
	_trava.unlock()
	if pd == null or cache.has(p): return false
	passo_uso += 1
	uso[p] = passo_uso
	cache[p] = pd
	geradas += 1
	tempos_ms.append(pd.t_gera_ms)
	_poda(p)
	return true

func pendentes() -> int:
	return _tarefas.size()

func espera_todos() -> void:
	for p in _tarefas.keys():
		WorkerThreadPool.wait_for_task_completion(_tarefas[p])
		_coleta(p)

func obtem(p: Vector2i):
	passo_uso += 1
	uso[p] = passo_uso
	if cache.has(p): return cache[p]
	if _tarefas.has(p):             # já pedido em segundo plano: espera esse mesmo
		WorkerThreadPool.wait_for_task_completion(_tarefas[p])
		_coleta(p)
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

# versão em segundo plano de atualiza(): só pede; os pedaços chegam por recolhe()
func atualiza_fundo(focos: Array, raio: int = 1) -> void:
	for f in focos:
		for dy in range(-raio, raio + 1):
			for dx in range(-raio, raio + 1):
				var p: Vector2i = f + Vector2i(dx, dy)
				if p.x < 0 or p.y < 0 or p.x >= pais.nc or p.y >= pais.nc: continue
				pede(p)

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
