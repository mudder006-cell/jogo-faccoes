extends Node3D
# Desenha o país: terreno em ladrilhos (de resumo) + pedaços detalhados onde há câmera/tropa.
# ORIGEM FLUTUANTE: cada nó fica em (pedaço - origem) * 500 m, e a malha de cada ladrilho/pedaço usa
# coordenadas locais. Assim nenhum vértice passa de ~2 km do nó (sem tremor longe da origem do mundo).
const GP = preload("res://sim/gerador_pais.gd")
const Pedaco = preload("res://sim/pedaco.gd")

const LADRILHO := 4              # pedaços por ladrilho de terreno (2 km)
const PASSO_T := 100.0           # metros entre vértices do terreno
const AREIA := Color(0.80, 0.70, 0.52)
const ROCHA := Color(0.62, 0.53, 0.42)
const VERDE := Color(0.33, 0.46, 0.22)
const EXAG := 1.0               # relevo na escala real: a altura da tela é a mesma que vale no combate
const FUNDO_T := 2.0            # o terreno de resumo fica 2 m abaixo, para o chão detalhado dos pedaços ficar por cima
const AGUA_COR := Color(0.18, 0.40, 0.56)

var pais
var origem := Vector2i.ZERO
var tiles := {}          # Vector2i(ladrilho) -> MeshInstance3D
var overlays := {}       # ped -> Node3D (estradas, rio, quarteirões do resumo)
var detalhes := {}       # ped -> Node3D
var mat_cor: StandardMaterial3D
var mat_agua: StandardMaterial3D
var rot_itens: Array = []      # rótulos 3D (regiões e pontos estratégicos), só para capturas e mapa
var rot_no: Node3D

# liga/desliga os rótulos: regiões do país, mar, porto, refinaria, represa, passo, aeroporto, capital...
func rotulos(ligar: bool, escala: float = 1.0) -> void:
	for it in rot_itens: it.no.queue_free()
	rot_itens.clear()
	if not ligar: return
	var tx: Array = [["MONTANHA DO NORTE", 14000.0, 1000.0, Color(0.95, 0.9, 0.8)], ["VALE DO RIO", 6500.0, 12500.0, Color(0.85, 1.0, 0.8)],
		["DESERTO DO SUL", 7000.0, 18500.0, Color(1.0, 0.9, 0.55)], ["MAR", 5500.0, 23300.0, Color(0.7, 0.9, 1.0)]]
	for r in tx:
		_rotulo(r[0], r[1], r[2], r[3], 1300.0 * escala, 600.0)
	var cores := {"governo": Color(1, 0.85, 0.2), "porto": Color(0.5, 0.8, 1), "refinaria": Color(1, 0.6, 0.3), "represa": Color(0.5, 0.8, 1), "passo": Color(1, 1, 1), "aeroporto": Color(0.9, 0.9, 0.9), "ponte": Color(0.8, 0.8, 0.8), "cidadela": Color(1, 0.8, 0.5)}
	for p in pais.pontos:
		if p.tipo == "ponte" or p.tipo == "governo" or p.tipo == "cidadela": continue
		_rotulo(p.nome, p.x, p.y, cores.get(p.tipo, Color.WHITE), 520.0 * escala, 300.0)
	for p in pais.inicios:
		_rotulo("Facção %d" % p.faccao, p.x, p.y, Color(1.0, 0.4, 0.4), 420.0 * escala, 250.0)
	for c in pais.cidades:
		_rotulo(c.nome, c.x, c.y, Color(1, 1, 1), 420.0 * escala, 350.0)
	rebase(origem)

func _rotulo(texto: String, gx: float, gy: float, cor: Color, altura_letra: float, y: float) -> void:
	var lb := Label3D.new()
	lb.text = texto
	lb.font_size = 48
	lb.pixel_size = altura_letra / 48.0
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.no_depth_test = true
	lb.modulate = cor
	lb.outline_size = 14
	lb.outline_modulate = Color(0, 0, 0, 0.9)
	lb.fixed_size = false
	add_child(lb)
	rot_itens.append({"no": lb, "gx": gx, "gy": gy, "gh": y + pais.altura(gx, gy)})

func construir(p_pais) -> void:
	pais = p_pais
	mat_cor = StandardMaterial3D.new()
	mat_cor.vertex_color_use_as_albedo = true
	mat_cor.roughness = 1.0
	mat_agua = StandardMaterial3D.new()
	mat_agua.albedo_color = AGUA_COR
	mat_agua.roughness = 0.25
	mat_agua.metallic = 0.2
	var nt := int(ceil(float(pais.nc) / LADRILHO))
	for ty in nt:
		for tx in nt: _ladrilho(Vector2i(tx, ty))
	for p in pais.seg_por_ped:
		_overlay(p)
	for y in pais.nc:
		for x in pais.nc:
			if pais._perto_de_algo(Vector2i(x, y)): _overlay(Vector2i(x, y))
	for y in pais.nc:
		for x in pais.nc:
			if pais.flags[y * pais.nc + x] & GP.F_RIO: _overlay(Vector2i(x, y))
	rebase(origem)

func _pos_no(p: Vector2i) -> Vector3:
	var r := GP.relativo(p, origem)
	return Vector3(r.x, 0.0, r.y)

# muda a origem flutuante: reposiciona todos os nós (números sempre pequenos)
func rebase(nova: Vector2i) -> void:
	origem = nova
	for it in rot_itens:
		it.no.position = Vector3(it.gx - origem.x * GP.PED, it.gh, it.gy - origem.y * GP.PED)
	for t in tiles:
		tiles[t].position = _pos_no(t * LADRILHO)
	for p in overlays: overlays[p].position = _pos_no(p)
	for p in detalhes: detalhes[p].position = _pos_no(p)

func _ladrilho(t: Vector2i) -> void:
	var p0: Vector2i = t * LADRILHO
	var nq := int(LADRILHO * GP.PED / PASSO_T)
	var gx0: float = p0.x * GP.PED
	var gy0: float = p0.y * GP.PED
	var alt := PackedFloat32Array()
	alt.resize((nq + 3) * (nq + 3))
	var tem_colina := false
	for tl in pais.tells:
		if tl.x > gx0 - 400.0 and tl.x < gx0 + LADRILHO * GP.PED + 400.0 and tl.y > gy0 - 400.0 and tl.y < gy0 + LADRILHO * GP.PED + 400.0: tem_colina = true
	for j in nq + 3:
		for i in nq + 3:
			var xx: float = gx0 + (i - 1) * PASSO_T
			var yy: float = gy0 + (j - 1) * PASSO_T
			var hh: float = pais.altura(xx, yy)
			if tem_colina:       # envelope inferior: o terreno grosso nunca fura o chão detalhado da colina
				for o in [Vector2(-50, -50), Vector2(50, -50), Vector2(-50, 50), Vector2(50, 50)]:
					hh = minf(hh, pais.altura(xx + o.x, yy + o.y))
			alt[j * (nq + 3) + i] = maxf(hh, -0.8)         # mar: superfície plana (o fundo só vale no combate)
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var cs := PackedColorArray()
	var idx := PackedInt32Array()
	for j in nq + 1:
		for i in nq + 1:
			var gx: float = gx0 + i * PASSO_T
			var gy: float = gy0 + j * PASSO_T
			if gx > pais.tam or gy > pais.tam:
				pass
			var h: float = alt[(j + 1) * (nq + 3) + i + 1]
			var hx: float = alt[(j + 1) * (nq + 3) + i + 2] - alt[(j + 1) * (nq + 3) + i]
			var hz: float = alt[(j + 2) * (nq + 3) + i + 1] - alt[j * (nq + 3) + i + 1]
			vs.append(Vector3(i * PASSO_T, h * EXAG - FUNDO_T, j * PASSO_T))
			ns.append(Vector3(-hx * EXAG, 2.0 * PASSO_T, -hz * EXAG).normalized())
			cs.append(_cor_terreno(gx, gy, h).srgb_to_linear())
	for j in nq:
		for i in nq:
			var a := j * (nq + 1) + i
			idx.append_array([a, a + 1, a + nq + 1, a + 1, a + nq + 2, a + nq + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_COLOR] = cs
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.material_override = mat_cor
	add_child(mi)
	tiles[t] = mi

func _cor_terreno(gx: float, gy: float, h: float) -> Color:
	var c := AREIA
	var pp := GP.ped_de(gx, gy)
	var ok: bool = pp.x >= 0 and pp.y >= 0 and pp.x < pais.nc and pp.y < pais.nc
	var s := GP.SOLO_AREIA
	if ok:
		var f: int = pais.flags[pp.y * pais.nc + pp.x]
		if f & (GP.F_RIO | GP.F_ROCA): s = pais.solo_em(gx, gy, h)
		if pais.bairro_em_global(gx, gy) != 0: s = GP.SOLO_TERRA
	var dcm: float = gy - pais.costa_y(gx)
	if dcm > -60.0 and ok:
		if dcm > 0.0: return AGUA_COR.lerp(Color(0.10, 0.28, 0.48), clampf(dcm / 1600.0, 0.0, 0.8))
		return Color(0.86, 0.80, 0.62)
	match s:
		GP.SOLO_MARGEM, GP.SOLO_AGUA: c = VERDE
		GP.SOLO_CAMPO: c = Color(0.46, 0.52, 0.27)
		GP.SOLO_LEITO: c = Color(0.72, 0.64, 0.50)
		GP.SOLO_TERRA: c = Color(0.66, 0.58, 0.44)
	if h > 8.0: c = c.lerp(ROCHA, clampf((h - 8.0) / 50.0, 0.0, 0.9))
	if h > 90.0: c = c.lerp(Color(0.78, 0.76, 0.72), clampf((h - 90.0) / 220.0, 0.0, 0.8))      # topo claro: serra e passo
	var rg: int = pais.regiao_em(gx, gy) if ok else 1
	if rg == GP.R_MONTANHA: c = c.lerp(Color(0.50, 0.46, 0.40), 0.30)
	elif rg == GP.R_DESERTO: c = c.lerp(Color(0.88, 0.74, 0.46), 0.35)
	var r := GP.alea(int(gx / PASSO_T), int(gy / PASSO_T), 3)
	return c.lightened((r - 0.5) * 0.08)

# ---------- resumo por pedaço: estrada, rio, quarteirões ----------
func _overlay(p: Vector2i) -> void:
	if overlays.has(p): return
	var no := Node3D.new()
	add_child(no)
	overlays[p] = no
	var gx0: float = p.x * GP.PED
	var gy0: float = p.y * GP.PED
	# estradas
	var vs := PackedVector3Array()
	var cs := PackedColorArray()
	var idx := PackedInt32Array()
	for s in pais.seg_por_ped.get(p, []):
		var dx: float = s[2] - s[0]
		var dy: float = s[3] - s[1]
		var l := maxf(sqrt(dx * dx + dy * dy), 0.001)
		var nx: float = -dy / l * (s[4] * 1.05 + 0.5)
		var ny: float = dx / l * (s[4] * 1.05 + 0.5)
		var h0: float = pais.altura(s[0], s[1]) * EXAG + 0.6
		var h1: float = pais.altura(s[2], s[3]) * EXAG + 0.6
		var b := vs.size()
		vs.append(Vector3(s[0] - gx0 + nx, h0, s[1] - gy0 + ny)); vs.append(Vector3(s[0] - gx0 - nx, h0, s[1] - gy0 - ny))
		vs.append(Vector3(s[2] - gx0 + nx, h1, s[3] - gy0 + ny)); vs.append(Vector3(s[2] - gx0 - nx, h1, s[3] - gy0 - ny))
		var cl: float = s[5] if s.size() > 5 else 0.0
		var cor := Color(0.27, 0.27, 0.28) if (s[4] >= 5.0 or cl >= 2.0) else Color(0.5, 0.44, 0.34)
		if cl == 1.0: cor = Color(0.5, 0.44, 0.34)
		for k in 4: cs.append(cor.srgb_to_linear())
		idx.append_array([b, b + 1, b + 2, b + 1, b + 3, b + 2, b, b + 2, b + 1, b + 1, b + 2, b + 3])
	if vs.size() > 0:
		_malha(no, vs, cs, idx, mat_cor, "Estradas")
	# rio
	if pais.flags[p.y * pais.nc + p.x] & GP.F_RIO:
		var rv := PackedVector3Array()
		var ri := PackedInt32Array()
		var passos := 20
		for i in passos + 1:
			var y := gy0 + i * GP.PED / passos
			var xr: float = pais.rio_x(y)
			y = minf(y, pais.costa_y(xr) + 40.0)          # o rio termina na costa
			var mw: float = pais.rio_meia(y)
			rv.append(Vector3(xr - mw - gx0, 0.25, y - gy0)); rv.append(Vector3(xr + mw - gx0, 0.25, y - gy0))
		for i in passos:
			var b := i * 2
			ri.append_array([b, b + 1, b + 2, b + 1, b + 3, b + 2, b, b + 2, b + 1, b + 1, b + 2, b + 3])
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = rv
		arr[Mesh.ARRAY_INDEX] = ri
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance3D.new()
		mi.mesh = am
		mi.material_override = mat_agua
		no.add_child(mi)
	# quarteirões do resumo (um bloco por macro de 50 m)
	if pais._perto_de_algo(p):
		var m: PackedByteArray = pais.macros_do_pedaco(p)
		var caixas: Array = []
		for my in GP.MACRO_N:
			for mx in GP.MACRO_N:
				var b: int = m[my * 10 + mx]
				if b == 0: continue
				var gmx: int = p.x * 10 + mx
				var gmy: int = p.y * 10 + my
				var r := GP.alea(gmx, gmy, 9)
				var cx := mx * 50.0 + 25.0
				var cz := my * 50.0 + 25.0
				var y0: float = pais.altura(gx0 + cx, gy0 + cz) * EXAG
				match b:
					GP.B_VELHA: caixas.append([Vector3(cx, y0 + 4.5 + r * 3.0, cz), Vector3(46, 9.0 + r * 6.0, 46), Color(0.74, 0.65, 0.52).lightened(r * 0.1 - 0.05)])
					GP.B_TORRES: caixas.append([Vector3(cx, y0 + 11.0 + r * 4.0, cz), Vector3(46, 22.0 + r * 8.0, 46), Color(0.74, 0.62, 0.48).lightened(r * 0.14 - 0.07)])
					GP.B_CIDADELA: caixas.append([Vector3(cx, y0 + 3.5, cz), Vector3(44, 7.0, 44), Color(0.72, 0.62, 0.46).lightened(r * 0.1 - 0.05)])
					GP.B_AERO: caixas.append([Vector3(cx, y0 + 3.0, cz), Vector3(44, 6.0, 30), Color(0.78, 0.78, 0.76)])
					GP.B_NOVO:
						caixas.append([Vector3(cx - 11, y0 + 8 + r * 10.0, cz), Vector3(18, 16 + r * 20.0, 38), Color(0.8, 0.79, 0.76).darkened(r * 0.1)])
						caixas.append([Vector3(cx + 12, y0 + 6, cz), Vector3(14, 12.0, 30), Color(0.74, 0.68, 0.6)])
					GP.B_INDUSTRIAL: caixas.append([Vector3(cx, y0 + 4, cz), Vector3(40, 8, 34), Color(0.74, 0.74, 0.72)])
					GP.B_PORTO:
						if r > 0.45: caixas.append([Vector3(cx, y0 + 2.0, cz), Vector3(42, 4.0, 30), Color(0.62, 0.30, 0.22).lerp(Color(0.2, 0.3, 0.5), r)])
						else: caixas.append([Vector3(cx, y0 + 4.0, cz), Vector3(36, 8.0, 30), Color(0.7, 0.72, 0.74)])
					GP.B_REFINARIA: caixas.append([Vector3(cx, y0 + 6.0, cz), Vector3(34, 12.0 + r * 16.0, 34), Color(0.88, 0.88, 0.86).darkened(r * 0.15)])
					GP.B_PERIFERIA:
						if r > 0.35: caixas.append([Vector3(cx, y0 + 2.5, cz), Vector3(24, 5, 20), Color(0.8, 0.72, 0.6).darkened(r * 0.1)])
					GP.B_VILA: caixas.append([Vector3(cx, y0 + 3.0, cz), Vector3(30, 6, 30), Color(0.7, 0.58, 0.45)])
					GP.B_RUINA: caixas.append([Vector3(cx, y0 + 1.5, cz), Vector3(20, 3, 20), Color(0.55, 0.5, 0.44)])
		if not caixas.is_empty():
			var mm := _multimesh(caixas)
			mm.name = "Resumo"
			no.add_child(mm)

func _malha(no: Node3D, vs: PackedVector3Array, cs: PackedColorArray, idx: PackedInt32Array, mat: Material, nome: String = "") -> void:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_COLOR] = cs
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.material_override = mat
	if nome != "": mi.name = nome
	no.add_child(mi)

func _multimesh(lista: Array) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	mm.mesh = box
	mm.instance_count = lista.size()
	for i in lista.size():
		var it: Array = lista[i]
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(it[1]), it[0]))
		mm.set_instance_color(i, it[2].srgb_to_linear())
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat_cor
	return mi

# ---------- pedaço detalhado ----------
func tem_detalhe(p: Vector2i) -> bool:
	return detalhes.has(p)

func esconde_detalhe(p: Vector2i) -> void:
	if not detalhes.has(p): return
	detalhes[p].queue_free()
	detalhes.erase(p)
	_mostra_resumo(p, true)

func _mostra_resumo(p: Vector2i, v: bool) -> void:
	if not overlays.has(p): return
	for nome in ["Resumo", "Estradas"]:
		if overlays[p].has_node(nome): overlays[p].get_node(nome).visible = v

func mostra_detalhe(pd) -> void:
	var p: Vector2i = pd.ped
	if detalhes.has(p): return
	var no := _constroi_pedaco(pd)
	no.position = _pos_no(p)
	add_child(no)
	detalhes[p] = no
	_mostra_resumo(p, false)

func _cor_predio(ed: Dictionary) -> Color:
	var r := GP.alea(ed.id, ed.rect.position.x, 17)
	var c := Color(0.8, 0.72, 0.58)
	match ed.tipo_ed:
		Pedaco.E_PATIO: c = Color(0.8, 0.72, 0.58)
		Pedaco.E_TORRE: c = Color(0.72, 0.6, 0.46)
		Pedaco.E_PREDIO:
			c = Color(0.82, 0.8, 0.76) if ed.mat == 4 else (Color(0.78, 0.7, 0.58) if ed.mat == 3 else Color(0.84, 0.79, 0.7))
		Pedaco.E_GALPAO: c = Color(0.74, 0.78, 0.82)
		Pedaco.E_SILO: c = Color(0.88, 0.88, 0.86)
		Pedaco.E_MESQUITA: c = Color(0.9, 0.87, 0.78)
		Pedaco.E_MINARETE: c = Color(0.9, 0.84, 0.68)
		Pedaco.E_SOUK: c = Color(0.55, 0.42, 0.33)
		Pedaco.E_VILA: c = Color(0.74, 0.62, 0.48)
		Pedaco.E_BARRACO: c = Color(0.6, 0.55, 0.5)
		Pedaco.E_PALACIO: c = Color(0.86, 0.8, 0.66)
		Pedaco.E_MURALHA: c = Color(0.66, 0.57, 0.44)
		Pedaco.E_NAVIO: c = Color(0.55, 0.16, 0.14) if ed.id % 2 == 0 else Color(0.18, 0.28, 0.45)
		Pedaco.E_GUINDASTE: c = Color(0.9, 0.55, 0.12)
		Pedaco.E_TANQUE: c = Color(0.92, 0.92, 0.9)
		Pedaco.E_CHAMINE: c = Color(0.6, 0.6, 0.62)
		Pedaco.E_QUEBRAMAR: c = Color(0.5, 0.48, 0.45)
	var var_cor := 0.34 if ed.tipo_ed == Pedaco.E_TORRE else (0.22 if ed.tipo_ed == Pedaco.E_PATIO else 0.14)
	return c.lightened((r - 0.5) * var_cor)

func _constroi_pedaco(pd) -> Node3D:
	var no := Node3D.new()
	no.name = "Pedaco_%d_%d" % [pd.ped.x, pd.ped.y]
	var n: int = pd.n
	var C := 2.0
	# chão: uma textura de 1 pixel por célula
	var dados := PackedByteArray()
	dados.resize(n * n * 3)
	for y in n:
		var o := y * n
		for x in n:
			var i := o + x
			var t: int = pd.tipo[i]
			var c := AREIA
			match t:
				1:
					var b: int = pd.macros[(y / 25) * 10 + x / 25]
					var sl: int = pd.solo[i]
					c = Color(0.29, 0.29, 0.31) if (sl == 12 or b == 2 or b == 3 or b == 9) else Color(0.55, 0.48, 0.38)
					if sl == 11: c = Color(0.4, 0.38, 0.36)
					if sl == 13: c = Color(0.52, 0.52, 0.54)
				7: c = Color(0.29, 0.29, 0.31)
				10: c = AGUA_COR
				0, 6, 8, 9:
					match int(pd.solo[i]):
						1: c = Color(0.66, 0.58, 0.44)
						2: c = ROCHA
						3: c = Color(0.46, 0.52, 0.27) if (((y / 3) % 2) == 0) else Color(0.5, 0.5, 0.28)
						4: c = VERDE
						6: c = Color(0.36, 0.31, 0.26)
						7: c = Color(0.72, 0.64, 0.5)
						9: c = Color(0.74, 0.7, 0.62)
						11: c = Color(0.4, 0.38, 0.36)
						13: c = Color(0.5, 0.5, 0.52)
						14: c = Color(0.86, 0.80, 0.62)
				_: c = Color(0.6, 0.56, 0.5)
			if int(pd.solo[i]) == 11 and t == 1: c = Color(0.4, 0.38, 0.36)
			var h := float(((x * 73856093) ^ (y * 19349663)) & 255) / 255.0 - 0.5
			dados[i * 3] = int(clampf(c.r + h * 0.025, 0.0, 1.0) * 255.0)
			dados[i * 3 + 1] = int(clampf(c.g + h * 0.025, 0.0, 1.0) * 255.0)
			dados[i * 3 + 2] = int(clampf(c.b + h * 0.025, 0.0, 1.0) * 255.0)
	var rgc: int = pais.regiao_em(pd.gx0 + 250.0, pd.gy0 + 250.0)
	if rgc != GP.R_VALE:
		var tc := Color(0.50, 0.46, 0.40) if rgc == GP.R_MONTANHA else Color(0.88, 0.74, 0.46)
		var tf := 0.30 if rgc == GP.R_MONTANHA else 0.35
		for i in n * n:
			if pd.tipo[i] == 0 and (int(pd.solo[i]) == 0 or int(pd.solo[i]) == 2):
				var o3 := i * 3
				var c0 := Color(dados[o3] / 255.0, dados[o3 + 1] / 255.0, dados[o3 + 2] / 255.0).lerp(tc, tf)
				dados[o3] = int(c0.r * 255.0); dados[o3 + 1] = int(c0.g * 255.0); dados[o3 + 2] = int(c0.b * 255.0)
	var img := Image.create_from_data(n, n, false, Image.FORMAT_RGB8, dados)
	var mi := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.roughness = 1.0
	if pd.elev.is_empty():
		var pm := PlaneMesh.new()
		pm.size = Vector2(n * C, n * C)
		mi.mesh = pm
		mi.position = Vector3(n * C * 0.5, pd.elev_base + 0.05, n * C * 0.5)
	else:
		mi.mesh = _terreno_pedaco(pd)       # relevo de verdade (cidadela, encostas): malha de 8 m com a elevação do combate
		mi.position = Vector3(0.0, 0.05, 0.0)
	mi.material_override = mat
	no.add_child(mi)
	# caixas
	var caixas: Array = []
	for y in n:
		var x := 0
		var o := y * n
		while x < n:
			var i := o + x
			var id: int = pd.predio[i]
			var t: int = pd.tipo[i]
			if id >= 0 and pd.andares_cel[i] > 0:
				var x0 := x
				while x < n and pd.predio[o + x] == id and pd.andares_cel[o + x] > 0: x += 1
				var ed: Dictionary = pd.edificios[id]
				var h: float = pd.altura_cel[i]
				if ed.tipo_ed == Pedaco.E_GALPAO: h = 7.5
				var cor := _cor_predio(ed)
				var w := (x - x0) * C
				caixas.append([Vector3((x0 * C + w * 0.5), h * 0.5, y * C + C * 0.5), Vector3(w, h, C), cor])
				continue
			if t == 6:
				var x0 := x
				while x < n and pd.tipo[o + x] == 6 and pd.altura_cel[o + x] == pd.altura_cel[i]: x += 1
				var w := (x - x0) * C
				var hm: float = maxf(pd.altura_cel[i], 1.2)
				caixas.append([Vector3(x0 * C + w * 0.5, hm * 0.5, y * C + C * 0.5), Vector3(w, hm, C), Color(0.76, 0.68, 0.54)])
				continue
			if t == 8:
				var hh := 0.5 + float((x * 7 + y * 13) % 5) * 0.12
				caixas.append([Vector3(x * C + C * 0.5, hh * 0.5, y * C + C * 0.5), Vector3(C * 0.9, hh, C * 0.85), Color(0.5, 0.45, 0.4)])
			elif t == 7:
				var cores := [Color(0.7, 0.15, 0.15), Color(0.2, 0.3, 0.5), Color(0.75, 0.75, 0.7), Color(0.55, 0.45, 0.2), Color(0.3, 0.45, 0.35)]
				var h7: float = maxf(pd.altura_cel[i], 1.4)
				caixas.append([Vector3(x * C + C * 0.5, h7 * 0.5, y * C + C * 0.5), Vector3(C * 0.95, h7, C * 0.95), cores[((x / 6) * 3 + (y / 3) * 5) % cores.size()]])
			elif t == 4:
				var ed2: Dictionary = pd.edificios[id]
				caixas.append([Vector3(x * C + C * 0.5, 1.2, y * C + C * 0.5), Vector3(C + 0.15, 2.4, C + 0.15), Color(0.2, 0.14, 0.1)])
			elif t == 5:
				var ed3: Dictionary = pd.edificios[id]
				for k in mini(ed3.andares, 8):
					caixas.append([Vector3(x * C + C * 0.5, 3.2 * k + 1.5, y * C + C * 0.5), Vector3(C + 0.15, 1.2, C + 0.15), Color(0.16, 0.15, 0.16)])
			x += 1
	for a in pd.arvores:
		var r := GP.alea(a.x, a.y, 4)
		var hh := 3.5 + r * 2.5
		caixas.append([Vector3(a.x * C + C * 0.5, hh * 0.5 + 1.0, a.y * C + C * 0.5), Vector3(3.2 + r, hh, 3.2 + r), Color(0.26, 0.4, 0.18).lightened(r * 0.15)])
	# sobe cada caixa para o chão do pedaço (a elevação é a mesma usada no tiro)
	for it in caixas:
		var p3: Vector3 = it[0]
		if pd.elev.is_empty(): p3.y += pd.elev_base
		else:
			var cxi := clampi(int(p3.x / C), 0, n - 1)
			var czi := clampi(int(p3.z / C), 0, n - 1)
			p3.y += maxf(pd.elev[czi * n + cxi], -0.5)
		it[0] = p3
	var mm := _multimesh(caixas)
	mm.name = "Predios"
	no.add_child(mm)
	return no

func _terreno_pedaco(pd) -> ArrayMesh:
	var n: int = pd.n
	var nv := 63
	var passo: float = GP.PED / float(nv - 1)
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var hs := PackedFloat32Array()
	hs.resize(nv * nv)
	for j in nv:
		for i in nv:
			var ci := clampi(int(i * passo / 2.0), 0, n - 1)
			var cj := clampi(int(j * passo / 2.0), 0, n - 1)
			hs[j * nv + i] = maxf(pd.elev[cj * n + ci], -0.5)          # o fundo do mar só vale no combate
	for j in nv:
		for i in nv:
			var h := hs[j * nv + i]
			var hx := hs[j * nv + mini(i + 1, nv - 1)] - hs[j * nv + maxi(i - 1, 0)]
			var hz := hs[mini(j + 1, nv - 1) * nv + i] - hs[maxi(j - 1, 0) * nv + i]
			vs.append(Vector3(i * passo, h, j * passo))
			ns.append(Vector3(-hx, 2.0 * passo, -hz).normalized())
			uvs.append(Vector2(float(i) / (nv - 1), float(j) / (nv - 1)))
	for j in nv - 1:
		for i in nv - 1:
			var a := j * nv + i
			idx.append_array([a, a + 1, a + nv, a + 1, a + nv + 1, a + nv])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am
