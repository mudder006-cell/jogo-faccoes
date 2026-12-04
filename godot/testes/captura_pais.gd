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
	var c = ver.pais.cidades[0]
	var v = ver.pais.vilas[0]
	var fotos := [
		["1-pais-cidade-e-vila.png", [c.x + 1700.0, c.y - 100.0, 6000.0, 0.0, -50.0], 0, false],
		["2-cidade-vista-de-cima.png", [c.x + 100.0, c.y - 100.0, 2600.0, 0.0, -90.0], 0, false],
		["3-cidade-velha-vista-de-cima.png", [c.x - 130.0, c.y - 90.0, 520.0, 0.0, -90.0], 1, true],
		["4-cidade-velha-de-perto.png", [c.x - 130.0, c.y - 90.0, 120.0, 0.4, -40.0], 1, true],
		["5-bairro-novo-de-perto.png", [c.x - 500.0, c.y - 700.0, 130.0, 0.5, -36.0], 1, true],
		["6-vila-de-perto.png", [v.x, v.y, 130.0, 0.3, -38.0], 1, true],
		["7-industrial-de-perto.png", [c.x + 900.0, c.y + 400.0, 170.0, 0.5, -38.0], 1, true],
		["8-rua-da-cidade-velha.png", null, 1, true]]
	for f in fotos:
		if so != "" and not f[0].begins_with(so): continue
		if f[1] == null: f[1] = acha_beco(c)
		await foto(f[0], f[1], f[2], f[3])
	quit()

# procura um beco da cidade velha com casas altas dos dois lados e fica de pé nele, olhando ao longo dele
func acha_beco(c) -> Array:
	var gp = load("res://sim/gerador_pais.gd")
	var p0: Vector2i = gp.ped_de(c.x - 130.0, c.y - 90.0)
	var pd = ver.gestor.obtem(p0)
	var n: int = pd.n
	var melhor := Vector3(-1, -1, -1)
	var mel_pt := -1
	for y in range(20, n - 20, 3):
		for x in range(20, n - 20, 3):
			var i: int = y * n + x
			if pd.tipo[i] != 1 or pd.macros[(y / 25) * 10 + x / 25] != 1: continue
			var alt := 0
			for dy in range(-4, 5):
				for dx in range(-4, 5):
					var j: int = (y + dy) * n + x + dx
					if pd.tipo[j] == 2 and pd.andares_cel[j] >= 3: alt += 1
			# comprimento livre nas 4 direções
			var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
			for d in dirs:
				var k := 0
				while k < 40 and (y + d.y * k) >= 0 and (y + d.y * k) < n and (x + d.x * k) >= 0 and (x + d.x * k) < n and pd.tipo[(y + d.y * k) * n + x + d.x * k] == 1: k += 1
				var sc: int = alt + k * 3
				if sc > mel_pt:
					mel_pt = sc
					melhor = Vector3(x, y, 0)
					melhor.z = atan2(-float(d.x), -float(d.y))
	var gx: float = p0.x * 500.0 + melhor.x * 2.0 + 1.0
	var gy: float = p0.y * 500.0 + melhor.y * 2.0 + 1.0
	var dd := 2.6 / tan(deg_to_rad(4.0))
	return [gx - sin(melhor.z) * dd, gy - cos(melhor.z) * dd, 2.6, melhor.z, -4.0]
