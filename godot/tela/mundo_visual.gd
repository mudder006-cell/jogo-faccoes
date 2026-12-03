extends Node3D
# Constrói o bairro em 3D a partir do mapa (caixas em MultiMesh: leve para PC fraco).
const K = preload("res://sim/constantes.gd")

const COR_CASA := [Color(0.92, 0.78, 0.32), Color(0.36, 0.52, 0.82), Color(0.42, 0.72, 0.42), Color(0.92, 0.92, 0.88),
	Color(0.92, 0.56, 0.66), Color(0.62, 0.62, 0.64), Color(0.92, 0.56, 0.22), Color(0.56, 0.4, 0.3)]

var mapa
var telhados: MultiMeshInstance3D
var realce: MeshInstance3D

var casas: MultiMeshInstance3D
var versao_vista := -1
var t_rebuild := 0.0

func construir(m) -> void:
	mapa = m
	for c in get_children(): c.queue_free()
	casas = null
	telhados = null
	versao_vista = -1
	_chao()
	_constroi_caixas()
	# realce do quarteirão sob o mouse
	realce = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(42, 42)
	realce.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1, 0.9, 0.2, 0.28)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	realce.material_override = mat
	realce.visible = false
	add_child(realce)

# redesenha paredes quando o mapa mudou (desgaste escurece; buraco vira escombro); no máximo 1x por segundo
func _process(delta: float) -> void:
	if mapa == null: return
	t_rebuild -= delta
	if mapa.versao != versao_vista and t_rebuild <= 0.0:
		var tv := telhados.visible if telhados != null else false
		_constroi_caixas()
		telhados.visible = tv
		t_rebuild = 1.0

func _constroi_caixas() -> void:
	versao_vista = mapa.versao
	var caixas: Array = []      # [centro, tamanho, cor]
	var tetos: Array = []
	var n: int = mapa.n
	var C := K.CELULA
	for y in n:
		for x in n:
			var i: int = y * n + x
			var t: int = mapa.tipo[i]
			if t == 0 or t == 1 or t == 3 or t == 7: 
				if t != 7: continue
			var cx := x * C + C * 0.5
			var cz := y * C + C * 0.5
			var desgaste: float = 1.0 - mapa.res_frac_cel(i)    # 0 novo .. 1 acabando
			match t:
				2:   # parede
					var ed = mapa.edificios[mapa.predio[i]]
					var h: float = 3.2 * ed.andares
					caixas.append([Vector3(cx, h * 0.5, cz), Vector3(C, h, C), COR_CASA[ed.cor].darkened(desgaste * 0.55)])
				5:   # janela: peitoril + verga + vidro nos andares de cima
					var ed2 = mapa.edificios[mapa.predio[i]]
					var h2: float = 3.2 * ed2.andares
					var cor: Color = COR_CASA[ed2.cor].darkened(desgaste * 0.55)
					caixas.append([Vector3(cx, 0.45, cz), Vector3(C, 0.9, C), cor])
					for k in ed2.andares:
						if k > 0:
							caixas.append([Vector3(cx, 3.2 * k + 0.45, cz), Vector3(C, 0.9, C), cor])
						var topo: float = 3.2 * (k + 1)
						caixas.append([Vector3(cx, (3.2 * k + 2.1 + topo) * 0.5, cz), Vector3(C, topo - (3.2 * k + 2.1), C), cor])
						if k > 0:
							caixas.append([Vector3(cx, 3.2 * k + 1.5, cz), Vector3(C + 0.1, 1.1, C + 0.1), Color(0.12, 0.16, 0.22)])
				4:   # porta: só a verga
					var ed3 = mapa.edificios[mapa.predio[i]]
					var h3: float = 3.2 * ed3.andares
					caixas.append([Vector3(cx, (2.4 + h3) * 0.5, cz), Vector3(C, h3 - 2.4, C), COR_CASA[ed3.cor].darkened(desgaste * 0.55)])
				6:
					caixas.append([Vector3(cx, 0.6, cz), Vector3(C, 1.2, C), Color(0.78, 0.74, 0.66).darkened(desgaste * 0.55)])
				8:
					var h4 := 0.5 + float((x * 7 + y * 13) % 5) * 0.12
					caixas.append([Vector3(cx, h4 * 0.5, cz), Vector3(C * 0.9, h4, C * 0.8), Color(0.45, 0.4, 0.36)])
				9:   # escombro (buraco aberto)
					for k in 3:
						var hh := float(((x * 31 + y * 17 + k * 7) % 5)) * 0.07 + 0.12
						var ox := (float((x * 13 + k * 29) % 9) - 4.0) * 0.18
						var oz := (float((y * 11 + k * 23) % 9) - 4.0) * 0.18
						caixas.append([Vector3(cx + ox, hh * 0.5, cz + oz), Vector3(0.7 + 0.2 * k, hh, 0.6 + 0.15 * k), Color(0.36, 0.33, 0.3)])
				7:
					pass
	# carros: pares de células
	var visto := {}
	for y in n:
		for x in n:
			if mapa.tipo[y * n + x] != 7 or visto.has(y * n + x): continue
			var horiz: bool = x + 1 < n and mapa.tipo[y * n + x + 1] == 7
			var c2 := Vector2i(x + 1, y) if horiz else Vector2i(x, y + 1)
			visto[y * n + x] = true
			visto[c2.y * n + c2.x] = true
			var centro := Vector3((x + c2.x) * 0.5 * C + C * 0.5, 0, (y + c2.y) * 0.5 * C + C * 0.5)
			var cores := [Color(0.7, 0.15, 0.15), Color(0.2, 0.3, 0.5), Color(0.75, 0.75, 0.7), Color(0.15, 0.15, 0.17), Color(0.6, 0.5, 0.2)]
			var cor2: Color = cores[(x * 3 + y * 5) % cores.size()].darkened((1.0 - mapa.res_frac_cel(y * n + x)) * 0.55)
			var corpo := Vector3(3.8, 0.9, 1.6) if horiz else Vector3(1.6, 0.9, 3.8)
			var cab := Vector3(2.0, 0.7, 1.5) if horiz else Vector3(1.5, 0.7, 2.0)
			caixas.append([centro + Vector3(0, 0.65, 0), corpo, cor2])
			caixas.append([centro + Vector3(0, 1.3, 0), cab, cor2.darkened(0.25)])
	for ed in mapa.edificios:
		var r: Rect2i = ed.rect
		var h5: float = 3.2 * ed.andares
		tetos.append([Vector3((r.position.x + r.size.x * 0.5) * C, h5 + 0.2, (r.position.y + r.size.y * 0.5) * C), Vector3(r.size.x * C + 0.5, 0.4, r.size.y * C + 0.5), COR_CASA[ed.cor].darkened(0.45)])
		# lajes dos andares (aparecem junto com os telhados, tecla R)
		for k in range(1, ed.andares):
			tetos.append([Vector3((r.position.x + r.size.x * 0.5) * C, 3.2 * k - 0.15, (r.position.y + r.size.y * 0.5) * C), Vector3((r.size.x - 2) * C, 0.3, (r.size.y - 2) * C), Color(0.55, 0.5, 0.45)])
	if casas != null: casas.queue_free()
	if telhados != null: telhados.queue_free()
	casas = _multimesh(caixas, "Casas")
	telhados = _multimesh(tetos, "Telhados")
	telhados.visible = false

func _multimesh(lista: Array, nome: String) -> MultiMeshInstance3D:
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
		mm.set_instance_color(i, it[2])
	var mi := MultiMeshInstance3D.new()
	mi.name = nome
	mi.multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	mi.material_override = mat
	add_child(mi)
	return mi

func _chao() -> void:
	var n: int = mapa.n
	var res := 2
	var img := Image.create(n * res, n * res, false, Image.FORMAT_RGB8)
	for y in n:
		for x in n:
			var t: int = mapa.tipo[y * n + x]
			var base := Color(0.36, 0.43, 0.26)
			match t:
				1: base = Color(0.24, 0.24, 0.26)
				3: base = Color(0.58, 0.52, 0.46)
				4: base = Color(0.5, 0.42, 0.34)
				2, 5, 6: base = Color(0.5, 0.48, 0.42)
				7: base = Color(0.24, 0.24, 0.26)
				8: base = Color(0.4, 0.38, 0.33)
			for py in res:
				for px in res:
					var h := float((((x * res + px) * 73856093) ^ ((y * res + py) * 19349663)) & 255) / 255.0
					var c := base.lightened(0.06 * (h - 0.5))
					# faixa tracejada no meio das ruas
					if t == 1:
						var passo: int = K.QUARTEIRAO_CEL + K.RUA_CEL
						var mx: int = x % passo
						var my: int = y % passo
						if (my == 1 or my == 2) and mx >= K.RUA_CEL and py == 1 and (x % 4) < 2 and my == 2: c = Color(0.8, 0.75, 0.3)
						if (mx == 1 or mx == 2) and my >= K.RUA_CEL and px == 1 and (y % 4) < 2 and mx == 2: c = Color(0.8, 0.75, 0.3)
					img.set_pixel(x * res + px, y * res + py, c)
	var tex := ImageTexture.create_from_image(img)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(n * K.CELULA, n * K.CELULA)
	pm.subdivide_width = 49
	pm.subdivide_depth = 49
	mi.mesh = pm
	mi.position = Vector3(n * K.CELULA * 0.5, 0, n * K.CELULA * 0.5)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.roughness = 1.0
	mi.material_override = mat
	add_child(mi)
	# base do líder azul: bandeira
	var mastro := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.08; cm.bottom_radius = 0.08; cm.height = 7.0
	mastro.mesh = cm
	mastro.position = Vector3(8, 3.5, 354)
	add_child(mastro)
	var bandeira := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.2, 1.3, 0.05)
	bandeira.mesh = bm
	bandeira.position = Vector3(9.2, 6.2, 354)
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.2, 0.4, 0.95)
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bandeira.material_override = bmat
	add_child(bandeira)
	var rot := Label3D.new()
	rot.text = "BASE - líder do batalhão"
	rot.font_size = 48
	rot.pixel_size = 0.03
	rot.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	rot.position = Vector3(8, 8.5, 354)
	rot.no_depth_test = true
	rot.modulate = Color(0.6, 0.8, 1.0)
	add_child(rot)

func mostra_realce(q: int) -> void:
	if q < 0:
		realce.visible = false
		return
	var c: Vector2 = mapa.centro_quarteirao(q)
	realce.position = Vector3(c.x, 0.15, c.y)
	realce.visible = true
