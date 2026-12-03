extends SceneTree
# Câmera sem nenhuma entrada deve ficar parada. Uso: --script res://testes/camera_estavel.gd
var cena
func _init() -> void:
	cena = load("res://tela/principal.tscn").instantiate()
	root.add_child(cena)
	await process_frame
	await process_frame
	cena.pausado = true
	var casos := [["aberto longe", Vector3(200, 0, 200), 150.0, false, false], ["rua entre prédios", Vector3(104, 0, 100), 20.0, false, false],
		["perto de parede", Vector3(153, 0, 237), 6.0, false, false], ["telhados ligados", Vector3(153, 0, 237), 6.0, true, false],
		["zoom mínimo", Vector3(120, 0, 300), 1.0, false, false], ["seguindo soldado", Vector3(0, 0, 0), 9.0, false, true],
		["seguindo, telhados", Vector3(0, 0, 0), 9.0, true, true]]
	var res := []
	var ok := true
	for c in casos:
		cena.visual_mundo.telhados.visible = c[3]
		cena.camera.telhados_visiveis = c[3]
		cena.camera.seguindo = null
		cena.camera.vai_para(c[1], c[2])
		if c[4]:
			var s = cena.m.soldados[3]
			cena.camera.seguindo = cena.visuais[3]
		for i in 400: await process_frame
		var a := [cena.camera.dist, cena.camera.cam.global_position.y, cena.camera.pitch(), cena.camera.foco.x, cena.camera.foco.z, cena.camera._alvo_dist]
		for i in 600: await process_frame
		var b := [cena.camera.dist, cena.camera.cam.global_position.y, cena.camera.pitch(), cena.camera.foco.x, cena.camera.foco.z, cena.camera._alvo_dist]
		var dif := 0.0
		for k in a.size(): dif = maxf(dif, absf(a[k] - b[k]))
		if dif > 0.01: ok = false
		res.append({"caso": c[0], "antes": a, "depois_600_quadros": b, "variacao_max": dif})
		print(c[0], " variação máx ", dif, " dist ", b[0], " altura ", b[1], " inclinação ", b[2])
	var f := FileAccess.open("res://testes/camera_resultado.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"estavel": ok, "casos": res}, "  "))
	print("ESTAVEL ", ok)
	quit()
