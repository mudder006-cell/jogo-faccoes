extends SceneTree
# Capturas do país (precisa de tela/xvfb). Uso: ... --script res://testes/captura_pais.gd -- pasta=/caminho [semente=7] [so=3]
var pasta := "res://testes/relatorios/mapa"
var ver

func salva(nome: String, f: int = 6) -> void:
	for i in f: await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(pasta + "/" + nome)
	print("salvou ", nome, " detalhes=", ver.vis.detalhes.size())

func foto(nome: String, pose: Array, raio: int = 1, detalhe: bool = true) -> void:
	ver.pose_olhando(pose[0], pose[1], pose[2], pose[3], pose[4])
	if detalhe: ver.carrega_ao_redor(raio)
	else:
		for k in ver.vis.detalhes.keys(): ver.vis.esconde_detalhe(k)
	ver._atualiza_camera()
	await salva(nome)

func _init() -> void:
	var so := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("pasta="): pasta = a.substr(6)
		if a.begins_with("so="): so = a.substr(3)
	ver = load("res://tela/ver_pais.tscn").instantiate()
	root.add_child(ver)
	await process_frame
	await process_frame
	ver.set_process(false)
	ver.interface(false)
	var pais = ver.pais
	var c = pais.cidades[0]
	var cb = pais.cidades[1]
	var cc = pais.cidades[2]
	var v = pais.vilas[0]
	var cd = c.cid
	var pt = pais.porto
	var oasis = null
	for vv in pais.vilas:
		if vv.get("oasis", false): oasis = vv; break
	if oasis == null: oasis = pais.vilas[pais.vilas.size() - 1]
	var bn = Vector2(11250.0, 11750.0)
	var fotos := [
		["1-pais-inteiro-regioes-e-mar.png", [pais.tam * 0.5, pais.tam * 0.5, 21500.0, 0.0, -90.0], 0, false, true],
		["2-porto-de-cima.png", [pt.x, pt.y - 330.0, 1500.0, 0.0, -90.0], 1, true],
		["2b-porto-do-mar.png", [pt.x - 100.0, pt.y - 200.0, 260.0, 0.35, -17.0], 1, true],
		["2c-porto-e-refinaria-de-longe.png", [pt.x + 700.0, pt.y - 700.0, 3200.0, 0.2, -40.0], 0, false, true],
		["3-capital-B-planalto-de-longe.png", [cb.x, cb.y + 300.0, 2600.0, 0.5, -26.0], 0, false],
		["3b-capital-B-de-perto.png", [cb.x + 40.0, cb.y + 60.0, 260.0, 0.5, -38.0], 1, true],
		["4-cidade-A-velha-rio-e-cidadela-de-longe.png", [c.x + 300.0, c.y, 3000.0, 0.5, -34.0], 0, false],
		["4b-cidade-A-de-cima.png", [c.x - 150.0, c.y, 4600.0, 0.0, -90.0], 0, false],
		["4c-cidade-C-torres-de-longe.png", [cc.x, cc.y, 2200.0, 0.3, -24.0], 0, false],
		["5-cidade-velha-vista-de-cima.png", [c.x + 90.0, c.y + 20.0, 640.0, 0.0, -90.0], 1, true],
		["6-cidade-velha-na-rua.png", null, 1, true],
		["7-vila-vista-de-cima.png", [v.x, v.y, 420.0, 0.0, -90.0], 1, true],
		["8-cidadela-de-lado.png", [cd.x, cd.y, 520.0, 2.3, -26.0], 1, true],
		["8b-cidadela-de-cima.png", [cd.x, cd.y, 700.0, 0.0, -90.0], 1, true],
		["9-bairro-novo-de-cima.png", [bn.x, bn.y, 560.0, 0.0, -90.0], 1, true],
		["9b-bairro-novo-na-rua.png", [bn.x + 20.0, bn.y + 30.0, 140.0, 0.6, -30.0], 1, true],
		["a-deserto-oasis-de-cima.png", [oasis.x, oasis.y, 700.0, 0.0, -90.0], 1, true],
		["a2-deserto-estrada-longa.png", [oasis.x, oasis.y + 600.0, 2600.0, 0.2, -22.0], 0, false],
		["b-aeroporto.png", [(pais.aero.x0 + pais.aero.x1) * 0.5, pais.aero.y, 2600.0, 0.0, -75.0], 0, false],
		["b2-barragem.png", [pais.rio_x(pais.rio.y_dam), pais.rio.y_dam, 3200.0, 0.3, -48.0], 0, false],
		["b3-passo-de-montanha.png", [pais.passo_pos.x, pais.passo_pos.y, 2600.0, 0.6, -38.0], 0, false, true],
		["c-torres-na-rua.png", [cc.x + 60.0, cc.y + 40.0, 120.0, 0.6, -35.0], 1, true]]
	for f in fotos:
		if so != "" and not f[0].begins_with(so): continue
		if f[1] == null: f[1] = acha_beco(c)
		var com_rotulos: bool = f.size() > 4 and f[4]
		if com_rotulos: ver.vis.rotulos(true, 1.0 if f[0].begins_with("1-") else 0.4)
		await foto(f[0], f[1], f[2], f[3])
		if com_rotulos: ver.vis.rotulos(false)
	if so == "" or so == "antes":
		_lado_a_lado()
	quit()

# monta as imagens "antes e depois" vistas de cima (antes = captura da etapa anterior, guardada na pasta)
func _lado_a_lado() -> void:
	_junta("antes-etapa1-cidade-velha.png", "5-cidade-velha-vista-de-cima.png", "antes-e-depois-cidade-velha.png")
	_junta("antes-etapa2-bairro-novo.png", "9-bairro-novo-de-cima.png", "antes-e-depois-bairro-novo.png")

func _junta(antes: String, depois: String, saida: String) -> void:
	var antes_caminho := "res://testes/relatorios/mapa/" + antes
	if not FileAccess.file_exists(antes_caminho): return
	var a := Image.load_from_file(antes_caminho)
	var d := Image.load_from_file(pasta + "/" + depois)
	if a == null or d == null: return
	a.convert(Image.FORMAT_RGB8)
	d.convert(Image.FORMAT_RGB8)
	var h := mini(a.get_height(), d.get_height())
	var img := Image.create(a.get_width() + d.get_width() + 12, h, false, Image.FORMAT_RGB8)
	img.fill(Color(1, 1, 1))
	img.blit_rect(a, Rect2i(0, 0, a.get_width(), h), Vector2i(0, 0))
	img.blit_rect(d, Rect2i(0, 0, d.get_width(), h), Vector2i(a.get_width() + 12, 0))
	img.save_png(pasta + "/" + saida)
	print("salvou ", saida)

# procura um beco da cidade velha com casas altas dos dois lados e fica de pé nele, olhando ao longo dele
func acha_beco(c) -> Array:
	var gp = load("res://sim/gerador_pais.gd")
	var p0: Vector2i = gp.ped_de(c.x + 150.0, c.y + 120.0)
	var pd = ver.gestor.obtem(p0)
	var n: int = pd.n
	var melhor := Vector3(-1, -1, -1)
	var mel_pt := -1
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for y in range(20, n - 20, 2):
		for x in range(20, n - 20, 2):
			var i: int = y * n + x
			if pd.tipo[i] != 1 or pd.macros[(y / 25) * 10 + x / 25] != 1: continue
			for d in dirs:
				var k := 0
				while k < 50 and (y + d.y * k) >= 0 and (y + d.y * k) < n and (x + d.x * k) >= 0 and (x + d.x * k) < n and pd.tipo[(y + d.y * k) * n + x + d.x * k] == 1: k += 1
				if k < 14: continue
				# largura da rua no começo (perpendicular)
				var w := 0
				for s in range(-5, 6):
					var xx: int = x + (s if d.x == 0 else 0)
					var yy: int = y + (s if d.y == 0 else 0)
					if pd.tipo[yy * n + xx] == 1: w += 1
				var alt := 0
				for dy in range(-6, 7):
					for dx in range(-6, 7):
						var j: int = (y + dy) * n + x + dx
						if pd.tipo[j] == 2 and pd.andares_cel[j] >= 3: alt += 1
				var sc: int = k * 2 + alt + (w * 6 if w >= 3 else 0)
				if sc > mel_pt:
					mel_pt = sc
					melhor = Vector3(x, y, atan2(-float(d.x), -float(d.y)))
	var gx: float = p0.x * 500.0 + melhor.x * 2.0 + 1.0
	var gy: float = p0.y * 500.0 + melhor.y * 2.0 + 1.0
	var dd := 3.4 / tan(deg_to_rad(6.0))
	return [gx - sin(melhor.z) * dd, gy - cos(melhor.z) * dd, 3.4, melhor.z, -6.0]
