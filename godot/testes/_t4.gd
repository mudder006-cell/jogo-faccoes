extends SceneTree
func _init():
	var cena = load("res://tela/principal.tscn").instantiate()
	root.add_child(cena)
	await process_frame
	await process_frame
	print("carregou, soldados visuais: ", cena.visuais.size())
	for i in 30:
		await process_frame
	quit()
